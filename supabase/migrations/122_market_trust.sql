-- LENA nouvelle app — étape 2 : refus équitables + recours, retours, ventes flash, litiges, avis,
-- versions du contrat, abonnements et commissions. Tout reste dans le schéma mk.

insert into mk.settings (key, value) values
  ('protection', '{"refusal_limit": 3, "window_days": 90, "return_days": 3}'),
  ('fees', '{"commission_free": 5, "commission_subscribed": 0, "plans": [{"id": "monthly", "months": 1, "price": 49}, {"id": "yearly", "months": 12, "price": 490}]}')
on conflict (key) do nothing;

create or replace function mk.setting_num(p_key text, p_field text, p_default numeric) returns numeric language sql stable security definer set search_path = mk, public as $$
  select coalesce((select (value->>p_field)::numeric from mk.settings where key = p_key), p_default)
$$;

-- ---------------------------------------------------------------- Tables
create table if not exists mk.refusals (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null unique references mk.orders(id) on delete cascade,
  client_id uuid not null references auth.users(id),
  phone8 text,
  reason text,
  status text not null default 'counted' check (status in ('counted', 'appealed', 'cancelled')),
  appeal_text text, appeal_at timestamptz,
  decision_note text, decided_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists mk.flash_offers (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  product_id uuid not null references mk.products(id) on delete cascade,
  flash_price numeric not null check (flash_price > 0),
  qty int not null check (qty > 0), sold int not null default 0,
  starts_at timestamptz not null default now(), ends_at timestamptz not null,
  source_order uuid unique references mk.orders(id),
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create table if not exists mk.disputes (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references mk.orders(id) on delete cascade,
  opened_by uuid not null references auth.users(id), role text not null check (role in ('client', 'merchant')),
  reason text not null, details text, evidence text[] not null default '{}',
  response text, responded_at timestamptz,
  status text not null default 'open' check (status in ('open', 'resolved', 'rejected')),
  resolution text, resolved_at timestamptz,
  created_at timestamptz not null default now()
);
create unique index if not exists mk_disputes_one_open on mk.disputes (order_id) where status = 'open';
create table if not exists mk.reviews (
  order_id uuid primary key references mk.orders(id) on delete cascade,
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  client_id uuid not null references auth.users(id),
  rating int not null check (rating between 1 and 5),
  comment text, reply text, replied_at timestamptz,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists mk.subscription_requests (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  plan text not null, months int not null, price numeric not null,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  note text, created_at timestamptz not null default now(), decided_at timestamptz
);
alter table mk.orders add column if not exists commission numeric not null default 0;
alter table mk.refusals enable row level security;
alter table mk.flash_offers enable row level security;
alter table mk.disputes enable row level security;
alter table mk.reviews enable row level security;
alter table mk.subscription_requests enable row level security;

-- ---------------------------------------------------------------- Contrat : nouvelle version
create or replace function mk.agreement_version(p_order uuid, p_note text, p_extra jsonb default '{}') returns void
language plpgsql security definer set search_path = mk, public as $$
declare g mk.agreements;
begin
  select * into g from mk.agreements where order_id = p_order order by version desc limit 1;
  if g.id is null then return; end if;
  insert into mk.agreements (order_id, version, number, snapshot, client_accepted_at, merchant_accepted_at, change_note)
  values (p_order, g.version + 1, g.number, g.snapshot || jsonb_build_object('version', g.version + 1) || coalesce(p_extra, '{}'),
          g.client_accepted_at, g.merchant_accepted_at, left(p_note, 500));
end $$;

-- ---------------------------------------------------------------- Avant chaque commande : client bloqué ? commission
create or replace function mk.orders_before_insert() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare n int; lim int := mk.setting_num('protection', 'refusal_limit', 3); win int := mk.setting_num('protection', 'window_days', 90);
        m mk.merchants; rate numeric;
begin
  select count(*) into n from mk.refusals r
   where r.status = 'counted' and r.created_at > now() - make_interval(days => win)
     and (r.client_id = new.client_id or (new.phone8 is not null and r.phone8 = new.phone8));
  if n >= lim then
    raise exception 'Commandes suspendues : % colis refusés récemment. Vous pouvez faire un recours depuis Profil > Ma fiabilité.', n;
  end if;
  select * into m from mk.merchants where id = new.merchant_id;
  rate := case when m.subscribed_until >= current_date then mk.setting_num('fees', 'commission_subscribed', 0)
               else mk.setting_num('fees', 'commission_free', 5) end;
  new.commission := round(new.subtotal * rate / 100, 3);
  return new;
end $$;
drop trigger if exists mk_orders_before_insert on mk.orders;
create trigger mk_orders_before_insert before insert on mk.orders for each row execute function mk.orders_before_insert();

-- Refus par faute du client (absent, ne répond pas, refus à la porte) : compté, avec recours possible
create or replace function mk.orders_after_refusal() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if new.status in ('refused', 'failed') and old.status is distinct from new.status
     and (new.status = 'refused' or coalesce(new.reason, '') in ('absent', 'no_answer', 'refused_door'))
     and coalesce(new.reason, '') not in ('wrong_address', 'damaged', 'not_as_described') then
    insert into mk.refusals (order_id, client_id, phone8, reason) values (new.id, new.client_id, new.phone8, new.reason)
    on conflict (order_id) do nothing;
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_after_refusal on mk.orders;
create trigger mk_orders_after_refusal after update of status on mk.orders for each row execute function mk.orders_after_refusal();

-- ---------------------------------------------------------------- Fiabilité et recours (client)
create or replace function public.mk_my_reliability() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'limit', mk.setting_num('protection', 'refusal_limit', 3), 'window_days', mk.setting_num('protection', 'window_days', 90),
    'counted', (select count(*) from mk.refusals r where r.client_id = auth.uid() and r.status = 'counted'
                  and r.created_at > now() - make_interval(days => mk.setting_num('protection', 'window_days', 90)::int)),
    'delivered', (select count(*) from mk.orders o where o.client_id = auth.uid() and o.status = 'delivered'),
    'refusals', (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'number', o.number, 'merchant', m.name, 'reason', r.reason, 'status', r.status,
                   'appeal_text', r.appeal_text, 'decision_note', r.decision_note, 'at', r.created_at) order by r.created_at desc), '[]')
                 from mk.refusals r join mk.orders o on o.id = r.order_id join mk.merchants m on m.id = o.merchant_id where r.client_id = auth.uid()))
