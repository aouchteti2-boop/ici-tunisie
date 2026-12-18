-- 118 : Phase 1 — suivi des clients par téléphone, blocage après 3 refus, contrat d'achat numérique.
-- Rien n'est supprimé. Les commandes existantes ne changent pas ; seul un nouveau statut « refused » est ajouté.

insert into public.app_settings (key, value)
values ('protection', '{"enabled": false, "test": true, "refusal_limit": 3}'::jsonb)
on conflict (key) do nothing;

-- Numéro réduit aux 8 derniers chiffres : la clé du client sur toute la plateforme
create or replace function public.phone8(p text) returns text
language sql immutable as $$
  select case when length(regexp_replace(coalesce(p, ''), '\D', '', 'g')) >= 8
              then right(regexp_replace(p, '\D', '', 'g'), 8) end
$$;

create or replace function public.protection_settings() returns jsonb
language sql stable security definer set search_path = public as $$
  select s || jsonb_build_object('visible',
           coalesce((s->>'enabled')::boolean, false) or coalesce((s->>'test')::boolean, false)
           or public.admin_role_any() is not null,
           'limit', coalesce((s->>'refusal_limit')::int, 3))
    from (select coalesce((select value from app_settings where key = 'protection'),
                          '{"enabled": false, "test": false, "refusal_limit": 3}'::jsonb) s) x
$$;
grant execute on function public.protection_settings() to anon, authenticated;

-- Nouveau statut : refusée / non récupérée par le client
do $$
declare c text;
begin
  select conname into c from pg_constraint
   where conrelid = 'public.commerce_orders'::regclass and contype = 'c'
     and pg_get_constraintdef(oid) like '%''pending''%''accepted''%''preparing''%';
  if c is null then raise exception 'contrainte de statut introuvable'; end if;
  execute format('alter table public.commerce_orders drop constraint %I', c);
  alter table public.commerce_orders add constraint commerce_orders_status_check check (status in
    ('pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way', 'completed', 'rejected', 'cancelled', 'refused'));
end $$;

create table if not exists public.client_refusals (
  id uuid primary key default gen_random_uuid(),
  phone8 text not null,
  client_id uuid,
  commerce_id uuid,
  order_kind text not null default 'commerce' check (order_kind in ('commerce', 'return_offer', 'social')),
  order_id uuid not null,
  kind text not null check (kind in ('refused', 'not_collected')),
  reason text,
  qualifying boolean not null default true,
  created_by uuid,
  created_at timestamptz not null default now(),
  reviewed_by uuid,
  reviewed_at timestamptz,
  review_note text,
  unique (order_kind, order_id)
);
create index if not exists client_refusals_phone on public.client_refusals (phone8);
alter table public.client_refusals enable row level security;

create table if not exists public.client_blocks (
  phone8 text primary key,
  blocked_at timestamptz not null default now(),
  reason text,
  auto boolean not null default true,
  blocked_by uuid,
  lifted_at timestamptz,
  lifted_by uuid,
  lift_note text
);
alter table public.client_blocks enable row level security;

create or replace function public.phone_is_blocked(p_phone8 text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from client_blocks b where b.phone8 = p_phone8 and b.lifted_at is null)
$$;
revoke all on function public.phone_is_blocked(text) from public, anon, authenticated;

-- Garde : un numéro bloqué ne peut plus commander (numéro saisi ou numéro du compte)
create or replace function public.protection_guard(p_phone text) returns void
language plpgsql stable security definer set search_path = public as $$
declare s jsonb := public.protection_settings(); p text := public.phone8(p_phone); mine text;
begin
  if not (coalesce((s->>'enabled')::boolean, false) or coalesce((s->>'test')::boolean, false)) then return; end if;
  select public.phone8(phone) into mine from profiles where id = auth.uid();
  if (p is not null and public.phone_is_blocked(p)) or (mine is not null and public.phone_is_blocked(mine)) then
    raise exception 'Ce numéro est bloqué sur Lena après plusieurs commandes refusées. Contactez le support Lena.';
  end if;
end $$;
revoke all on function public.protection_guard(text) from public, anon;
grant execute on function public.protection_guard(text) to authenticated;

