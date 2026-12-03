-- 070 — Commandes régulières (A) et commandes de groupe (B)
-- A) Le client répète une commande automatiquement (jours de la semaine + heure, fuseau Tunis).
--    Une tâche toutes les 5 minutes passe la commande au nom du client avec la même fonction que l'app
--    (create_commerce_order : prix, stock, zone de livraison vérifiés comme d'habitude).
-- B) Des voisins remplissent un panier commun dans la même boutique (code à partager), l'organisateur
--    passe une seule commande ; chacun voit sa part (ses articles + frais de livraison partagés).

-- =====================================================================================
-- A) Commandes régulières
-- =====================================================================================
create table if not exists public.recurring_orders (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.profiles(id) on delete cascade,
  commerce_id uuid not null references public.profiles(id) on delete cascade,
  title text,
  items jsonb not null,
  fulfillment text not null check (fulfillment in ('pickup', 'delivery')),
  delivery_zone text,
  delivery_address text,
  customer_name text not null,
  customer_phone text not null,
  weekdays smallint[] not null check (cardinality(weekdays) between 1 and 7 and weekdays <@ array[1,2,3,4,5,6,7]::smallint[]),
  time_of_day time not null,
  active boolean not null default true,
  skip_next boolean not null default false,
  next_run_at timestamptz,
  last_run_at timestamptz,
  last_order_id uuid references public.commerce_orders(id) on delete set null,
  last_error text,
  fail_count smallint not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists recurring_orders_client_idx on public.recurring_orders (client_id);
create index if not exists recurring_orders_commerce_idx on public.recurring_orders (commerce_id);
create index if not exists recurring_orders_due_idx on public.recurring_orders (next_run_at) where active;
create index if not exists recurring_orders_last_order_idx on public.recurring_orders (last_order_id);
alter table public.recurring_orders enable row level security;

-- Prochaine date (heure de Tunis) après p_after
create or replace function public.recurring_next(p_weekdays smallint[], p_time time, p_after timestamptz)
returns timestamptz language plpgsql stable set search_path = public as $$
declare d date := (p_after at time zone 'Africa/Tunis')::date; i int; cand timestamptz;
begin
  for i in 0..8 loop
    if extract(isodow from d + i)::smallint = any (p_weekdays) then
      cand := ((d + i) + p_time) at time zone 'Africa/Tunis';
      if cand > p_after + interval '1 minute' then return cand; end if;
    end if;
  end loop;
  return null;
end $$;

create or replace function public.recurring_json(r public.recurring_orders)
returns jsonb language sql stable security definer set search_path = public as $$
  select to_jsonb(r) - 'client_id' || jsonb_build_object(
    'shop', (select business_name from professional_profiles where user_id = r.commerce_id),
    'last_order_number', (select number from commerce_orders where id = r.last_order_id))
$$;
revoke all on function public.recurring_json(public.recurring_orders) from public, anon, authenticated;

-- Créer à partir d'une commande déjà passée (mêmes articles, même adresse)
create or replace function public.recurring_order_from_order(p_order uuid, p_weekdays smallint[], p_time time)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); o commerce_orders; rid uuid; its jsonb;
begin
  select * into o from commerce_orders where id = p_order and client_id = me;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if (select count(*) from recurring_orders where client_id = me and active) >= 10 then
    raise exception 'Maximum 10 commandes régulières actives.';
  end if;
  if p_weekdays is null or cardinality(p_weekdays) = 0 or p_time is null then
    raise exception 'Choisissez au moins un jour et une heure.';
  end if;
  select jsonb_agg(jsonb_build_object('product_id', x->>'product_id', 'variant_id', x->>'variant_id',
                                      'quantity', (x->>'quantity')::int))
    into its from jsonb_array_elements(o.items) x;
  insert into recurring_orders (client_id, commerce_id, title, items, fulfillment, delivery_zone, delivery_address,
                                customer_name, customer_phone, weekdays, time_of_day, next_run_at)
  values (me, o.commerce_id, o.seller_name, its, o.fulfillment, o.delivery_zone, o.delivery_address,
          o.customer_name, o.customer_phone, p_weekdays, p_time, public.recurring_next(p_weekdays, p_time, now()))
  returning id into rid;
  return rid;