$$;
grant execute on function public.mk_my_reliability() to authenticated;

create or replace function public.mk_appeal(p_id uuid, p_text text) returns void language plpgsql security definer set search_path = mk, public as $$
declare r mk.refusals;
begin
  select * into r from mk.refusals where id = p_id and client_id = auth.uid() for update;
  if r.id is null then raise exception 'Refus introuvable.'; end if;
  if r.status <> 'counted' or r.appeal_at is not null then raise exception 'Un seul recours par refus.'; end if;
  if char_length(btrim(coalesce(p_text, ''))) < 10 then raise exception 'Expliquez ce qui s''est passé (10 caractères minimum).'; end if;
  update mk.refusals set status = 'appealed', appeal_text = left(btrim(p_text), 1000), appeal_at = now() where id = p_id;
  perform mk.notify_admins('appeal_new', jsonb_build_object('refusal_id', p_id, 'order_id', r.order_id));
end $$;
grant execute on function public.mk_appeal(uuid, text) to authenticated;

create or replace function public.mk_admin_appeals() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'order_id', r.order_id, 'number', o.number, 'customer', o.customer_name, 'phone', o.phone,
      'merchant', m.name, 'reason', r.reason, 'status', r.status, 'appeal_text', r.appeal_text, 'appeal_at', r.appeal_at, 'decision_note', r.decision_note,
      'at', r.created_at, 'driver_note', (select e.note from mk.order_events e where e.order_id = r.order_id and e.status in ('refused', 'failed') order by e.id desc limit 1))
      order by (r.status = 'appealed') desc, r.created_at desc), '[]')
    from (select * from mk.refusals order by created_at desc limit 300) r join mk.orders o on o.id = r.order_id join mk.merchants m on m.id = o.merchant_id);
end $$;
grant execute on function public.mk_admin_appeals() to authenticated;