-- Après un refus : blocage automatique à la limite (3 par défaut)
create or replace function public.protection_check(p_phone8 text) returns boolean
language plpgsql security definer set search_path = public as $$
declare n int; lim int := (public.protection_settings()->>'limit')::int; cid uuid; a record;
begin
  if p_phone8 is null then return false; end if;
  select count(*) into n from client_refusals where phone8 = p_phone8 and qualifying;
  if n >= lim and not public.phone_is_blocked(p_phone8) then
    insert into client_blocks (phone8, reason, auto) values (p_phone8, n || ' commandes refusées', true)
    on conflict (phone8) do update set blocked_at = now(), reason = excluded.reason, auto = true,
      blocked_by = null, lifted_at = null, lifted_by = null, lift_note = null;
    for cid in select id from profiles where public.phone8(phone) = p_phone8 and deleted_at is null loop
      perform public.notify(cid, 'client_blocked', jsonb_build_object('refusals', n));
    end loop;
    for a in select id from profiles where role::text in ('admin_main', 'admin_ops') and is_active loop
      perform public.notify(a.id, 'admin_client_blocked', jsonb_build_object('phone8', p_phone8, 'refusals', n));
    end loop;
    return true;
  end if;
  return false;
end $$;
revoke all on function public.protection_check(text) from public, anon, authenticated;

-- ===================== Contrat d'achat numérique =====================
create table if not exists public.commerce_terms (
  commerce_id uuid primary key,
  delivery_terms text,
  return_terms text,
  warranty_terms text,
  updated_at timestamptz not null default now()
);
alter table public.commerce_terms enable row level security;

insert into public.app_settings (key, value)
values ('agreement_defaults', jsonb_build_object(
  'delivery', 'Livraison à l''adresse indiquée, paiement à la livraison sauf autre accord. Le client vérifie le produit à la réception.',
  'returns', 'Échange ou retour possible sous 3 jours si le produit ne correspond pas à la commande, dans son état d''origine.',
  'warranty', 'Garantie selon le fabricant ou le vendeur. Aucune garantie pour une mauvaise utilisation.'))
on conflict (key) do nothing;

create table if not exists public.order_agreements (
  id uuid primary key default gen_random_uuid(),
  number text unique,
  order_kind text not null check (order_kind in ('commerce', 'return_offer')),
  order_id uuid not null,
  client_id uuid,
  commerce_id uuid,
  client_phone8 text,
  snapshot jsonb not null,
  client_confirmed_at timestamptz,
  merchant_confirmed_at timestamptz,
  history jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now(),
  unique (order_kind, order_id)
);
alter table public.order_agreements enable row level security;

create or replace function public.merchant_terms(p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'delivery', coalesce(nullif(t.delivery_terms, ''), d.value->>'delivery'),
    'returns', coalesce(nullif(t.return_terms, ''), d.value->>'returns'),
    'warranty', coalesce(nullif(t.warranty_terms, ''), d.value->>'warranty'),
    'custom', t.commerce_id is not null)
    from (select value from app_settings where key = 'agreement_defaults') d
    left join commerce_terms t on t.commerce_id = p_commerce
$$;
revoke all on function public.merchant_terms(uuid) from public, anon;