end $$;

create or replace function public.my_recurring_orders()
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.recurring_json(r) from recurring_orders r where r.client_id = auth.uid() order by r.created_at desc
$$;

create or replace function public.recurring_order_update(p_id uuid, p_active boolean, p_skip_next boolean,
                                                         p_weekdays smallint[], p_time time)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r recurring_orders;
begin
  select * into r from recurring_orders where id = p_id and client_id = auth.uid() for update;
  if r.id is null then raise exception 'Commande régulière introuvable.'; end if;
  update recurring_orders
     set active = coalesce(p_active, active),
         skip_next = coalesce(p_skip_next, skip_next),
         weekdays = coalesce(p_weekdays, weekdays),
         time_of_day = coalesce(p_time, time_of_day),
         fail_count = case when p_active then 0 else fail_count end,
         next_run_at = public.recurring_next(coalesce(p_weekdays, weekdays), coalesce(p_time, time_of_day), now())
   where id = p_id returning * into r;
  return public.recurring_json(r);
end $$;

create or replace function public.recurring_order_delete(p_id uuid)
returns void language sql security definer set search_path = public as $$
  delete from recurring_orders where id = p_id and client_id = auth.uid()
$$;

-- Tâche : passe les commandes dues au nom du client
create or replace function public.recurring_orders_tick()
returns integer language plpgsql security definer set search_path = public as $$
declare r recurring_orders; oid uuid; n integer := 0;
begin
  for r in
    select * from recurring_orders where active and next_run_at <= now()
     order by next_run_at limit 50 for update skip locked
  loop
    if r.skip_next then
      update recurring_orders set skip_next = false, last_run_at = now(),
             next_run_at = public.recurring_next(r.weekdays, r.time_of_day, now()) where id = r.id;
      continue;
    end if;
    begin
      -- la commande est passée « comme le client » (mêmes contrôles que dans l'app)
      perform set_config('request.jwt.claim.sub', r.client_id::text, true);
      perform set_config('request.jwt.claims', json_build_object('sub', r.client_id, 'role', 'authenticated')::text, true);
      oid := public.create_commerce_order(r.commerce_id, r.fulfillment, r.delivery_zone, r.delivery_address,
                                          r.customer_name, r.customer_phone, r.items, null, 0);
      update recurring_orders set last_order_id = oid, last_error = null, fail_count = 0 where id = r.id;
      perform public.notify(r.client_id, 'recurring_order_placed', jsonb_build_object('order_id', oid, 'shop', r.title));
      n := n + 1;
    exception when others then
      update recurring_orders
         set last_error = left(sqlerrm, 300), fail_count = fail_count + 1,
             active = fail_count + 1 < 3
       where id = r.id;
      perform public.notify(r.client_id, 'recurring_order_failed',
                            jsonb_build_object('recurring_id', r.id, 'shop', r.title, 'reason', left(sqlerrm, 200)));
    end;
    update recurring_orders set last_run_at = now(),
           next_run_at = public.recurring_next(r.weekdays, r.time_of_day, now())
     where id = r.id;
  end loop;
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);
  return n;
end $$;
revoke all on function public.recurring_orders_tick() from public, anon, authenticated;

do $$ begin perform cron.unschedule('houmti-recurring-orders'); exception when others then null; end $$;
do $$ begin perform cron.schedule('houmti-recurring-orders', '*/5 * * * *', 'select public.recurring_orders_tick()');
exception when others then null; end $$;