create or replace function public.mk_admin_appeal_decide(p_id uuid, p_accept boolean, p_note text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare r mk.refusals;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  select * into r from mk.refusals where id = p_id for update;
  if r.id is null then raise exception 'Refus introuvable.'; end if;
  update mk.refusals set status = case when p_accept then 'cancelled' else 'counted' end, decision_note = nullif(btrim(coalesce(p_note, '')), ''), decided_at = now()
   where id = p_id;
  perform public.admin_log(auth.uid(), 'mk_appeal', 'mk_refusal', p_id::text, jsonb_build_object('accept', p_accept, 'note', p_note));
  perform mk.notify(r.client_id, 'appeal_decided', jsonb_build_object('order_id', r.order_id, 'status', case when p_accept then 'cancelled' else 'counted' end, 'note', p_note));
end $$;
grant execute on function public.mk_admin_appeal_decide(uuid, boolean, text) to authenticated;

-- ---------------------------------------------------------------- Retours
create or replace function public.mk_return_request(p_id uuid, p_reason text, p_proof text default null) returns void
language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; delivered_at timestamptz;
begin
  select * into o from mk.orders where id = p_id and client_id = auth.uid() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status <> 'delivered' then raise exception 'Le retour se demande après la livraison.'; end if;
  select max(created_at) into delivered_at from mk.order_events where order_id = p_id and status = 'delivered';
  if delivered_at < now() - make_interval(days => mk.setting_num('protection', 'return_days', 3)::int) then
    raise exception 'Délai de retour dépassé (% jours). Vous pouvez ouvrir un litige.', mk.setting_num('protection', 'return_days', 3);
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 5 then raise exception 'Expliquez la raison du retour.'; end if;
  if p_proof is not null and p_proof not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  update mk.orders set status = 'return_requested', reason = left(btrim(p_reason), 300), proof_path = coalesce(p_proof, proof_path), updated_at = now() where id = p_id;
  perform mk.event(p_id, 'return_requested', 'client', btrim(p_reason));
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'order_status',
    jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'return_requested', 'reason', btrim(p_reason)));
end $$;
grant execute on function public.mk_return_request(uuid, text, text) to authenticated;

create or replace function public.mk_merchant_return_decide(p_id uuid, p_accept boolean, p_note text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_id and merchant_id = mk.my_merchant() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status <> 'return_requested' then raise exception 'Pas de demande de retour.'; end if;
  if p_accept then
    update mk.orders set status = 'returning', updated_at = now() where id = p_id;
    perform mk.event(p_id, 'returning', 'merchant', p_note);
    perform mk.agreement_version(p_id, 'Retour accepté par le commerçant' || coalesce(' : ' || nullif(btrim(p_note), ''), ''),
      jsonb_build_object('return', jsonb_build_object('accepted', true, 'reason', o.reason, 'note', p_note, 'at', now())));
    perform mk.notify(o.driver_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'returning'));
    perform mk.notify((select owner_id from mk.companies where id = o.company_id), 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'returning'));
  else
    if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Donnez la raison au client.'; end if;
    update mk.orders set status = 'delivered', updated_at = now() where id = p_id;
    perform mk.event(p_id, 'return_refused', 'merchant', p_note);
  end if;
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number,
    'status', case when p_accept then 'returning' else 'return_refused' end, 'reason', p_note));
end $$;
grant execute on function public.mk_merchant_return_decide(uuid, boolean, text) to authenticated;

-- ---------------------------------------------------------------- Ventes flash (dont colis retournés remis en vente)
create or replace function public.mk_flash_save(p_product uuid, p_price numeric, p_qty int, p_hours int, p_source_order uuid default null) returns uuid
language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); p mk.products; o mk.orders; fid uuid; c record; it jsonb; n int := 0;
begin
  select * into p from mk.products where id = p_product and merchant_id = mid;
  if p.id is null then raise exception 'Produit introuvable.'; end if;
  if p_price is null or p_price <= 0 or p_price >= p.price then raise exception 'Le prix flash doit être plus bas que %.', p.price; end if;
  if coalesce(p_qty, 0) < 1 or coalesce(p_hours, 0) not between 1 and 168 then raise exception 'Quantité et durée (1 à 168 h) obligatoires.'; end if;
  if p_source_order is not null then
    select * into o from mk.orders where id = p_source_order and merchant_id = mid and status = 'returned';
    if o.id is null then raise exception 'Colis retourné introuvable.'; end if;
    select x into it from jsonb_array_elements(o.items) x where x->>'product_id' = p.id::text limit 1;
    if it is null then raise exception 'Ce produit n''est pas dans le colis.'; end if;
    -- le produit revient en stock
    update mk.products set stock = stock + least(p_qty, (it->>'qty')::int), updated_at = now() where id = p.id;
  elsif p.stock < p_qty then raise exception 'Stock insuffisant (%).', p.stock;
  end if;
  update mk.flash_offers set active = false where product_id = p.id and active;
  insert into mk.flash_offers (merchant_id, product_id, flash_price, qty, ends_at, source_order)
  values (mid, p.id, p_price, p_qty, now() + make_interval(hours => p_hours), p_source_order) returning id into fid;
  update mk.products set active = true where id = p.id;
  -- prévenir les anciens clients de la boutique
  for c in select distinct client_id from mk.orders where merchant_id = mid and status = 'delivered' limit 500 loop
    perform mk.notify(c.client_id, 'flash_new', jsonb_build_object('product_id', p.id, 'name', p.name, 'price', p_price,
      'store', (select name from mk.merchants where id = mid)));
    n := n + 1;
  end loop;
  return fid;