create or replace function public.merchant_info(p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('name', pp.business_name, 'phone', pp.phone, 'address', pp.address_text, 'email', pp.email)
    from professional_profiles pp where pp.user_id = p_commerce
$$;
revoke all on function public.merchant_info(uuid) from public, anon, authenticated;

create or replace function public.trg_commerce_agreement() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into order_agreements (number, order_kind, order_id, client_id, commerce_id, client_phone8, snapshot, client_confirmed_at, history)
    values ('AC-' || upper(substr(replace(new.id::text, '-', ''), 1, 8)), 'commerce', new.id, new.client_id, new.commerce_id,
      public.phone8(new.customer_phone),
      jsonb_build_object(
        'order_number', new.number,
        'customer', jsonb_build_object('name', new.customer_name, 'phone', new.customer_phone, 'address', new.delivery_address),
        'merchant', coalesce(public.merchant_info(new.commerce_id), jsonb_build_object('name', new.seller_name)),
        'items', (select coalesce(jsonb_agg(jsonb_build_object('name', x->>'title', 'options', x->>'variant_name',
                    'quantity', (x->>'quantity')::int, 'unit_price', (x->>'unit_price')::numeric, 'total', (x->>'total')::numeric)), '[]'::jsonb)
                    from jsonb_array_elements(new.items) x),
        'subtotal', new.subtotal, 'discount', coalesce(new.discount, 0) + coalesce(new.points_discount, 0),
        'delivery_fee', new.delivery_fee, 'total', new.total,
        'fulfillment', new.fulfillment, 'payment', coalesce(new.payment_method, case when new.fulfillment = 'delivery' then 'cash_on_delivery' else 'cash_on_pickup' end),
        'terms', public.merchant_terms(new.commerce_id)),
      now(),
      jsonb_build_array(jsonb_build_object('event', 'client_confirmed', 'at', now())))
    on conflict do nothing;
  elsif new.status is distinct from old.status then
    update order_agreements set
      merchant_confirmed_at = case when new.status = 'accepted' and merchant_confirmed_at is null then now() else merchant_confirmed_at end,
      history = history || jsonb_build_array(jsonb_build_object('event', new.status, 'at', now()))
    where order_kind = 'commerce' and order_id = new.id;
  end if;
  return new;
end $$;
drop trigger if exists commerce_agreement on public.commerce_orders;
create trigger commerce_agreement after insert or update of status on public.commerce_orders
  for each row execute function public.trg_commerce_agreement();

-- Les commandes passées avant : un contrat reconstruit (marqué « reconstruit »), sans toucher aux commandes
insert into public.order_agreements (number, order_kind, order_id, client_id, commerce_id, client_phone8, snapshot, client_confirmed_at, merchant_confirmed_at, history)
select 'AC-' || upper(substr(replace(o.id::text, '-', ''), 1, 8)), 'commerce', o.id, o.client_id, o.commerce_id, public.phone8(o.customer_phone),
  jsonb_build_object('order_number', o.number, 'rebuilt', true,
    'customer', jsonb_build_object('name', o.customer_name, 'phone', o.customer_phone, 'address', o.delivery_address),
    'merchant', coalesce(public.merchant_info(o.commerce_id), jsonb_build_object('name', o.seller_name)),
    'items', (select coalesce(jsonb_agg(jsonb_build_object('name', x->>'title', 'options', x->>'variant_name',
                'quantity', (x->>'quantity')::int, 'unit_price', (x->>'unit_price')::numeric, 'total', (x->>'total')::numeric)), '[]'::jsonb)
                from jsonb_array_elements(o.items) x),
    'subtotal', o.subtotal, 'discount', coalesce(o.discount, 0) + coalesce(o.points_discount, 0), 'delivery_fee', o.delivery_fee, 'total', o.total,
    'fulfillment', o.fulfillment, 'payment', o.payment_method, 'terms', public.merchant_terms(o.commerce_id)),
  o.created_at, case when o.status not in ('pending', 'rejected') then coalesce(o.first_responded_at, o.updated_at) end,
  jsonb_build_array(jsonb_build_object('event', 'client_confirmed', 'at', o.created_at), jsonb_build_object('event', o.status, 'at', o.updated_at))
from public.commerce_orders o
on conflict do nothing;

create or replace function public.order_agreement(p_kind text, p_order uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare a order_agreements; uid uuid := auth.uid();
begin
  select * into a from order_agreements where order_kind = p_kind and order_id = p_order;
  if a.id is null then return null; end if;
  if uid is null or (uid is distinct from a.client_id and uid is distinct from a.commerce_id and public.admin_role_any() is null) then
    raise exception 'Contrat introuvable.';
  end if;
  return to_jsonb(a) - 'client_phone8';
end $$;
revoke all on function public.order_agreement(text, uuid) from public, anon;
grant execute on function public.order_agreement(text, uuid) to authenticated;

create or replace function public.my_commerce_terms() returns jsonb
language sql stable security definer set search_path = public as $$
  select public.merchant_terms(auth.uid())
$$;
grant execute on function public.my_commerce_terms() to authenticated;

create or replace function public.set_commerce_terms(p_delivery text, p_returns text, p_warranty text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or not exists (select 1 from professional_profiles where user_id = auth.uid()) then raise exception 'Réservé aux commerces.'; end if;
  insert into commerce_terms (commerce_id, delivery_terms, return_terms, warranty_terms)
  values (auth.uid(), left(btrim(p_delivery), 1000), left(btrim(p_returns), 1000), left(btrim(p_warranty), 1000))
  on conflict (commerce_id) do update set delivery_terms = excluded.delivery_terms, return_terms = excluded.return_terms,
    warranty_terms = excluded.warranty_terms, updated_at = now();
end $$;
revoke all on function public.set_commerce_terms(text, text, text) from public, anon;
grant execute on function public.set_commerce_terms(text, text, text) to authenticated;

-- ===================== Dossier client (par numéro) =====================
create or replace function public.client_record_core(p_phone8 text, p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  with o as (
    select id, number, commerce_id, seller_name, status, total, created_at, 'commerce'::text k from commerce_orders where public.phone8(customer_phone) = p_phone8
    union all
    select id, number, null::uuid, shop_name, status, null::numeric, created_at, 'social' from social_orders where public.phone8(customer_phone) = p_phone8
  ), r as (select * from client_refusals where phone8 = p_phone8)
  select jsonb_build_object(
    'phone8', p_phone8,
    'name', (select customer_name from commerce_orders where public.phone8(customer_phone) = p_phone8 order by created_at desc limit 1),
    'requests', (select count(*) from o),
    'confirmed', (select count(*) from o where status not in ('pending', 'requested', 'rejected', 'cancelled', 'expired', 'unavailable')),
    'delivered', (select count(*) from o where status in ('completed', 'delivered')),
    'refused', (select count(*) from r where qualifying),
    'refused_all', (select count(*) from r),
    'returned', (select count(*) from r where kind = 'refused'),
    'merchants', (select count(distinct commerce_id) from o where commerce_id is not null),
    'limit', (public.protection_settings()->>'limit')::int,
    'blocked', public.phone_is_blocked(p_phone8),
    'block', (select to_jsonb(b) from client_blocks b where b.phone8 = p_phone8),
    'orders', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'number', number, 'shop', seller_name, 'status', status,
                 'total', total, 'at', created_at, 'kind', k) order by created_at desc), '[]'::jsonb)
                 from (select * from o where p_commerce is null or commerce_id = p_commerce order by created_at desc limit 30) z),
    'refusals', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'kind', kind, 'reason', reason, 'qualifying', qualifying,
                 'at', created_at, 'review_note', review_note, 'mine', commerce_id = p_commerce) order by created_at desc), '[]'::jsonb) from r))