-- =====================================================================================
-- B) Commandes de groupe
-- =====================================================================================
create table if not exists public.group_orders (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  host_id uuid not null references public.profiles(id) on delete cascade,
  commerce_id uuid not null references public.profiles(id) on delete cascade,
  title text check (title is null or length(title) <= 80),
  closes_at timestamptz not null,
  status text not null default 'open' check (status in ('open', 'placed', 'cancelled')),
  order_id uuid references public.commerce_orders(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists group_orders_host_idx on public.group_orders (host_id);
create index if not exists group_orders_commerce_idx on public.group_orders (commerce_id);
create index if not exists group_orders_order_idx on public.group_orders (order_id);

create table if not exists public.group_order_members (
  group_id uuid not null references public.group_orders(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  display_name text,
  items jsonb not null default '[]'::jsonb,
  joined_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (group_id, user_id)
);
create index if not exists group_order_members_user_idx on public.group_order_members (user_id);
alter table public.group_orders enable row level security;
alter table public.group_order_members enable row level security;

-- Prix actuel d'une ligne (variante, prix flash, sinon prix normal)
create or replace function public.group_line_price(p_product uuid, p_variant uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce((select v.price from commerce_product_variants v where v.id = p_variant and v.product_id = p_product),
                  public.product_flash_price(p_product),
                  (select p.price from commerce_products p where p.id = p_product))
$$;
revoke all on function public.group_line_price(uuid, uuid) from public, anon, authenticated;

create or replace function public.group_order_json(g public.group_orders, me uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  with m as (
    select gm.user_id, gm.display_name, gm.items,
           coalesce((select sum(public.group_line_price((x->>'product_id')::uuid, nullif(x->>'variant_id', '')::uuid)
                                * (x->>'quantity')::int)
                       from jsonb_array_elements(gm.items) x), 0) as subtotal,
           coalesce((select jsonb_agg(jsonb_build_object(
                        'product_id', x->>'product_id', 'variant_id', x->>'variant_id', 'quantity', (x->>'quantity')::int,
                        'title', p.title, 'variant_name', v.name,
                        'unit_price', public.group_line_price((x->>'product_id')::uuid, nullif(x->>'variant_id', '')::uuid)))
                       from jsonb_array_elements(gm.items) x
                       left join commerce_products p on p.id = (x->>'product_id')::uuid
                       left join commerce_product_variants v on v.id = nullif(x->>'variant_id', '')::uuid), '[]'::jsonb) as lines
      from group_order_members gm where gm.group_id = g.id
  ), o as (select * from commerce_orders where id = g.order_id)
  select jsonb_build_object(
    'id', g.id, 'code', g.code, 'title', g.title, 'commerce_id', g.commerce_id,
    'shop', (select business_name from professional_profiles where user_id = g.commerce_id),
    'closes_at', g.closes_at, 'status', case when g.status = 'open' and g.closes_at < now() then 'closed' else g.status end,
    'is_host', g.host_id = me, 'is_member', exists (select 1 from group_order_members where group_id = g.id and user_id = me),
    'order_id', g.order_id, 'order_number', (select number from o), 'delivery_fee', (select delivery_fee from o),
    'members', coalesce((select jsonb_agg(jsonb_build_object('user_id', m.user_id, 'name', m.display_name, 'mine', m.user_id = me,
                                  'host', m.user_id = g.host_id, 'subtotal', m.subtotal, 'lines', m.lines)
                                  order by (m.user_id = g.host_id) desc, m.display_name) from m), '[]'::jsonb),
    'total', (select coalesce(sum(subtotal), 0) from m),
    'payers', (select count(*) from m where jsonb_array_length(m.items) > 0))
$$;
revoke all on function public.group_order_json(public.group_orders, uuid) from public, anon, authenticated;

create or replace function public.group_order_check_items(p_commerce uuid, p_items jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare x jsonb; out jsonb := '[]'::jsonb; q int;
begin
  if p_items is null or jsonb_typeof(p_items) <> 'array' then return out; end if;
  if jsonb_array_length(p_items) > 50 then raise exception '50 articles au maximum.'; end if;
  for x in select * from jsonb_array_elements(p_items) loop
    q := coalesce((x->>'quantity')::int, 0);
    if q <= 0 then continue; end if;
    if q > 99 then raise exception 'Quantité trop élevée.'; end if;
    if not exists (select 1 from commerce_products p where p.id = (x->>'product_id')::uuid and p.commerce_id = p_commerce
                    and p.is_active and p.deleted_at is null) then
      raise exception 'Un produit n''est pas disponible dans cette boutique.';
    end if;
    out := out || jsonb_build_array(jsonb_build_object('product_id', x->>'product_id',
                                                       'variant_id', nullif(x->>'variant_id', ''), 'quantity', q));
  end loop;
  return out;
end $$;
revoke all on function public.group_order_check_items(uuid, jsonb) from public, anon, authenticated;

create or replace function public.group_order_create(p_commerce uuid, p_title text, p_minutes integer, p_items jsonb)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); v_code text; gid uuid; nm text;
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  if not public.pro_is_public_commerce(p_commerce) then raise exception 'Cette boutique n''est plus disponible.'; end if;
  if (select count(*) from group_orders where host_id = me and status = 'open' and closes_at > now()) >= 3 then
    raise exception 'Vous avez déjà 3 commandes de groupe ouvertes.';
  end if;
  loop
    v_code := upper(substr(translate(md5(random()::text || clock_timestamp()::text), '01', 'XY'), 1, 6));
    exit when not exists (select 1 from group_orders g where g.code = v_code);
  end loop;
  select btrim(coalesce(first_name, '') || ' ' || coalesce(left(last_name, 1) || '.', '')) into nm from profiles where id = me;
  insert into group_orders (code, host_id, commerce_id, title, closes_at)
  values (v_code, me, p_commerce, nullif(btrim(coalesce(p_title, '')), ''),
          now() + make_interval(mins => least(greatest(coalesce(p_minutes, 60), 15), 24 * 60)))
  returning id into gid;
  insert into group_order_members (group_id, user_id, display_name, items)
  values (gid, me, nm, public.group_order_check_items(p_commerce, p_items));
  return v_code;
end $$;

create or replace function public.group_order_get(p_code text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare g group_orders;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  select * into g from group_orders where code = upper(btrim(p_code));
  if g.id is null then return null; end if;
  return public.group_order_json(g, auth.uid());
end $$;

create or replace function public.group_order_join(p_code text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g group_orders; nm text;
begin
  select * into g from group_orders where code = upper(btrim(p_code)) for update;
  if g.id is null then raise exception 'Code introuvable.'; end if;
  if g.status <> 'open' or g.closes_at < now() then raise exception 'Cette commande de groupe est fermée.'; end if;
  if not exists (select 1 from group_order_members where group_id = g.id and user_id = me) then
    if (select count(*) from group_order_members where group_id = g.id) >= 15 then raise exception 'Le groupe est complet (15 personnes).'; end if;
    select btrim(coalesce(first_name, '') || ' ' || coalesce(left(last_name, 1) || '.', '')) into nm from profiles where id = me;
    insert into group_order_members (group_id, user_id, display_name) values (g.id, me, nm);
    perform public.notify(g.host_id, 'group_order_joined', jsonb_build_object('group_code', g.code, 'name', nm));
  end if;
  return public.group_order_json(g, me);
end $$;

create or replace function public.group_order_set_items(p_code text, p_items jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g group_orders;
begin
  select * into g from group_orders where code = upper(btrim(p_code));
  if g.id is null then raise exception 'Code introuvable.'; end if;
  if g.status <> 'open' or g.closes_at < now() then raise exception 'Cette commande de groupe est fermée.'; end if;
  update group_order_members set items = public.group_order_check_items(g.commerce_id, p_items), updated_at = now()
   where group_id = g.id and user_id = me;
  if not found then raise exception 'Rejoignez d''abord le groupe.'; end if;
  return public.group_order_json(g, me);
end $$;

create or replace function public.group_order_leave(p_code text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g group_orders;
begin
  select * into g from group_orders where code = upper(btrim(p_code));
  if g.id is null then return; end if;
  if g.host_id = me then raise exception 'L''organisateur annule le groupe au lieu de le quitter.'; end if;
  if g.status <> 'open' then raise exception 'La commande est déjà passée.'; end if;
  delete from group_order_members where group_id = g.id and user_id = me;
end $$;

create or replace function public.group_order_cancel(p_code text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g group_orders; r record;
begin
  update group_orders set status = 'cancelled' where code = upper(btrim(p_code)) and host_id = me and status = 'open'
  returning * into g;
  if g.id is null then raise exception 'Commande de groupe introuvable.'; end if;
  for r in select user_id from group_order_members where group_id = g.id and user_id <> me loop
    perform public.notify(r.user_id, 'group_order_cancelled', jsonb_build_object('group_code', g.code));
  end loop;
end $$;

-- Panier commun (toutes les lignes additionnées) : l'organisateur l'envoie au paiement habituel
create or replace function public.group_order_combined(p_code text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare g group_orders;
begin
  select * into g from group_orders where code = upper(btrim(p_code)) and host_id = auth.uid();
  if g.id is null then raise exception 'Réservé à l''organisateur.'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('product_id', pid, 'variant_id', vid, 'quantity', q))
      from (select x->>'product_id' pid, nullif(x->>'variant_id', '') vid, sum((x->>'quantity')::int) q
              from group_order_members gm, jsonb_array_elements(gm.items) x
             where gm.group_id = g.id group by 1, 2) s), '[]'::jsonb);
end $$;

-- La commande est passée : on la relie au groupe et chacun reçoit sa part
create or replace function public.group_order_attach(p_code text, p_order uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); g group_orders; o commerce_orders; payers int; share_fee numeric; r record;
begin
  select * into g from group_orders where code = upper(btrim(p_code)) and host_id = me for update;
  if g.id is null then raise exception 'Réservé à l''organisateur.'; end if;
  select * into o from commerce_orders where id = p_order and client_id = me and commerce_id = g.commerce_id;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  update group_orders set status = 'placed', order_id = p_order where id = g.id returning * into g;
  select count(*) into payers from group_order_members where group_id = g.id and jsonb_array_length(items) > 0;
  share_fee := case when payers > 0 then round(coalesce(o.delivery_fee, 0) / payers, 3) else 0 end;
  for r in
    select gm.user_id,
           coalesce((select sum(public.group_line_price((x->>'product_id')::uuid, nullif(x->>'variant_id', '')::uuid)
                                * (x->>'quantity')::int) from jsonb_array_elements(gm.items) x), 0) as sub
      from group_order_members gm where gm.group_id = g.id and gm.user_id <> me and jsonb_array_length(gm.items) > 0
  loop
    perform public.notify(r.user_id, 'group_order_placed',
                          jsonb_build_object('group_code', g.code, 'order_number', o.number, 'share', r.sub + share_fee));
  end loop;
  return public.group_order_json(g, me);
end $$;

create or replace function public.my_group_orders()
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.group_order_json(g, auth.uid())
    from group_orders g
   where exists (select 1 from group_order_members m where m.group_id = g.id and m.user_id = auth.uid())
     and g.created_at > now() - interval '30 days'
   order by g.created_at desc limit 30
$$;

-- =====================================================================================
do $$
declare f text;
begin
  foreach f in array array[
    'recurring_order_from_order(uuid, smallint[], time)', 'my_recurring_orders()',
    'recurring_order_update(uuid, boolean, boolean, smallint[], time)', 'recurring_order_delete(uuid)',
    'group_order_create(uuid, text, integer, jsonb)', 'group_order_get(text)', 'group_order_join(text)',
    'group_order_set_items(text, jsonb)', 'group_order_leave(text)', 'group_order_cancel(text)',
    'group_order_combined(text)', 'group_order_attach(text, uuid)', 'my_group_orders()']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.recurring_next(smallint[], time, timestamptz) from public, anon;