end $$;
grant execute on function public.mk_flash_save(uuid, numeric, int, int, uuid) to authenticated;

create or replace function public.mk_flash_cancel(p_id uuid) returns void language sql security definer set search_path = mk, public as $$
  update mk.flash_offers set active = false where id = p_id and merchant_id = mk.my_merchant()
$$;
grant execute on function public.mk_flash_cancel(uuid) to authenticated;

create or replace function mk.flash_for(p_product uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', f.id, 'price', f.flash_price, 'ends_at', f.ends_at, 'left', f.qty - f.sold)
    from mk.flash_offers f where f.product_id = p_product and f.active and now() between f.starts_at and f.ends_at and f.sold < f.qty
   order by f.flash_price limit 1
$$;

create or replace function public.mk_flash_live() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(mk.product_card(p, m) || jsonb_build_object('flash', mk.flash_for(p.id)) order by f.ends_at), '[]')
    from mk.flash_offers f join mk.products p on p.id = f.product_id join mk.merchants m on m.id = p.merchant_id
   where f.active and now() between f.starts_at and f.ends_at and f.sold < f.qty and p.active and mk.merchant_public(m)
$$;
grant execute on function public.mk_flash_live() to anon, authenticated;

create or replace function public.mk_merchant_flash() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'product_id', f.product_id, 'name', p.name, 'image', p.images[1], 'price', p.price,
      'flash_price', f.flash_price, 'qty', f.qty, 'sold', f.sold, 'ends_at', f.ends_at, 'from_return', f.source_order is not null,
      'live', f.active and now() between f.starts_at and f.ends_at and f.sold < f.qty) order by f.created_at desc), '[]')
    from mk.flash_offers f join mk.products p on p.id = f.product_id where f.merchant_id = mk.my_merchant()
$$;
grant execute on function public.mk_merchant_flash() to authenticated;

create or replace function public.mk_home() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'categories', (select coalesce(jsonb_agg(to_jsonb(c) order by c.sort), '[]') from mk.categories c),
    'flash', public.mk_flash_live(),
    'stores', (select coalesce(jsonb_agg(mk.merchant_card(m) order by m.verification = 'approved' desc, m.ratings_count desc, m.created_at desc), '[]')
                 from (select * from mk.merchants m where mk.merchant_public(m) limit 12) m),
    'latest', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.created_at desc), '[]') from
                 (select p.* from mk.products p join mk.merchants m on m.id = p.merchant_id where p.active and mk.merchant_public(m) order by p.created_at desc limit 12) p
                 join mk.merchants m on m.id = p.merchant_id),
    'popular', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.sold desc), '[]') from
                 (select p.* from mk.products p join mk.merchants m on m.id = p.merchant_id where p.active and mk.merchant_public(m) order by p.sold desc, p.created_at desc limit 12) p
                 join mk.merchants m on m.id = p.merchant_id))
$$;
grant execute on function public.mk_home() to anon, authenticated;

