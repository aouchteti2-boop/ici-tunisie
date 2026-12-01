-- 066 — Livraisons : position du livreur en direct, prix au km, code de remise + photo, commission,
-- avis des livreurs sur les demandeurs, courses planifiées, suivi par le client d'une commande, statistiques admin.

-- ---------------------------------------------------------------- Colonnes
alter table public.delivery_jobs
  add column if not exists driver_lat double precision,
  add column if not exists driver_lng double precision,
  add column if not exists driver_loc_at timestamptz,
  add column if not exists distance_km numeric(7,2),
  add column if not exists delivery_code text,
  add column if not exists proof_path text,
  add column if not exists commission numeric(8,3),
  add column if not exists commission_settled_at timestamptz,
  add column if not exists scheduled_at timestamptz;

create table if not exists public.requester_reviews (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null unique references public.delivery_jobs(id) on delete cascade,
  requester_id uuid not null references public.profiles(id) on delete cascade,
  driver_id uuid not null references public.profiles(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  comment text check (comment is null or length(comment) <= 500),
  created_at timestamptz not null default now()
);
create index if not exists requester_reviews_requester_idx on public.requester_reviews (requester_id);
create index if not exists requester_reviews_driver_idx on public.requester_reviews (driver_id);
alter table public.requester_reviews enable row level security;

-- Tarif conseillé et commission (modifiables dans l'admin → Paramètres)
insert into public.app_settings (key, value)
values ('delivery_pricing', '{"base": 3, "per_km": 0.8, "commission_pct": 0}'::jsonb)
on conflict (key) do nothing;

create or replace function public.admin_save_setting(p_key text, p_value jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('settings');
  if p_key not in ('require_subscription', 'payment_instructions', 'support_contact', 'delivery_pricing') then
    raise exception 'Paramètre inconnu.';
  end if;
  if p_key = 'delivery_pricing' and (
       coalesce((p_value->>'base')::numeric, -1) not between 0 and 100
    or coalesce((p_value->>'per_km')::numeric, -1) not between 0 and 20
    or coalesce((p_value->>'commission_pct')::numeric, -1) not between 0 and 50) then
    raise exception 'Valeurs invalides (base 0-100, prix au km 0-20, commission 0-50 %%).';
  end if;
  insert into app_settings (key, value, updated_at) values (p_key, p_value, now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
  perform public.admin_log(a, 'setting', 'setting', p_key, jsonb_build_object('value', p_value));
  return 'ok';
end $$;

create or replace function public.delivery_pricing()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((select value from app_settings where key = 'delivery_pricing'),
                  '{"base": 3, "per_km": 0.8, "commission_pct": 0}'::jsonb)
$$;

-- Distance à vol d'oiseau (km)
create or replace function public.km_between(a_lat double precision, a_lng double precision, b_lat double precision, b_lng double precision)
returns numeric language sql immutable as $$
  select case when a_lat is null or a_lng is null or b_lat is null or b_lng is null then null else
    round((6371 * 2 * asin(sqrt(power(sin(radians(b_lat - a_lat) / 2), 2)
      + cos(radians(a_lat)) * cos(radians(b_lat)) * power(sin(radians(b_lng - a_lng) / 2), 2))))::numeric, 2) end
$$;

-- Note d'un demandeur (vue par les livreurs)
create or replace function public.requester_rating(p_user uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('rating', case when count(*) > 0 then round(avg(rating)::numeric, 1) end, 'count', count(*))
    from requester_reviews where requester_id = p_user
$$;

-- ---------------------------------------------------------------- Création (planifiée, distance, code)
drop function if exists public.delivery_create(uuid, smallint, integer, text, text, text, numeric, text, uuid,
  double precision, double precision, double precision, double precision);
create or replace function public.delivery_create(
  p_driver uuid, p_gov smallint, p_deleg integer,
  p_pickup text, p_dropoff text, p_details text, p_price numeric, p_phone text,
  p_order uuid default null,
  p_pickup_lat double precision default null, p_pickup_lng double precision default null,
  p_drop_lat double precision default null, p_drop_lng double precision default null,
  p_scheduled_at timestamptz default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  my_role public.user_role;
  kind text := 'client';
  jid uuid;
  d record;
  sched timestamptz := case when p_scheduled_at is not null and p_scheduled_at > now() + interval '10 minutes'
                            then p_scheduled_at end;
begin
  select role into my_role from profiles where id = me and is_active and deleted_at is null;
  if me is null or my_role is null then raise exception 'Connexion requise.'; end if;
  if my_role = 'driver' then raise exception 'Un livreur ne peut pas demander de course.'; end if;
  if my_role = 'professional' then kind := 'commerce'; end if;
  if (select count(*) from delivery_jobs where requester_id = me and created_at > now() - interval '1 hour') >= 15 then
    raise exception 'Trop de demandes en une heure. Réessayez plus tard.';
  end if;
  if length(btrim(coalesce(p_pickup, ''))) < 3 or length(btrim(coalesce(p_dropoff, ''))) < 3 then
    raise exception 'Adresses de départ et d''arrivée obligatoires.';
  end if;
  if sched is not null and sched > now() + interval '14 days' then raise exception 'Date trop lointaine (14 jours au maximum).'; end if;
  if p_order is not null and not exists (select 1 from commerce_orders where id = p_order and commerce_id = me) then
    raise exception 'Commande introuvable.';
  end if;
  if p_driver is not null then
    if not exists (select 1 from driver_profiles where user_id = p_driver and status = 'approved') then
      raise exception 'Livreur indisponible.';
    end if;
    if public.is_blocked_pair(me, p_driver) then raise exception 'Livreur indisponible.'; end if;
    if p_gov is null then select governorate_id, delegation_id into p_gov, p_deleg from driver_profiles where user_id = p_driver; end if;
  elsif p_gov is null then
    raise exception 'Choisissez la zone.';
  end if;

  insert into delivery_jobs (requester_id, requester_kind, commerce_order_id, driver_id, direct,
                             governorate_id, delegation_id, pickup_address, dropoff_address,
                             pickup_lat, pickup_lng, dropoff_lat, dropoff_lng, distance_km,
                             details, contact_phone, price_offer, scheduled_at, expires_at, delivery_code)
  values (me, kind, p_order, p_driver, p_driver is not null, p_gov, p_deleg,
          btrim(p_pickup), btrim(p_dropoff), p_pickup_lat, p_pickup_lng, p_drop_lat, p_drop_lng,
          public.km_between(p_pickup_lat, p_pickup_lng, p_drop_lat, p_drop_lng),
          nullif(btrim(coalesce(p_details, '')), ''),
          coalesce(nullif(btrim(coalesce(p_phone, '')), ''), (select phone from profiles where id = me)),
          p_price, sched,
          coalesce(sched, now()) + interval '45 minutes',
          lpad((floor(random() * 10000))::int::text, 4, '0'))
  returning id into jid;

  if p_driver is not null then
    perform public.notify(p_driver, 'delivery_new', jsonb_build_object('job_id', jid, 'direct', true, 'scheduled_at', sched));
  else
    for d in
      select dp.user_id from driver_profiles dp join profiles p on p.id = dp.user_id
       where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null
         and dp.governorate_id = p_gov
         and (p_deleg is null or dp.delegation_id is null or dp.delegation_id = p_deleg)
         and not public.is_blocked_pair(dp.user_id, me)
       order by dp.online_at desc nulls last limit 25
    loop
      perform public.notify(d.user_id, 'delivery_new', jsonb_build_object('job_id', jid, 'direct', false, 'scheduled_at', sched));
    end loop;
  end if;
  return jid;
end $$;

-- ---------------------------------------------------------------- JSON d'une course (qui voit quoi)
create or replace function public.delivery_job_json(j public.delivery_jobs, me uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select to_jsonb(j) - 'cancelled_by' - 'delivery_code' - 'driver_lat' - 'driver_lng'
    || jsonb_build_object(
         'shown_status', case when j.status = 'pending' and j.expires_at < now() then 'expired' else j.status end,
         'mine_as_driver', j.driver_id = me,
         'mine_as_requester', j.requester_id = me,
         'order_client', exists (select 1 from commerce_orders o where o.id = j.commerce_order_id and o.client_id = me),
         'requester_name', btrim(coalesce(rp.first_name, '') || ' ' || coalesce(left(rp.last_name, 1) || '.', '')),
         'requester_rating', public.requester_rating(j.requester_id),
         'shop_name', case when j.requester_kind = 'commerce' then pp.business_name end,
         'requester_phone', case when j.requester_id = me or (j.driver_id = me and j.status in ('accepted', 'picked_up', 'delivered'))
                                 then coalesce(j.contact_phone, rp.phone) end,
         'driver', case when j.driver_id is not null then public.driver_card(j.driver_id) end,
         -- position du livreur : seulement pendant la course, pour le demandeur et le client de la commande
         'driver_lat', case when j.status in ('accepted', 'picked_up') then j.driver_lat end,
         'driver_lng', case when j.status in ('accepted', 'picked_up') then j.driver_lng end,
         -- le code de remise est donné au demandeur et au client de la commande, jamais au livreur
         'delivery_code', case when j.requester_id = me
                                 or exists (select 1 from commerce_orders o where o.id = j.commerce_order_id and o.client_id = me)
                               then j.delivery_code end,
         'reviewed', exists (select 1 from driver_reviews r where r.job_id = j.id),
         'requester_reviewed', exists (select 1 from requester_reviews r where r.job_id = j.id),
         'order_number', (select o.number from commerce_orders o where o.id = j.commerce_order_id))
    from profiles rp
    left join professional_profiles pp on pp.user_id = rp.id
   where rp.id = j.requester_id
$$;
revoke all on function public.delivery_job_json(public.delivery_jobs, uuid) from public, anon, authenticated;

create or replace function public.delivery_get(p_job uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs; dp record;
begin
  select * into j from delivery_jobs where id = p_job;
  if j.id is null then return null; end if;
  if j.requester_id = me or j.driver_id = me
     or exists (select 1 from commerce_orders o where o.id = j.commerce_order_id and o.client_id = me) then
    return public.delivery_job_json(j, me);
  end if;
  select * into dp from driver_profiles where user_id = me and status = 'approved';
  if dp.user_id is not null and j.status = 'pending' and j.driver_id is null and j.governorate_id = dp.governorate_id then
    return public.delivery_job_json(j, me);
  end if;
  return null;
end $$;

-- La course Houmti liée à une commande (pour le client et le commerçant)
create or replace function public.order_delivery_job(p_order uuid)
returns uuid language sql stable security definer set search_path = public as $$
  select j.id from delivery_jobs j join commerce_orders o on o.id = j.commerce_order_id
   where j.commerce_order_id = p_order and (o.client_id = auth.uid() or o.commerce_id = auth.uid())
     and j.status in ('accepted', 'picked_up', 'delivered')
   order by j.created_at desc limit 1
$$;

-- ---------------------------------------------------------------- Position en direct
create or replace function public.delivery_update_location(p_lat double precision, p_lng double precision)
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if p_lat is null or p_lng is null or p_lat not between 30 and 38 or p_lng not between 7 and 12 then return 0; end if;
  update delivery_jobs set driver_lat = p_lat, driver_lng = p_lng, driver_loc_at = now()
   where driver_id = auth.uid() and status in ('accepted', 'picked_up');
  get diagnostics n = row_count;
  return n;
end $$;

-- ---------------------------------------------------------------- Avancer : code de remise obligatoire pour « livré »
drop function if exists public.delivery_advance(uuid, text);
create or replace function public.delivery_advance(p_job uuid, p_status text, p_code text default null, p_proof text default null)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs; pct numeric;
begin
  select * into j from delivery_jobs where id = p_job for update;
  if j.id is null or j.driver_id is distinct from me then raise exception 'Course introuvable.'; end if;
  if p_proof is not null and split_part(p_proof, '/', 1) <> p_job::text then raise exception 'Photo invalide.'; end if;
  if p_status = 'picked_up' and j.status = 'accepted' then
    update delivery_jobs set status = 'picked_up', picked_at = now() where id = p_job;
  elsif p_status = 'delivered' and j.status in ('accepted', 'picked_up') then
    if j.delivery_code is not null and btrim(coalesce(p_code, '')) <> j.delivery_code and p_proof is null then
      raise exception 'Code de remise incorrect. Demandez le code à 4 chiffres au destinataire (ou ajoutez une photo).';
    end if;
    pct := coalesce((public.delivery_pricing()->>'commission_pct')::numeric, 0);
    update delivery_jobs set status = 'delivered', delivered_at = now(), picked_at = coalesce(picked_at, now()),
                             proof_path = coalesce(p_proof, proof_path),
                             commission = case when pct > 0 and price_offer is not null then round(price_offer * pct / 100, 3) end
     where id = p_job;
    update driver_profiles set done_count = done_count + 1 where user_id = me;
  else
    raise exception 'Changement impossible.';
  end if;
  perform public.notify(j.requester_id, 'delivery_status', jsonb_build_object('job_id', p_job, 'status', p_status));
  -- le client de la commande est prévenu aussi
  if j.commerce_order_id is not null then
    perform public.notify(o.client_id, 'delivery_status', jsonb_build_object('job_id', p_job, 'status', p_status))
      from commerce_orders o where o.id = j.commerce_order_id and o.client_id is not null;
  end if;
  return p_status;
end $$;

-- ---------------------------------------------------------------- Photo de remise (bucket privé)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('delivery-proofs', 'delivery-proofs', false, 10485760, array['image/jpeg', 'image/png'])
on conflict (id) do nothing;

create or replace function public.delivery_proof_ok(p_name text, p_driver_only boolean)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from delivery_jobs j
     where j.id::text = split_part(p_name, '/', 1)
       and (j.driver_id = auth.uid()
            or (not p_driver_only and (j.requester_id = auth.uid()
                 or exists (select 1 from commerce_orders o where o.id = j.commerce_order_id and o.client_id = auth.uid())))))
$$;
drop policy if exists "preuve livraison: envoi" on storage.objects;
create policy "preuve livraison: envoi" on storage.objects for insert to authenticated
  with check (bucket_id = 'delivery-proofs' and public.delivery_proof_ok(name, true));
drop policy if exists "preuve livraison: lecture" on storage.objects;
create policy "preuve livraison: lecture" on storage.objects for select to authenticated
  using (bucket_id = 'delivery-proofs' and (public.delivery_proof_ok(name, false) or public.admin_can('pros_read')));

-- ---------------------------------------------------------------- Avis du livreur sur le demandeur
create or replace function public.requester_review(p_job uuid, p_rating integer, p_comment text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs;
begin
  select * into j from delivery_jobs where id = p_job;
  if j.id is null or j.driver_id is distinct from me then raise exception 'Course introuvable.'; end if;
  if j.status <> 'delivered' then raise exception 'Notez après la livraison.'; end if;
  if p_rating not between 1 and 5 then raise exception 'Note invalide.'; end if;
  insert into requester_reviews (job_id, requester_id, driver_id, rating, comment)
  values (p_job, j.requester_id, me, p_rating, nullif(btrim(coalesce(p_comment, '')), ''));
exception when unique_violation then
  raise exception 'Vous avez déjà noté cette course.';
end $$;

-- ---------------------------------------------------------------- Courses ouvertes : les planifiées aussi
create or replace function public.driver_open_jobs()
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); dp record;
begin
  select * into dp from driver_profiles where user_id = me;
  if dp is null or dp.status <> 'approved' then return; end if;
  return query
    select public.delivery_job_json(j, me)
      from delivery_jobs j
     where j.status = 'pending' and j.expires_at > now()
       and (j.driver_id = me
            or (j.driver_id is null and j.governorate_id = dp.governorate_id
                and (j.delegation_id is null or dp.delegation_id is null or j.delegation_id = dp.delegation_id)
                and not exists (select 1 from delivery_job_declines x where x.job_id = j.id and x.driver_id = me)))
       and not public.is_blocked_pair(me, j.requester_id)
     order by j.direct desc, coalesce(j.scheduled_at, j.created_at) asc
     limit 50;
end $$;

-- ---------------------------------------------------------------- Gains : brut, commission, net
create or replace function public.driver_stats()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'today_count', count(*) filter (where status = 'delivered' and delivered_at >= date_trunc('day', now())),
    'today_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= date_trunc('day', now())), 0),
    'week_count', count(*) filter (where status = 'delivered' and delivered_at >= now() - interval '7 days'),
    'week_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= now() - interval '7 days'), 0),
    'month_count', count(*) filter (where status = 'delivered' and delivered_at >= now() - interval '30 days'),
    'month_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= now() - interval '30 days'), 0),
    'commission_due', coalesce(sum(commission) filter (where status = 'delivered' and commission_settled_at is null), 0),
    'commission_pct', coalesce((public.delivery_pricing()->>'commission_pct')::numeric, 0),
    'active', count(*) filter (where status in ('accepted', 'picked_up')))
  from delivery_jobs where driver_id = auth.uid()
$$;

-- ---------------------------------------------------------------- Admin : commissions et statistiques
create or replace function public.admin_driver_payouts()
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('finance', false);
  return query
    select jsonb_build_object('user_id', d.user_id,
             'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), 'phone', p.phone,
             'jobs', count(j.id), 'gross', coalesce(sum(j.price_offer), 0), 'due', coalesce(sum(j.commission), 0))
      from driver_profiles d
      join profiles p on p.id = d.user_id
      join delivery_jobs j on j.driver_id = d.user_id and j.status = 'delivered'
                          and j.commission is not null and j.commission_settled_at is null
     group by d.user_id, p.first_name, p.last_name, p.phone
     order by coalesce(sum(j.commission), 0) desc;
end $$;

create or replace function public.admin_settle_driver(p_user uuid)
returns numeric language plpgsql security definer set search_path = public as $$
declare a uuid; total numeric;
begin
  a := public.admin_begin('finance', false);
  update delivery_jobs set commission_settled_at = now()
   where driver_id = p_user and status = 'delivered' and commission is not null and commission_settled_at is null;
  select coalesce(sum(commission), 0) into total from delivery_jobs
   where driver_id = p_user and commission_settled_at > now() - interval '5 seconds';
  perform public.admin_log(a, 'driver_settle', 'driver', p_user::text, jsonb_build_object('amount', total));
  return total;
end $$;

create or replace function public.admin_delivery_stats(p_days integer)
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
declare since timestamptz := now() - make_interval(days => least(greatest(coalesce(p_days, 30), 1), 365));
begin
  perform public.admin_begin('dashboard', false);
  return query
    select jsonb_build_object(
      'governorate_id', g.id, 'governorate', g.name_fr, 'governorate_ar', g.name_ar,
      'orders', (select count(*) from commerce_orders o join professional_profiles pp on pp.user_id = o.commerce_id
                  where pp.governorate_id = g.id and o.created_at >= since),
      'deliveries', (select count(*) from delivery_jobs j where j.governorate_id = g.id and j.created_at >= since),
      'delivered', (select count(*) from delivery_jobs j where j.governorate_id = g.id and j.status = 'delivered' and j.created_at >= since),
      'drivers', (select count(*) from driver_profiles d where d.governorate_id = g.id and d.status = 'approved'),
      'online', (select count(*) from driver_profiles d where d.governorate_id = g.id and d.status = 'approved' and d.is_online),
      'pending_drivers', (select count(*) from driver_profiles d where d.governorate_id = g.id and d.status = 'pending'))
    from governorates g
    order by 3 desc, 4 desc, g.name_fr;
end $$;

-- Livreur hors ligne automatiquement après 3 h sans activité (évite les « en ligne » oubliés)
create or replace function public.drivers_auto_offline()
returns integer language sql security definer set search_path = public as $$
  with u as (
    update driver_profiles d set is_online = false
     where is_online and coalesce(online_at, updated_at) < now() - interval '3 hours'
       and not exists (select 1 from delivery_jobs j where j.driver_id = d.user_id
                        and (j.status in ('accepted', 'picked_up') or j.driver_loc_at > now() - interval '30 minutes'))
    returning 1)
  select count(*)::int from u
$$;
do $$ begin
  perform cron.unschedule('houmti-drivers-offline');
exception when others then null; end $$;
do $$ begin
  perform cron.schedule('houmti-drivers-offline', '*/20 * * * *', 'select public.drivers_auto_offline()');
exception when others then null; end $$;

-- Garder « en ligne » vivant quand le livreur utilise l'app
create or replace function public.driver_heartbeat()
returns void language sql security definer set search_path = public as $$
  update driver_profiles set online_at = now() where user_id = auth.uid() and is_online
$$;

-- ---------------------------------------------------------------- Droits
revoke all on function public.km_between(double precision, double precision, double precision, double precision) from public, anon;
revoke all on function public.requester_rating(uuid) from public, anon, authenticated;
revoke all on function public.delivery_proof_ok(text, boolean) from public, anon;
revoke all on function public.drivers_auto_offline() from public, anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array[
    'delivery_pricing()',
    'delivery_create(uuid, smallint, integer, text, text, text, numeric, text, uuid, double precision, double precision, double precision, double precision, timestamptz)',
    'delivery_get(uuid)', 'order_delivery_job(uuid)', 'delivery_update_location(double precision, double precision)',
    'delivery_advance(uuid, text, text, text)', 'requester_review(uuid, integer, text)', 'driver_open_jobs()',
    'driver_stats()', 'admin_driver_payouts()', 'admin_settle_driver(uuid)', 'admin_delivery_stats(integer)',
    'driver_heartbeat()']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
