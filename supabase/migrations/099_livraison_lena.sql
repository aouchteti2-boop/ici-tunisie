-- Livraison Lena
--  * tarif : 2 DT + 0,5 DT/km, minimum 3 DT ; commission Lena 30 % ; espèces avancées par le livreur : 100 DT max conseillé
--  * prix hybride : le livreur accepte le prix ou fait une contre-offre, le demandeur choisit
--  * boutique sans livreur : « Livraison par Lena » (activée par défaut à Mornag) ; à l'acceptation, la course est créée
--    et envoyée aux livreurs ; le livreur paie la boutique au retrait, le client paie le livreur à la livraison
--  * 10 min sans livreur : la boutique et le client sont prévenus

-- 1) Tarifs
insert into public.app_settings (key, value, updated_at)
values ('delivery_pricing', '{"base": 2, "per_km": 0.5, "min": 3, "flat": 4, "commission_pct": 30, "cash_cap": 100}'::jsonb, now())
on conflict (key) do update set value = excluded.value, updated_at = now();

create or replace function public.delivery_pricing()
returns jsonb
language sql
stable security definer
set search_path to 'public'
as $$
  select '{"base": 2, "per_km": 0.5, "min": 3, "flat": 4, "commission_pct": 30, "cash_cap": 100}'::jsonb
         || coalesce((select value from app_settings where key = 'delivery_pricing'), '{}'::jsonb)
$$;

-- Prix d'une course Lena selon la distance (forfait si une des positions manque)
create or replace function public.lena_delivery_fee(p_lat1 double precision, p_lng1 double precision,
                                                    p_lat2 double precision, p_lng2 double precision)
returns numeric
language plpgsql
stable security definer
set search_path to 'public'
as $$
declare pr jsonb := public.delivery_pricing(); km numeric;
begin
  km := public.km_between(p_lat1, p_lng1, p_lat2, p_lng2);
  if km is null then return coalesce((pr->>'flat')::numeric, 4); end if;
  return greatest(coalesce((pr->>'min')::numeric, 3),
                  round(coalesce((pr->>'base')::numeric, 2) + coalesce((pr->>'per_km')::numeric, 0.5) * km, 1));
end $$;

-- Prix minimum aussi pour les courses demandées à la main
do $$
declare d text;
begin
  select pg_get_functiondef('public.delivery_create(uuid,smallint,integer,text,text,text,numeric,text,uuid,double precision,double precision,double precision,double precision,timestamp with time zone)'::regprocedure) into d;
  if position('lena_delivery_fee' in d) = 0 then
    d := replace(d, $r$p_price := round(coalesce((pr->>'base')::numeric, 3) + coalesce((pr->>'per_km')::numeric, 0.8) * km, 1);$r$,
                    $r$p_price := public.lena_delivery_fee(p_pickup_lat, p_pickup_lng, p_drop_lat, p_drop_lng);$r$);
    if position('lena_delivery_fee' in d) = 0 then raise exception 'delivery_create : motif introuvable'; end if;
    execute d;
  end if;
end $$;

-- 2) Livraison par Lena pour les boutiques
alter table public.commerce_delivery_settings add column if not exists lena_delivery boolean;
alter table public.commerce_orders add column if not exists delivery_by_lena boolean not null default false;
alter table public.delivery_jobs add column if not exists nodriver_notified boolean not null default false;