create or replace function public.mk_product(p_id uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select to_jsonb(p) || jsonb_build_object('merchant', mk.merchant_card(m), 'terms', mk.terms_for(m), 'flash', mk.flash_for(p.id),
    'delivery_fee', coalesce((select (c.prices->>'default')::numeric from mk.companies c where c.id = m.preferred_company and c.status = 'approved'),
                             ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric))
    from mk.products p join mk.merchants m on m.id = p.merchant_id
   where p.id = p_id and ((p.active and mk.merchant_public(m)) or m.owner_id = auth.uid() or mk.is_admin())
$$;
grant execute on function public.mk_product(uuid) to anon, authenticated;

-- ---------------------------------------------------------------- Litiges
create or replace function public.mk_dispute_open(p_order uuid, p_reason text, p_details text, p_evidence text[] default '{}') returns uuid
language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; role text; did uuid; img text; other uuid;
begin
  select * into o from mk.orders where id = p_order;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  role := case when o.client_id = auth.uid() then 'client' when o.merchant_id = mk.my_merchant() then 'merchant' end;
  if role is null then raise exception 'Commande introuvable.'; end if;
  if o.status in ('pending_merchant', 'cancelled', 'rejected') then raise exception 'Pas de litige possible à ce stade.'; end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 3 or char_length(btrim(coalesce(p_details, ''))) < 10 then raise exception 'Raison et explication (10 caractères min.) obligatoires.'; end if;
  foreach img in array coalesce(p_evidence, '{}') loop
    if img not like auth.uid()::text || '/%' then raise exception 'Pièce jointe invalide.'; end if;
  end loop;
  insert into mk.disputes (order_id, opened_by, role, reason, details, evidence) values (p_order, auth.uid(), role, left(btrim(p_reason), 120), left(btrim(p_details), 2000), coalesce(p_evidence, '{}'))
  returning id into did;
  perform mk.event(p_order, 'dispute_opened', role, btrim(p_reason));
  other := case when role = 'client' then (select owner_id from mk.merchants where id = o.merchant_id) else o.client_id end;
  perform mk.notify(other, 'dispute_new', jsonb_build_object('order_id', p_order, 'number', o.number));
  perform mk.notify_admins('dispute_new', jsonb_build_object('order_id', p_order, 'number', o.number));
  return did;
exception when unique_violation then raise exception 'Un litige est déjà ouvert pour cette commande.';
end $$;
grant execute on function public.mk_dispute_open(uuid, text, text, text[]) to authenticated;

create or replace function public.mk_dispute_respond(p_id uuid, p_text text) returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders;
begin
  select * into d from mk.disputes where id = p_id and status = 'open' for update;
  if d.id is null then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  if not ((d.role = 'client' and o.merchant_id = mk.my_merchant()) or (d.role = 'merchant' and o.client_id = auth.uid())) then raise exception 'Litige introuvable.'; end if;
  if char_length(btrim(coalesce(p_text, ''))) < 3 then raise exception 'Écrivez votre réponse.'; end if;
  update mk.disputes set response = left(btrim(p_text), 2000), responded_at = now() where id = p_id;
  perform mk.notify_admins('dispute_reply', jsonb_build_object('order_id', d.order_id, 'number', o.number));
  perform mk.notify(d.opened_by, 'dispute_reply', jsonb_build_object('order_id', d.order_id, 'number', o.number));
end $$;
grant execute on function public.mk_dispute_respond(uuid, text) to authenticated;

create or replace function public.mk_admin_disputes(p_status text default 'open') returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(d) || jsonb_build_object('number', o.number, 'customer', o.customer_name, 'merchant', m.name, 'order_status', o.status, 'total', o.total)
      order by d.created_at desc), '[]')
    from mk.disputes d join mk.orders o on o.id = d.order_id join mk.merchants m on m.id = o.merchant_id
   where p_status is null or d.status = p_status);
end $$;
grant execute on function public.mk_admin_disputes(text) to authenticated;

create or replace function public.mk_admin_dispute_resolve(p_id uuid, p_status text, p_resolution text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_status not in ('resolved', 'rejected') or char_length(btrim(coalesce(p_resolution, ''))) < 3 then raise exception 'Décision et explication obligatoires.'; end if;
  select * into d from mk.disputes where id = p_id and status = 'open' for update;
  if d.id is null then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  update mk.disputes set status = p_status, resolution = left(btrim(p_resolution), 2000), resolved_at = now() where id = p_id;
  perform mk.event(d.order_id, 'dispute_' || p_status, 'admin', btrim(p_resolution));
  perform mk.agreement_version(d.order_id, 'Litige ' || case when p_status = 'resolved' then 'résolu' else 'rejeté' end || ' : ' || btrim(p_resolution),
    jsonb_build_object('dispute', jsonb_build_object('reason', d.reason, 'status', p_status, 'resolution', btrim(p_resolution), 'at', now())));
  perform public.admin_log(auth.uid(), 'mk_dispute', 'mk_dispute', p_id::text, jsonb_build_object('status', p_status));
  perform mk.notify(o.client_id, 'dispute_decided', jsonb_build_object('order_id', o.id, 'number', o.number, 'status', p_status, 'note', btrim(p_resolution)));
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'dispute_decided',
    jsonb_build_object('order_id', o.id, 'number', o.number, 'status', p_status, 'note', btrim(p_resolution)));