$$;
revoke all on function public.client_record_core(text, uuid) from public, anon, authenticated;

-- Commerçant : le dossier d'un client qui a commandé chez lui (compteurs de toute la plateforme, détails de ses commandes à lui)
create or replace function public.client_record(p_phone text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare p text := public.phone8(p_phone); uid uuid := auth.uid();
begin
  if uid is null or p is null then return null; end if;
  if not coalesce((public.protection_settings()->>'visible')::boolean, false) then return null; end if;
  if not exists (select 1 from commerce_orders where commerce_id = uid and public.phone8(customer_phone) = p) then
    raise exception 'Dossier visible seulement pour vos clients.';
  end if;
  return public.client_record_core(p, uid);
end $$;
revoke all on function public.client_record(text) from public, anon;
grant execute on function public.client_record(text) to authenticated;

-- Client : mon statut (fiable / avertissement / bloqué)
create or replace function public.my_protection() returns jsonb
language sql stable security definer set search_path = public as $$
  select case when p is null then jsonb_build_object('visible', (public.protection_settings()->>'visible')::boolean)
    else jsonb_build_object('visible', (public.protection_settings()->>'visible')::boolean,
      'refused', (select count(*) from client_refusals where phone8 = p and qualifying),
      'limit', (public.protection_settings()->>'limit')::int,
      'blocked', public.phone_is_blocked(p)) end
    from (select public.phone8(phone) p from profiles where id = auth.uid()) x
$$;
grant execute on function public.my_protection() to authenticated;

-- Commerçant (ou livreur Lena de la commande) : « le client a refusé » / « jamais récupérée »
create or replace function public.commerce_order_refused(p_order uuid, p_kind text, p_reason text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); o commerce_orders; p text; blocked boolean; driver boolean;
begin
  if p_kind not in ('refused', 'not_collected') then raise exception 'Choix invalide.'; end if;
  select * into o from commerce_orders where id = p_order for update;
  if o.id is null or uid is null then raise exception 'Commande introuvable.'; end if;
  driver := exists (select 1 from delivery_jobs j where j.commerce_order_id = o.id and j.driver_id = uid);
  if uid <> o.commerce_id and not driver then raise exception 'Commande introuvable.'; end if;
  if p_kind = 'refused' and (o.fulfillment <> 'delivery' or o.status not in ('ready', 'picked_up', 'on_the_way')) then
    raise exception 'Possible seulement pour une commande en livraison, prête ou en route.';
  end if;
  if p_kind = 'not_collected' and (o.fulfillment <> 'pickup' or o.status <> 'ready') then
    raise exception 'Possible seulement pour une commande à retirer, prête.';
  end if;
  update commerce_orders set status = 'refused', cancellation_reason = left(coalesce(nullif(btrim(p_reason), ''),
      case p_kind when 'refused' then 'Refusée par le client' else 'Jamais récupérée' end), 300),
      cancelled_by = uid, updated_at = now()
   where id = o.id;
  p := public.phone8(o.customer_phone);
  insert into client_refusals (phone8, client_id, commerce_id, order_id, kind, reason, created_by)
  values (coalesce(p, '00000000'), o.client_id, o.commerce_id, o.id, p_kind, left(btrim(coalesce(p_reason, '')), 300), uid)
  on conflict do nothing;
  -- Phase 2 : le colis devient un colis retourné (s'il existe déjà, rien ne change)
  if to_regclass('public.returned_parcels') is not null then
    execute 'insert into public.returned_parcels (order_id, commerce_id, client_phone8, items, title, order_number, delivery_area, status)
             values ($1, $2, $3, $4, $5, $6, $7, $8) on conflict (order_id) do nothing'
      using o.id, o.commerce_id, p, o.items,
            coalesce((select string_agg((x->>'quantity') || ' × ' || (x->>'title'), ', ') from jsonb_array_elements(o.items) x), o.number),
            o.number, o.delivery_zone,
            case when o.status in ('picked_up', 'on_the_way') then 'returning' else 'back_at_merchant' end;
    perform public.notify(o.commerce_id, 'return_parcel_new', jsonb_build_object('order_id', o.id, 'number', o.number));
  end if;
  blocked := public.protection_check(p);
  if o.client_id is not null then
    perform public.notify(o.client_id, 'order_refused_recorded', jsonb_build_object('order_id', o.id, 'number', o.number,
      'refused', (select count(*) from client_refusals where phone8 = p and qualifying), 'limit', (public.protection_settings()->>'limit')::int));
  end if;
  if driver then
    perform public.notify(o.commerce_id, 'commerce_order_status', jsonb_build_object('order_id', o.id, 'status', 'refused', 'role', 'merchant'));
  end if;
  return jsonb_build_object('ok', true, 'blocked', blocked);
end $$;
revoke all on function public.commerce_order_refused(uuid, text, text) from public, anon;
grant execute on function public.commerce_order_refused(uuid, text, text) to authenticated;

-- ===================== Admin =====================
create or replace function public.admin_clients(p_search text default null, p_filter text default 'all') returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare q text := nullif(btrim(coalesce(p_search, '')), ''); qp text := public.phone8(p_search);
begin
  perform public.admin_begin('commerce', false);
  return (with o as (
      select public.phone8(customer_phone) p, customer_name n, status, created_at from commerce_orders
      union all select public.phone8(customer_phone), customer_name, status, created_at from social_orders
    ), g as (
      select p, (array_agg(n order by created_at desc))[1] name, count(*) orders,
             count(*) filter (where status in ('completed', 'delivered')) delivered, max(created_at) last_at
        from o where p is not null group by p
    )
    select coalesce(jsonb_agg(row order by (row->>'blocked')::boolean desc, (row->>'refused')::int desc, row->>'last_at' desc), '[]'::jsonb) from (
      select jsonb_build_object('phone8', g.p, 'name', g.name, 'orders', g.orders, 'delivered', g.delivered, 'last_at', g.last_at,
               'refused', (select count(*) from client_refusals r where r.phone8 = g.p and r.qualifying),
               'blocked', public.phone_is_blocked(g.p)) row
        from g
       where (q is null or g.name ilike '%' || q || '%' or (qp is not null and g.p = qp) or g.p like '%' || regexp_replace(q, '\D', '', 'g') || '%')
       limit 300) z
    where p_filter = 'all' or (p_filter = 'blocked' and (row->>'blocked')::boolean)
       or (p_filter = 'risky' and (row->>'refused')::int > 0));
end $$;
revoke all on function public.admin_clients(text, text) from public, anon;
grant execute on function public.admin_clients(text, text) to authenticated;

create or replace function public.admin_client_detail(p_phone8 text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('commerce', false);
  return public.client_record_core(p_phone8, null);
end $$;
revoke all on function public.admin_client_detail(text) from public, anon;
grant execute on function public.admin_client_detail(text) to authenticated;

create or replace function public.admin_client_block(p_phone8 text, p_block boolean, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('commerce', true);
  if public.phone8(p_phone8) is null then raise exception 'Numéro invalide.'; end if;
  if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez une raison.'; end if;
  if p_block then
    insert into client_blocks (phone8, reason, auto, blocked_by) values (public.phone8(p_phone8), btrim(p_note), false, a)
    on conflict (phone8) do update set blocked_at = now(), reason = excluded.reason, auto = false, blocked_by = a,
      lifted_at = null, lifted_by = null, lift_note = null;
  else
    update client_blocks set lifted_at = now(), lifted_by = a, lift_note = btrim(p_note)
     where phone8 = public.phone8(p_phone8) and lifted_at is null;
  end if;
  perform public.admin_log(a, case when p_block then 'client_blocked' else 'client_unblocked' end, 'client', public.phone8(p_phone8), jsonb_build_object('note', btrim(p_note)));
end $$;
revoke all on function public.admin_client_block(text, boolean, text) from public, anon;
grant execute on function public.admin_client_block(text, boolean, text) to authenticated;

-- Revoir un refus (ex. le client n'y était pour rien) : il ne compte plus ; débloque si c'était automatique et sous la limite
create or replace function public.admin_refusal_review(p_id uuid, p_qualifying boolean, p_note text) returns void
language plpgsql security definer set search_path = public as $$
declare a uuid; r client_refusals;
begin
  a := public.admin_begin('commerce', true);
  if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez une raison.'; end if;
  update client_refusals set qualifying = p_qualifying, reviewed_by = a, reviewed_at = now(), review_note = btrim(p_note)
   where id = p_id returning * into r;
  if r.id is null then raise exception 'Refus introuvable.'; end if;
  if p_qualifying then perform public.protection_check(r.phone8);
  elsif (select count(*) from client_refusals where phone8 = r.phone8 and qualifying) < (public.protection_settings()->>'limit')::int then
    update client_blocks set lifted_at = now(), lifted_by = a, lift_note = 'Refus revu : ' || btrim(p_note)
     where phone8 = r.phone8 and lifted_at is null and auto;
  end if;
  perform public.admin_log(a, 'refusal_reviewed', 'client', r.phone8, jsonb_build_object('refusal', p_id, 'qualifying', p_qualifying));
end $$;
revoke all on function public.admin_refusal_review(uuid, boolean, text) from public, anon;
grant execute on function public.admin_refusal_review(uuid, boolean, text) to authenticated;

-- Garde dans la prise de commande (boutique + achat depuis un post)
do $$
declare d text; f text;
begin
  foreach f in array array['create_commerce_order', 'social_order_create'] loop
    select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = f;
    if d is null or position('p_customer_phone' in d) = 0 then raise exception '% : introuvable', f; end if;
    if position('protection_guard' in d) = 0 then
      d := regexp_replace(d, '(\$function\$.*?\mbegin\M)', '\1' || E'\n  perform public.protection_guard(p_customer_phone);');
      if position('protection_guard' in d) = 0 then raise exception '% : injection impossible', f; end if;
      execute d;
    end if;
  end loop;
end $$;