-- Activée par défaut pour les boutiques de Mornag (délégation 30) ; ailleurs, la boutique l'active elle-même
create or replace function public.lena_delivery_on(p_commerce uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $$
  select coalesce((select s.lena_delivery from commerce_delivery_settings s where s.commerce_id = p_commerce),
                  (select pp.delegation_id = 30 from professional_profiles pp where pp.user_id = p_commerce), false)
     and coalesce((public.commerce_capabilities(p_commerce)->>'delivery')::boolean, false)
$$;

create or replace function public.set_lena_delivery(p_on boolean)
returns boolean
language plpgsql
security definer
set search_path to 'public'
as $$
declare me uuid := auth.uid();
begin
  if me is null or not exists (select 1 from professional_profiles where user_id = me and account_kind = 'commerce') then
    raise exception 'Boutique introuvable.';
  end if;
  insert into commerce_delivery_settings (commerce_id, enabled, delivery_fee, minimum_order, zones, lena_delivery)
  values (me, false, 0, 0, '{}', p_on)
  on conflict (commerce_id) do update set lena_delivery = p_on, updated_at = now();
  return public.lena_delivery_on(me);
end $$;
revoke all on function public.set_lena_delivery(boolean) from public, anon;
grant execute on function public.set_lena_delivery(boolean) to authenticated;

-- Infos de commande : la boutique livre elle-même, sinon Livraison Lena (avec de quoi estimer le prix)
create or replace function public.commerce_order_info(p_commerce uuid)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare result jsonb; caps jsonb := public.commerce_capabilities(p_commerce);
  own boolean; lena boolean;
begin
  if auth.uid() is null or not public.pro_is_public_commerce(p_commerce) then
    raise exception 'Boutique indisponible.';
  end if;
  select coalesce(d.enabled, false) and (caps->>'delivery')::boolean into own
    from public.professional_profiles p left join public.commerce_delivery_settings d on d.commerce_id = p.user_id
   where p.user_id = p_commerce;
  lena := not coalesce(own, false) and public.lena_delivery_on(p_commerce);
  select jsonb_build_object(
      'business_name', p.business_name,
      'orders_enabled', (caps->>'orders')::boolean,
      'delivery_enabled', coalesce(own, false) or lena,
      'lena_delivery', lena,
      'lena_pricing', public.delivery_pricing() - 'commission_pct',
      'shop_lat', p.latitude, 'shop_lng', p.longitude,
      'delivery_fee', case when lena then public.lena_delivery_fee(null, null, null, null) else coalesce(d.delivery_fee, 0) end,
      'minimum_order', case when lena then 0 else coalesce(d.minimum_order, 0) end,
      'zones', case when lena then '[]'::jsonb else to_jsonb(coalesce(d.zones, '{}'::text[])) end
    ) into result
    from public.professional_profiles p
    left join public.commerce_delivery_settings d on d.commerce_id = p.user_id
   where p.user_id = p_commerce;
  return result;
end $function$;

-- Commande : accepte la livraison Lena quand la boutique ne livre pas elle-même
do $$
declare d text; n int;
  pairs text[][] := array[
    array[$a$  variant_label text;$a$, $b$  variant_label text;
  lena boolean := false;$b$],
    array[$a$if not found or not settings.enabled then raise exception 'La livraison n''est pas proposée par cette boutique.'; end if;$a$,
          $b$if not found or not coalesce(settings.enabled, false) then
      if not public.lena_delivery_on(p_commerce) then raise exception 'La livraison n''est pas proposée par cette boutique.'; end if;
      lena := true;
    end if;$b$],
    array[$a$if coalesce(cardinality(settings.zones), 0) > 0 and$a$, $b$if not lena and coalesce(cardinality(settings.zones), 0) > 0 and$b$],
    array[$a$shipping := settings.delivery_fee;$a$, $b$shipping := case when lena then public.lena_delivery_fee(null, null, null, null) else settings.delivery_fee end;$b$],
    array[$a$if p_fulfillment = 'delivery' and settings.minimum_order > amount then$a$, $b$if p_fulfillment = 'delivery' and not lena and settings.minimum_order > amount then$b$],
    array[$a$  perform public.notify(p_commerce, 'commerce_order_new'$a$, $b$  if lena then update public.commerce_orders set delivery_by_lena = true where id = order_id; end if;
  perform public.notify(p_commerce, 'commerce_order_new'$b$]
  ];
  i int;
begin
  select pg_get_functiondef('public.create_commerce_order(uuid,text,text,text,text,text,jsonb,text,integer)'::regprocedure) into d;
  if position('lena_delivery_on' in d) > 0 then return; end if;
  for i in 1 .. array_length(pairs, 1) loop
    n := (length(d) - length(replace(d, pairs[i][1], ''))) / length(pairs[i][1]);
    if n <> 1 then raise exception 'create_commerce_order : motif % trouvé % fois', i, n; end if;
    d := replace(d, pairs[i][1], pairs[i][2]);
  end loop;
  execute d;
end $$;

-- Position du client : le prix Lena est recalculé selon la distance réelle (tant que la boutique n'a pas accepté)
do $$
declare d text; old text := $a$update commerce_orders set delivery_lat = p_lat, delivery_lng = p_lng, delivery_location_updated_at = now() where id = p_order;$a$;
begin
  select pg_get_functiondef('public.commerce_order_set_location(uuid,double precision,double precision)'::regprocedure) into d;
  if position('lena_delivery_fee' in d) > 0 then return; end if;
  if position(old in d) = 0 then raise exception 'commerce_order_set_location : motif introuvable'; end if;
  d := replace(d, old, old || $b$
  if o.delivery_by_lena and o.status = 'pending' then
    update commerce_orders c
       set delivery_fee = f.fee, total = c.total - c.delivery_fee + f.fee, updated_at = now()
      from (select public.lena_delivery_fee(pp.latitude, pp.longitude, p_lat, p_lng) as fee
              from professional_profiles pp where pp.user_id = o.commerce_id) f
     where c.id = p_order;
  end if;$b$);
  execute d;
end $$;

-- Envoi d'une course aux livreurs : d'abord les 3 plus proches (60 s), puis tous ceux de la zone
create or replace function public.delivery_broadcast(p_job uuid)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare j delivery_jobs; near uuid[]; d record; online_count int;
begin
  select * into j from delivery_jobs where id = p_job;
  if j.id is null or j.driver_id is not null then return; end if;
  select count(*) into online_count
    from driver_profiles dp join profiles p on p.id = dp.user_id
   where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null and dp.governorate_id = j.governorate_id
     and not public.is_blocked_pair(dp.user_id, j.requester_id);
  if j.pickup_lat is not null and online_count > 3 then
    select array_agg(user_id) into near from (
      select dp.user_id from driver_profiles dp join profiles p on p.id = dp.user_id
       where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null and dp.governorate_id = j.governorate_id
         and dp.last_loc_at > now() - interval '15 minutes'
         and not public.is_blocked_pair(dp.user_id, j.requester_id)
       order by public.geo_m(dp.last_lat, dp.last_lng, j.pickup_lat, j.pickup_lng)
       limit 3) x;
  end if;
  if coalesce(cardinality(near), 0) > 0 then
    update delivery_jobs set wave1 = near, exclusive_until = now() + interval '60 seconds', wave2_sent = false where id = p_job;
    for d in select unnest(near) as user_id loop
      perform public.notify(d.user_id, 'delivery_new', jsonb_build_object('job_id', p_job, 'direct', false, 'nearest', true));
    end loop;
  else
    for d in
      select dp.user_id from driver_profiles dp join profiles p on p.id = dp.user_id
       where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null
         and dp.governorate_id = j.governorate_id
         and not public.is_blocked_pair(dp.user_id, j.requester_id)
       order by (j.delegation_id is not null and dp.delegation_id = j.delegation_id) desc, dp.online_at desc nulls last
       limit 25
    loop
      perform public.notify(d.user_id, 'delivery_new', jsonb_build_object('job_id', p_job, 'direct', false));
    end loop;
  end if;
end $$;
revoke all on function public.delivery_broadcast(uuid) from public, anon, authenticated;

-- La boutique accepte une commande « Livraison Lena » : la course est créée et envoyée aux livreurs
create or replace function public.trg_lena_delivery_job()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare pp professional_profiles; jid uuid; cash numeric;
begin
  if not new.delivery_by_lena or new.fulfillment <> 'delivery' then return new; end if;
  if not (old.status = 'pending' and new.status = 'accepted') then return new; end if;
  if exists (select 1 from delivery_jobs where commerce_order_id = new.id and status in ('pending', 'accepted', 'picked_up', 'delivered')) then
    return new;
  end if;
  begin
    select * into pp from professional_profiles where user_id = new.commerce_id;
    cash := case when new.payment_method = 'online' and new.payment_status = 'paid' then 0 else new.total - new.delivery_fee end;
    insert into delivery_jobs (requester_id, requester_kind, commerce_order_id, driver_id, direct,
                               governorate_id, delegation_id, pickup_address, dropoff_address,
                               pickup_lat, pickup_lng, dropoff_lat, dropoff_lng, distance_km,
                               details, contact_phone, price_offer, expires_at, delivery_code)
    values (new.commerce_id, 'commerce', new.id, null, false, pp.governorate_id, pp.delegation_id,
            coalesce(nullif(btrim(pp.address_text), ''), pp.business_name),
            new.delivery_address, pp.latitude, pp.longitude, new.delivery_lat, new.delivery_lng,
            public.km_between(pp.latitude, pp.longitude, new.delivery_lat, new.delivery_lng),
            'Commande #' || new.number || ' · ' || pp.business_name ||
              case when cash > 0 then ' · Avancer ' || to_char(cash, 'FM999990.000') || ' DT à la boutique, encaisser '
                                      || to_char(new.total, 'FM999990.000') || ' DT chez le client'
                   else ' · Déjà payée en ligne' end,
            new.customer_phone, new.delivery_fee, now() + interval '60 minutes',
            lpad((floor(random() * 10000))::int::text, 4, '0'))
    returning id into jid;
    perform public.delivery_broadcast(jid);
  exception when others then
    -- La commande reste acceptée ; la boutique peut appeler un livreur à la main
    perform public.notify(new.commerce_id, 'delivery_no_driver', jsonb_build_object('order_id', new.id, 'number', new.number));
  end;
  return new;
end $$;
drop trigger if exists trg_lena_delivery_job on public.commerce_orders;
create trigger trg_lena_delivery_job after update of status on public.commerce_orders
  for each row execute function public.trg_lena_delivery_job();

-- Espèces : pour une commande Livraison Lena, le livreur a payé la boutique au retrait (rien à reverser ensuite)
do $$
declare d text; old text := $a$      if new.cash_to_shop = 0 then new.cash_settled_at := now(); end if;$a$;
begin
  select pg_get_functiondef('public.trg_delivery_cash()'::regprocedure) into d;
  if position('delivery_by_lena' in d) > 0 then return; end if;
  if position(old in d) = 0 then raise exception 'trg_delivery_cash : motif introuvable'; end if;
  d := replace(d, old, $b$      if new.cash_to_shop = 0 or o.delivery_by_lena then new.cash_settled_at := now(); end if;$b$);
  execute d;
end $$;

-- 10 min sans livreur pour une commande : la boutique et le client sont prévenus
create or replace function public.lena_nodriver_tick()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $$
declare r record; n int := 0;
begin
  for r in
    update delivery_jobs j set nodriver_notified = true
      from commerce_orders o
     where o.id = j.commerce_order_id and j.status = 'pending' and j.driver_id is null
       and not j.nodriver_notified and j.created_at < now() - interval '10 minutes'
    returning j.id, j.requester_id, o.client_id, o.id as order_id, o.number
  loop
    perform public.notify(r.requester_id, 'delivery_no_driver', jsonb_build_object('job_id', r.id, 'order_id', r.order_id, 'number', r.number));
    perform public.notify(r.client_id, 'delivery_no_driver_client', jsonb_build_object('job_id', r.id, 'order_id', r.order_id, 'number', r.number));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.lena_nodriver_tick() from public, anon, authenticated;

do $$
declare d text; old text := $a$  perform public.drivers_auto_offline();$a$;
begin
  select pg_get_functiondef('public.deliveries_tick()'::regprocedure) into d;
  if position('lena_nodriver_tick' in d) > 0 then return; end if;
  if position(old in d) = 0 then raise exception 'deliveries_tick : motif introuvable'; end if;
  d := replace(d, old, $b$  n := n + public.lena_nodriver_tick();
  perform public.drivers_auto_offline();$b$);
  execute d;
end $$;

-- 3) Prix hybride : contre-offres des livreurs
create table if not exists public.delivery_offers (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.delivery_jobs(id) on delete cascade,
  driver_id uuid not null references public.profiles(id) on delete cascade,
  price numeric(10,3) not null check (price > 0),
  status text not null default 'pending' check (status in ('pending', 'accepted', 'rejected')),
  created_at timestamptz not null default now(),
  unique (job_id, driver_id)
);
alter table public.delivery_offers enable row level security;
drop policy if exists "offres : lecture" on public.delivery_offers;
create policy "offres : lecture" on public.delivery_offers for select to authenticated
  using (driver_id = auth.uid() or exists (select 1 from public.delivery_jobs j where j.id = job_id and j.requester_id = auth.uid()));

create or replace function public.delivery_make_offer(p_job uuid, p_price numeric)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare me uuid := auth.uid(); dp record; j delivery_jobs;
begin
  select * into dp from driver_profiles where user_id = me;
  if dp is null or dp.status <> 'approved' then raise exception 'Votre dossier doit d''abord être validé.'; end if;
  select * into j from delivery_jobs where id = p_job;
  if j.id is null or j.status <> 'pending' or j.driver_id is not null or j.expires_at < now() then
    raise exception 'Cette course n''est plus disponible.';
  end if;
  if j.commerce_order_id is not null then raise exception 'Le prix des commandes boutique est fixe.'; end if;
  if j.governorate_id is distinct from dp.governorate_id then raise exception 'Cette course n''est pas dans ta zone.'; end if;
  if p_price is null or p_price <= coalesce(j.price_offer, 0) or p_price > greatest(coalesce(j.price_offer, 0) * 3, 15) then
    raise exception 'Propose un prix plus haut que celui du client (3 fois au maximum).';
  end if;
  insert into delivery_offers (job_id, driver_id, price) values (p_job, me, round(p_price, 1))
  on conflict (job_id, driver_id) do update set price = excluded.price, status = 'pending', created_at = now();
  perform public.notify(j.requester_id, 'delivery_offer', jsonb_build_object('job_id', p_job, 'price', round(p_price, 1)));
end $$;
revoke all on function public.delivery_make_offer(uuid, numeric) from public, anon;
grant execute on function public.delivery_make_offer(uuid, numeric) to authenticated;

create or replace function public.delivery_offers_list(p_job uuid)
returns setof jsonb
language sql
stable security definer
set search_path to 'public'
as $$
  select jsonb_build_object('id', o.id, 'price', o.price, 'status', o.status, 'created_at', o.created_at,
                            'driver', public.driver_card(o.driver_id))
    from delivery_offers o join delivery_jobs j on j.id = o.job_id
   where o.job_id = p_job and j.requester_id = auth.uid() and o.status = 'pending' and j.status = 'pending'
   order by o.price, o.created_at
$$;
revoke all on function public.delivery_offers_list(uuid) from public, anon;
grant execute on function public.delivery_offers_list(uuid) to authenticated;

create or replace function public.delivery_accept_offer(p_offer uuid)
returns text
language plpgsql
security definer
set search_path to 'public'
as $$
declare me uuid := auth.uid(); o delivery_offers; j delivery_jobs;
begin
  select * into o from delivery_offers where id = p_offer for update;
  if o.id is null or o.status <> 'pending' then raise exception 'Offre indisponible.'; end if;
  select * into j from delivery_jobs where id = o.job_id for update;
  if j.requester_id is distinct from me then raise exception 'Offre indisponible.'; end if;
  if j.status <> 'pending' or j.driver_id is not null then raise exception 'Cette course a déjà un livreur.'; end if;
  if (select count(*) from delivery_jobs where driver_id = o.driver_id and status in ('accepted', 'picked_up')) >= 5 then
    raise exception 'Ce livreur est déjà très occupé. Choisis une autre offre.';
  end if;
  update delivery_jobs set driver_id = o.driver_id, price_offer = o.price, status = 'accepted', accepted_at = now(), wave2_sent = true
   where id = j.id;
  update delivery_offers set status = case when id = p_offer then 'accepted' else 'rejected' end where job_id = j.id and status = 'pending';
  perform public.notify(o.driver_id, 'delivery_offer_accepted', jsonb_build_object('job_id', j.id, 'price', o.price));
  return 'accepted';
end $$;
revoke all on function public.delivery_accept_offer(uuid) from public, anon;
grant execute on function public.delivery_accept_offer(uuid) to authenticated;