end $$;
grant execute on function public.mk_admin_dispute_resolve(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------- Avis
create or replace function mk.refresh_rating(p_merchant uuid) returns void language sql security definer set search_path = mk, public as $$
  update mk.merchants set rating = (select round(avg(rating)::numeric, 1) from mk.reviews where merchant_id = p_merchant),
    ratings_count = (select count(*) from mk.reviews where merchant_id = p_merchant) where id = p_merchant
$$;

create or replace function public.mk_review_save(p_order uuid, p_rating int, p_comment text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_order and client_id = auth.uid();
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status not in ('delivered', 'returned') then raise exception 'L''avis se donne après la livraison.'; end if;
  if p_rating not between 1 and 5 then raise exception 'Note de 1 à 5.'; end if;
  insert into mk.reviews (order_id, merchant_id, client_id, rating, comment) values (p_order, o.merchant_id, auth.uid(), p_rating, left(nullif(btrim(coalesce(p_comment, '')), ''), 1000))
  on conflict (order_id) do update set rating = excluded.rating, comment = excluded.comment, updated_at = now();
  perform mk.refresh_rating(o.merchant_id);
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'review_new', jsonb_build_object('order_id', p_order, 'number', o.number, 'rating', p_rating));
end $$;
grant execute on function public.mk_review_save(uuid, int, text) to authenticated;

create or replace function public.mk_review_reply(p_order uuid, p_reply text) returns void language sql security definer set search_path = mk, public as $$
  update mk.reviews set reply = left(nullif(btrim(coalesce(p_reply, '')), ''), 1000), replied_at = now() where order_id = p_order and merchant_id = mk.my_merchant()
$$;
grant execute on function public.mk_review_reply(uuid, text) to authenticated;

create or replace function public.mk_store_reviews(p_merchant uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('rating', r.rating, 'comment', r.comment, 'reply', r.reply, 'at', r.created_at,
      'name', split_part(coalesce(a.full_name, ''), ' ', 1)) order by r.created_at desc), '[]')
    from (select * from mk.reviews where merchant_id = p_merchant order by created_at desc limit 50) r left join mk.accounts a on a.user_id = r.client_id
$$;
grant execute on function public.mk_store_reviews(uuid) to anon, authenticated;

-- Tout ce qui entoure une commande : avis, litiges, refus, retour possible
create or replace function public.mk_order_extras(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders; role text; delivered_at timestamptz;
begin
  role := (public.mk_order(p_order))->>'viewer';
  select * into o from mk.orders where id = p_order;
  select max(created_at) into delivered_at from mk.order_events where order_id = p_order and status = 'delivered';
  return jsonb_build_object(
    'review', (select to_jsonb(r) from mk.reviews r where r.order_id = p_order),
    'disputes', (select coalesce(jsonb_agg(to_jsonb(d) - 'opened_by' order by d.created_at desc), '[]') from mk.disputes d where d.order_id = p_order),
    'refusal', case when role in ('client', 'admin') then (select to_jsonb(r) - 'phone8' from mk.refusals r where r.order_id = p_order) end,
    'can_return', role = 'client' and o.status = 'delivered'
                  and delivered_at > now() - make_interval(days => mk.setting_num('protection', 'return_days', 3)::int),
    'return_days', mk.setting_num('protection', 'return_days', 3),
    'can_dispute', role in ('client', 'merchant') and o.status not in ('pending_merchant', 'cancelled', 'rejected')
                   and not exists (select 1 from mk.disputes d where d.order_id = p_order and d.status = 'open'),
    'can_review', role = 'client' and o.status in ('delivered', 'returned'));
end $$;
grant execute on function public.mk_order_extras(uuid) to authenticated;

-- ---------------------------------------------------------------- Abonnements et commissions
create or replace function public.mk_fees() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select value from mk.settings where key = 'fees'
$$;
grant execute on function public.mk_fees() to anon, authenticated;

create or replace function public.mk_merchant_billing() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'fees', (select value from mk.settings where key = 'fees'),
    'subscribed_until', (select subscribed_until from mk.merchants where id = mk.my_merchant()),
    'commission_due', (select coalesce(sum(commission), 0) from mk.orders where merchant_id = mk.my_merchant() and status = 'delivered'),
    'commission_30d', (select coalesce(sum(commission), 0) from mk.orders where merchant_id = mk.my_merchant() and status = 'delivered' and created_at > now() - interval '30 days'),
    'requests', (select coalesce(jsonb_agg(to_jsonb(s) order by s.created_at desc), '[]') from mk.subscription_requests s where s.merchant_id = mk.my_merchant()))
$$;
grant execute on function public.mk_merchant_billing() to authenticated;

create or replace function public.mk_subscription_request(p_plan text) returns void language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); pl jsonb;
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  select x into pl from mk.settings s, jsonb_array_elements(s.value->'plans') x where s.key = 'fees' and x->>'id' = p_plan;
  if pl is null then raise exception 'Formule inconnue.'; end if;
  if exists (select 1 from mk.subscription_requests where merchant_id = mid and status = 'pending') then raise exception 'Une demande est déjà en attente.'; end if;
  insert into mk.subscription_requests (merchant_id, plan, months, price) values (mid, p_plan, (pl->>'months')::int, (pl->>'price')::numeric);
  perform mk.notify_admins('subscription_new', jsonb_build_object('merchant_id', mid, 'name', (select name from mk.merchants where id = mid), 'plan', p_plan));
end $$;
grant execute on function public.mk_subscription_request(text) to authenticated;

create or replace function public.mk_admin_billing() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'fees', (select value from mk.settings where key = 'fees'),
    'requests', (select coalesce(jsonb_agg(to_jsonb(s) || jsonb_build_object('merchant', m.name, 'subscribed_until', m.subscribed_until)
                   order by (s.status = 'pending') desc, s.created_at desc), '[]')
                 from mk.subscription_requests s join mk.merchants m on m.id = s.merchant_id),
    'commissions', (select coalesce(jsonb_agg(x order by (x->>'due')::numeric desc), '[]') from (
                   select jsonb_build_object('merchant', m.name, 'subscribed_until', m.subscribed_until,
                     'due', coalesce(sum(o.commission) filter (where o.status = 'delivered'), 0),
                     'orders', count(o.id) filter (where o.status = 'delivered')) x
                   from mk.merchants m left join mk.orders o on o.merchant_id = m.id group by m.id) z),
    'total_due', (select coalesce(sum(commission), 0) from mk.orders where status = 'delivered'));
end $$;
grant execute on function public.mk_admin_billing() to authenticated;

create or replace function public.mk_admin_subscription_decide(p_id uuid, p_accept boolean, p_note text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare s mk.subscription_requests;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  select * into s from mk.subscription_requests where id = p_id and status = 'pending' for update;
  if s.id is null then raise exception 'Demande introuvable.'; end if;
  update mk.subscription_requests set status = case when p_accept then 'approved' else 'rejected' end, note = p_note, decided_at = now() where id = p_id;
  if p_accept then
    update mk.merchants set subscribed_until = greatest(coalesce(subscribed_until, current_date), current_date) + make_interval(months => s.months), plan = s.plan, updated_at = now()
     where id = s.merchant_id;
  end if;
  perform public.admin_log(auth.uid(), 'mk_subscription', 'mk_merchant', s.merchant_id::text, jsonb_build_object('accept', p_accept, 'plan', s.plan));
  perform mk.notify((select owner_id from mk.merchants where id = s.merchant_id), 'subscription_decided',
    jsonb_build_object('status', case when p_accept then 'approved' else 'rejected' end, 'plan', s.plan, 'note', p_note));
end $$;
grant execute on function public.mk_admin_subscription_decide(uuid, boolean, text) to authenticated;

create or replace function public.mk_admin_settings_set(p_key text, p_value jsonb) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_key not in ('fees', 'protection', 'agreement_terms') or jsonb_typeof(p_value) <> 'object' then raise exception 'Réglage invalide.'; end if;
  insert into mk.settings (key, value, updated_at) values (p_key, p_value, now()) on conflict (key) do update set value = excluded.value, updated_at = now();
  perform public.admin_log(auth.uid(), 'mk_settings', 'mk_settings', p_key, p_value);
end $$;
grant execute on function public.mk_admin_settings_set(text, jsonb) to authenticated;

create or replace function public.mk_admin_settings() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select jsonb_object_agg(key, value) from mk.settings);
end $$;
grant execute on function public.mk_admin_settings() to authenticated;

revoke all on all tables in schema mk from anon, authenticated;

-- Commande : prix flash
create or replace function public.mk_place_order(p_merchant uuid, p_items jsonb, p_address_id uuid, p_payment text, p_client_key text)
returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare uid uuid := auth.uid(); a mk.accounts; ad mk.addresses; m mk.merchants; it jsonb; p mk.products; q int;
        items jsonb := '[]'; sub numeric := 0; fee numeric; o mk.orders; num text; vlabel text; vprice numeric; fl jsonb;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  select * into o from mk.orders where client_id = uid and client_key = p_client_key;
  if o.id is not null then return jsonb_build_object('id', o.id, 'number', o.number, 'duplicate', true); end if;
  select * into a from mk.accounts where user_id = uid;
  if a.phone_verified_at is null then raise exception 'Vérifiez votre numéro de téléphone avant de commander.'; end if;
  if char_length(btrim(coalesce(a.full_name, ''))) < 2 then raise exception 'Complétez votre nom.'; end if;
  select * into ad from mk.addresses where id = p_address_id and user_id = uid;
  if ad.id is null then raise exception 'Choisissez une adresse de livraison.'; end if;
  select * into m from mk.merchants where id = p_merchant for share;
  if m.id is null or not mk.merchant_public(m) then raise exception 'Ce commerçant n''est pas disponible.'; end if;
  if m.owner_id = uid then raise exception 'Vous ne pouvez pas commander dans votre propre boutique.'; end if;
  if coalesce(p_payment, 'cod') <> 'cod' then raise exception 'Le paiement en ligne arrive bientôt. Choisissez le paiement à la livraison.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 or jsonb_array_length(p_items) > 30 then raise exception 'Panier vide.'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    q := greatest(1, least(coalesce((it->>'qty')::int, 1), 50));
    select * into p from mk.products where id = (it->>'product_id')::uuid and merchant_id = m.id and active for update;
    if p.id is null then raise exception 'Un produit n''est plus disponible.'; end if;
    vlabel := nullif(btrim(coalesce(it->>'variant', '')), '');
    vprice := p.price;
    if vlabel is not null then
      select coalesce((v->>'price')::numeric, p.price) into vprice from jsonb_array_elements(p.variants) v where v->>'label' = vlabel limit 1;
      if vprice is null then raise exception 'Variante introuvable : %', vlabel; end if;
    end if;
    -- vente flash : prix réduit tant qu'il reste des pièces flash
    fl := mk.flash_for(p.id);
    if fl is not null and (fl->>'left')::int >= q then
      vprice := least(vprice, (fl->>'price')::numeric);
      update mk.flash_offers set sold = sold + q where id = (fl->>'id')::uuid;
    end if;
    if p.stock < q then raise exception 'Stock insuffisant pour « % » (reste %).', p.name, p.stock; end if;
    items := items || jsonb_build_array(jsonb_build_object('product_id', p.id, 'name', p.name, 'variant', vlabel, 'qty', q,
      'unit_price', vprice, 'total', vprice * q, 'image', p.images[1], 'specs', p.specs));
    sub := sub + vprice * q;
  end loop;
  fee := coalesce((select coalesce((c.prices->>ad.governorate)::numeric, (c.prices->>'default')::numeric) from mk.companies c
                    where c.id = m.preferred_company and c.status = 'approved'),
                  ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric, 7);
  num := 'LN-' || to_char(now(), 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 5));
  insert into mk.orders (number, client_id, merchant_id, items, subtotal, delivery_fee, total, payment_method, customer_name, phone, phone8,
    address, city, governorate, instructions, delivery_code, cod_expected, client_key)
  values (num, uid, m.id, items, sub, fee, sub + fee, 'cod', a.full_name, a.phone, a.phone8, ad.address, ad.city, ad.governorate, ad.instructions,
    lpad((floor(random() * 10000))::int::text, 4, '0'), sub + fee, p_client_key)
  returning * into o;
  perform mk.event(o.id, 'pending_merchant', 'client');
  insert into mk.agreements (order_id, version, number, snapshot, client_accepted_at)
  values (o.id, 1, 'AC-' || substr(num, 4), jsonb_build_object(
    'order_number', num, 'version', 1,
    'customer', jsonb_build_object('name', a.full_name, 'phone', a.phone, 'phone_verified_at', a.phone_verified_at,
       'address', ad.address, 'city', ad.city, 'governorate', ad.governorate, 'instructions', ad.instructions),
    'merchant', jsonb_build_object('name', m.name, 'phone', m.phone, 'address', m.address, 'governorate', m.governorate,
       'verified', m.verification = 'approved', 'legal', m.legal),
    'items', items, 'subtotal', sub, 'delivery_fee', fee, 'total', sub + fee, 'payment', 'cod', 'terms', mk.terms_for(m)), now());
  perform mk.notify((select owner_id from mk.merchants where id = m.id), 'order_new', jsonb_build_object('order_id', o.id, 'number', num, 'total', o.total));
  return jsonb_build_object('id', o.id, 'number', num);
end $$;
grant execute on function public.mk_place_order(uuid, jsonb, uuid, text, text) to authenticated;
