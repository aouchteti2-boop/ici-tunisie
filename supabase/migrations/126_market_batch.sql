-- Nouvelle app LENA — lot 3 : téléphone confirmé par appel, expiration des commandes, photo obligatoire,
-- signalements, codes promo, suivre une boutique, alerte retour en stock, livraison par le commerçant, règlements COD.

-- ---------------------------------------------------------------- Tables
alter table mk.accounts add column if not exists phone_checked_at timestamptz;
alter table mk.accounts add column if not exists phone_checked_by uuid;
alter table mk.orders add column if not exists discount numeric not null default 0;
alter table mk.orders add column if not exists promo_code text;

create table if not exists mk.reports (
  id uuid primary key default gen_random_uuid(),
  reporter uuid not null references auth.users(id),
  target_type text not null check (target_type in ('product', 'merchant')),
  target_id uuid not null,
  reason text not null, details text,
  status text not null default 'open' check (status in ('open', 'closed')),
  action text, note text, closed_at timestamptz,
  created_at timestamptz not null default now()
);
create table if not exists mk.promo_codes (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid references mk.merchants(id) on delete cascade,   -- null = code LENA (toutes boutiques)
  code text not null,
  kind text not null check (kind in ('percent', 'amount')),
  value numeric not null check (value > 0),
  min_subtotal numeric not null default 0,
  max_uses int, used int not null default 0,
  first_order_only boolean not null default false,
  ends_at timestamptz,
  active boolean not null default true,
  created_at timestamptz not null default now()
);
create unique index if not exists mk_promo_code_unique on mk.promo_codes (upper(code), coalesce(merchant_id, '00000000-0000-0000-0000-000000000000'::uuid));
create table if not exists mk.promo_uses (
  promo_id uuid not null references mk.promo_codes(id) on delete cascade,
  client_id uuid not null references auth.users(id),
  order_id uuid not null references mk.orders(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (promo_id, order_id)
);
create table if not exists mk.follows (
  user_id uuid not null references auth.users(id) on delete cascade,
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, merchant_id)
);
create table if not exists mk.stock_alerts (
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id uuid not null references mk.products(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);
create table if not exists mk.settlements (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references mk.companies(id) on delete cascade,
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  amount numeric not null check (amount > 0),
  note text,
  created_by uuid references auth.users(id),
  confirmed_at timestamptz,
  created_at timestamptz not null default now()
);
alter table mk.reports enable row level security;
alter table mk.promo_codes enable row level security;
alter table mk.promo_uses enable row level security;
alter table mk.follows enable row level security;
alter table mk.stock_alerts enable row level security;
alter table mk.settlements enable row level security;
revoke all on mk.reports, mk.promo_codes, mk.promo_uses, mk.follows, mk.stock_alerts, mk.settlements from anon, authenticated;

-- ---------------------------------------------------------------- 1. Téléphone confirmé par un appel du commerçant
create or replace function public.mk_client_reliability(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders; a mk.accounts;
begin
  select * into o from mk.orders where id = p_order;
  if o.id is null or (o.merchant_id is distinct from mk.my_merchant() and not mk.is_admin()) then return null; end if;
  select * into a from mk.accounts where user_id = o.client_id;
  return (select jsonb_build_object('orders', count(*), 'delivered', count(*) filter (where status = 'delivered'),
     'refused', count(*) filter (where status in ('refused')), 'cancelled', count(*) filter (where status = 'cancelled'),
     'with_you', count(*) filter (where merchant_id = o.merchant_id),
     'phone_checked', a.phone_checked_at is not null,
     'first_order', count(*) filter (where status = 'delivered') = 0)
     from mk.orders where phone8 = o.phone8);
end $$;
grant execute on function public.mk_client_reliability(uuid) to authenticated;

create or replace function public.mk_merchant_confirm_phone(p_order uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_order and merchant_id = mk.my_merchant();
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  update mk.accounts set phone_checked_at = now(), phone_checked_by = auth.uid() where user_id = o.client_id and phone8 = o.phone8;
  perform mk.event(p_order, 'phone_checked', 'merchant');
end $$;
grant execute on function public.mk_merchant_confirm_phone(uuid) to authenticated;

-- ---------------------------------------------------------------- 2. Commandes non confirmées en 48 h : annulées
create or replace function mk.expire_orders() returns int language plpgsql security definer set search_path = mk, public as $$
declare o record; n int := 0;
begin
  for o in select * from mk.orders where status = 'pending_merchant' and created_at < now() - interval '48 hours' for update skip locked loop
    update mk.orders set status = 'cancelled', reason = 'Pas de réponse du commerçant en 48 h', updated_at = now() where id = o.id;
    perform mk.event(o.id, 'cancelled', 'system', 'Pas de réponse du commerçant en 48 h');
    perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', o.id, 'number', o.number, 'status', 'cancelled', 'reason', 'expired'));
    perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'order_status',
      jsonb_build_object('order_id', o.id, 'number', o.number, 'status', 'cancelled', 'reason', 'expired'));
    n := n + 1;
  end loop;
  return n;
end $$;
do $$ begin
  perform cron.unschedule('lena-mk-expire') where exists (select 1 from cron.job where jobname = 'lena-mk-expire');
  perform cron.schedule('lena-mk-expire', '17 * * * *', 'select mk.expire_orders()');
end $$;

-- ---------------------------------------------------------------- 3. Étapes livreur : photo obligatoire pour livré / refusé / échec
create or replace function public.mk_driver_step(p_id uuid, p_step text, p_code text default null, p_amount numeric default null,
  p_reason text default null, p_proof text default null) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; nxt text; m_owner uuid;
begin
  select * into o from mk.orders where id = p_id and driver_id = auth.uid() for update;
  if o.id is null then raise exception 'Colis introuvable.'; end if;
  nxt := case
    when p_step = 'picked_up' and o.status = 'assigned_driver' then 'picked_up'
    when p_step = 'in_transit' and o.status = 'picked_up' then 'in_transit'
    when p_step = 'out_for_delivery' and o.status in ('picked_up', 'in_transit') then 'out_for_delivery'
    when p_step = 'delivered' and o.status in ('in_transit', 'out_for_delivery') then 'delivered'
    when p_step in ('refused', 'failed') and o.status in ('in_transit', 'out_for_delivery') then p_step
    when p_step = 'returning' and o.status in ('refused', 'failed') then 'returning'
    when p_step = 'returned' and o.status = 'returning' then 'returned' end;
  if nxt is null then raise exception 'Étape impossible pour ce colis.'; end if;
  if p_proof is not null and p_proof not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  if nxt in ('delivered', 'refused', 'failed') and p_proof is null then raise exception 'Ajoutez une photo du colis (preuve).'; end if;
  if nxt = 'delivered' then
    if btrim(coalesce(p_code, '')) <> o.delivery_code then raise exception 'Code du client incorrect.'; end if;
    if p_amount is null or p_amount < 0 then raise exception 'Écrivez le montant encaissé.'; end if;
    update mk.orders set status = 'delivered', cod_collected = p_amount, cod_collected_at = now(),
      payment_status = case when p_amount >= o.cod_expected then 'collected' else payment_status end,
      proof_path = coalesce(p_proof, proof_path), updated_at = now() where id = p_id;
  elsif nxt in ('refused', 'failed') then
    if char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Choisissez une raison.'; end if;
    update mk.orders set status = nxt, reason = left(btrim(p_reason), 300), proof_path = coalesce(p_proof, proof_path), updated_at = now() where id = p_id;
  else
    update mk.orders set status = nxt, updated_at = now() where id = p_id;
  end if;
  perform mk.event(p_id, nxt, 'driver', coalesce(p_reason, case when nxt = 'delivered' then p_amount::text end));
  select owner_id into m_owner from mk.merchants where id = o.merchant_id;
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', nxt));
  if nxt in ('delivered', 'refused', 'failed', 'returned') and m_owner is distinct from auth.uid() then
    perform mk.notify(m_owner, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', nxt, 'reason', p_reason));
  end if;
  if nxt in ('delivered', 'refused', 'failed', 'returned') and o.company_id is not null then
    perform mk.notify((select owner_id from mk.companies where id = o.company_id), 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', nxt));
  end if;
end $$;
grant execute on function public.mk_driver_step(uuid, text, text, numeric, text, text) to authenticated;

-- Le commerçant, la société et l'admin voient la photo de preuve
create or replace function public.mk_proof_url_allowed(p_order uuid) returns text language plpgsql stable security definer set search_path = mk, public as $$
declare v text := (public.mk_order(p_order))->>'viewer';
begin
  if v is null then return null; end if;
  return (select proof_path from mk.orders where id = p_order);
end $$;
grant execute on function public.mk_proof_url_allowed(uuid) to authenticated;

-- ---------------------------------------------------------------- 4. Signalements
create or replace function public.mk_report(p_type text, p_id uuid, p_reason text, p_details text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if p_type not in ('product', 'merchant') or char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Choisissez une raison.'; end if;
  if exists (select 1 from mk.reports where reporter = auth.uid() and target_id = p_id and status = 'open') then raise exception 'Déjà signalé, merci.'; end if;
  insert into mk.reports (reporter, target_type, target_id, reason, details) values (auth.uid(), p_type, p_id, left(btrim(p_reason), 120), left(p_details, 1000));
  perform mk.notify_admins('report_new', jsonb_build_object('type', p_type, 'id', p_id, 'reason', btrim(p_reason)));
end $$;
grant execute on function public.mk_report(text, uuid, text, text) to authenticated;

create or replace function public.mk_admin_reports(p_status text default 'open') returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(r) - 'reporter' || jsonb_build_object(
      'title', case when r.target_type = 'product' then (select name from mk.products where id = r.target_id) else (select name from mk.merchants where id = r.target_id) end,
      'merchant_id', case when r.target_type = 'product' then (select merchant_id from mk.products where id = r.target_id) else r.target_id end,
      'count', (select count(*) from mk.reports x where x.target_id = r.target_id)) order by r.created_at desc), '[]')
    from mk.reports r where p_status is null or r.status = p_status);
end $$;
grant execute on function public.mk_admin_reports(text) to authenticated;

create or replace function public.mk_admin_report_close(p_id uuid, p_action text, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare r mk.reports; mid uuid;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  select * into r from mk.reports where id = p_id;
  if r.id is null then raise exception 'Signalement introuvable.'; end if;
  if p_action = 'hide_product' and r.target_type = 'product' then
    update mk.products set active = false, updated_at = now() where id = r.target_id returning merchant_id into mid;
    perform mk.notify((select owner_id from mk.merchants where id = mid), 'product_hidden',
      jsonb_build_object('name', (select name from mk.products where id = r.target_id), 'note', p_note));
  elsif p_action = 'suspend_merchant' then
    mid := case when r.target_type = 'product' then (select merchant_id from mk.products where id = r.target_id) else r.target_id end;
    update mk.merchants set status = 'suspended', review_note = coalesce(nullif(btrim(p_note), ''), 'Suspendu après signalements'), updated_at = now() where id = mid;
    insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', mid, 'suspended', p_note, auth.uid());
    perform mk.notify((select owner_id from mk.merchants where id = mid), 'merchant_review', jsonb_build_object('status', 'suspended', 'note', p_note));
  end if;
  update mk.reports set status = 'closed', action = coalesce(p_action, 'none'), note = p_note, closed_at = now()
   where target_id = r.target_id and status = 'open';
  perform public.admin_log(auth.uid(), 'mk_report', 'mk_report', p_id::text, jsonb_build_object('action', p_action));
end $$;
grant execute on function public.mk_admin_report_close(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------- 6. Codes promo
create or replace function mk.promo_find(p_code text, p_merchant uuid, p_client uuid, p_subtotal numeric) returns jsonb
language plpgsql stable security definer set search_path = mk, public as $$
declare pc mk.promo_codes; d numeric;
begin
  select * into pc from mk.promo_codes
   where upper(code) = upper(btrim(p_code)) and active and (merchant_id = p_merchant or merchant_id is null)
   order by merchant_id nulls last limit 1;
  if pc.id is null then raise exception 'Code promo invalide.'; end if;
  if pc.ends_at is not null and pc.ends_at < now() then raise exception 'Code promo expiré.'; end if;
  if pc.max_uses is not null and pc.used >= pc.max_uses then raise exception 'Code promo épuisé.'; end if;
  if p_subtotal < pc.min_subtotal then raise exception 'Code valable dès % DT d''achat.', pc.min_subtotal; end if;
  if exists (select 1 from mk.promo_uses where promo_id = pc.id and client_id = p_client) then raise exception 'Code déjà utilisé.'; end if;
  if pc.first_order_only and exists (select 1 from mk.orders where client_id = p_client and status not in ('rejected', 'cancelled')) then
    raise exception 'Code réservé à la première commande.';
  end if;
  d := case when pc.kind = 'percent' then round(p_subtotal * least(pc.value, 90) / 100, 3) else least(pc.value, p_subtotal) end;
  return jsonb_build_object('id', pc.id, 'code', upper(pc.code), 'discount', d, 'kind', pc.kind, 'value', pc.value, 'lena', pc.merchant_id is null);
end $$;

create or replace function public.mk_promo_check(p_merchant uuid, p_code text, p_subtotal numeric) returns jsonb
language sql stable security definer set search_path = mk, public as $$
  select mk.promo_find(p_code, p_merchant, auth.uid(), p_subtotal)
$$;
grant execute on function public.mk_promo_check(uuid, text, numeric) to authenticated;

create or replace function public.mk_promo_save(p_id uuid, p_code text, p_kind text, p_value numeric, p_min numeric, p_max_uses int,
  p_first_only boolean, p_days int, p_active boolean, p_lena boolean default false) returns uuid
language plpgsql security definer set search_path = mk, public as $$
declare mid uuid; rid uuid;
begin
  if p_lena then
    if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
    mid := null;
  else
    mid := mk.my_merchant();
    if mid is null then raise exception 'Boutique introuvable.'; end if;
  end if;
  if btrim(coalesce(p_code, '')) !~ '^[A-Za-z0-9_-]{3,20}$' then raise exception 'Code : 3 à 20 lettres ou chiffres.'; end if;
  if p_kind not in ('percent', 'amount') or coalesce(p_value, 0) <= 0 or (p_kind = 'percent' and p_value > 90) then raise exception 'Valeur invalide.'; end if;
  if p_id is null then
    insert into mk.promo_codes (merchant_id, code, kind, value, min_subtotal, max_uses, first_order_only, ends_at, active)
    values (mid, upper(btrim(p_code)), p_kind, p_value, coalesce(p_min, 0), p_max_uses, coalesce(p_first_only, false),
            case when p_days > 0 then now() + make_interval(days => p_days) end, coalesce(p_active, true))
    returning id into rid;
  else
    update mk.promo_codes set code = upper(btrim(p_code)), kind = p_kind, value = p_value, min_subtotal = coalesce(p_min, 0), max_uses = p_max_uses,
      first_order_only = coalesce(p_first_only, false), ends_at = case when p_days > 0 then now() + make_interval(days => p_days) else ends_at end,
      active = coalesce(p_active, active)
     where id = p_id and merchant_id is not distinct from mid returning id into rid;
    if rid is null then raise exception 'Code introuvable.'; end if;
  end if;
  return rid;
exception when unique_violation then raise exception 'Ce code existe déjà.';
end $$;
grant execute on function public.mk_promo_save(uuid, text, text, numeric, numeric, int, boolean, int, boolean, boolean) to authenticated;

create or replace function public.mk_my_promos(p_lena boolean default false) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if p_lena and not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(p) order by p.created_at desc), '[]') from mk.promo_codes p
           where (p_lena and p.merchant_id is null) or (not p_lena and p.merchant_id = mk.my_merchant()));
end $$;
grant execute on function public.mk_my_promos(boolean) to authenticated;

-- ---------------------------------------------------------------- 7. Suivre une boutique  /  8. Alerte retour en stock
create or replace function public.mk_follow_toggle(p_merchant uuid) returns boolean language plpgsql security definer set search_path = mk, public as $$
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if exists (select 1 from mk.follows where user_id = auth.uid() and merchant_id = p_merchant) then
    delete from mk.follows where user_id = auth.uid() and merchant_id = p_merchant; return false;
  end if;
  insert into mk.follows (user_id, merchant_id) values (auth.uid(), p_merchant); return true;
end $$;
grant execute on function public.mk_follow_toggle(uuid) to authenticated;

create or replace function public.mk_store_social(p_merchant uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('followers', (select count(*) from mk.follows where merchant_id = p_merchant),
    'following', exists (select 1 from mk.follows where merchant_id = p_merchant and user_id = auth.uid()))
$$;
grant execute on function public.mk_store_social(uuid) to anon, authenticated;

create or replace function public.mk_my_follows() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(mk.merchant_card(m) order by f.created_at desc), '[]') from mk.follows f join mk.merchants m on m.id = f.merchant_id
   where f.user_id = auth.uid() and mk.merchant_public(m)
$$;
grant execute on function public.mk_my_follows() to authenticated;

create or replace function public.mk_stock_alert(p_product uuid) returns boolean language plpgsql security definer set search_path = mk, public as $$
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if exists (select 1 from mk.stock_alerts where user_id = auth.uid() and product_id = p_product) then
    delete from mk.stock_alerts where user_id = auth.uid() and product_id = p_product; return false;
  end if;
  insert into mk.stock_alerts (user_id, product_id) values (auth.uid(), p_product); return true;
end $$;
grant execute on function public.mk_stock_alert(uuid) to authenticated;

create or replace function public.mk_has_stock_alert(p_product uuid) returns boolean language sql stable security definer set search_path = mk, public as $$
  select exists (select 1 from mk.stock_alerts where user_id = auth.uid() and product_id = p_product)
$$;
grant execute on function public.mk_has_stock_alert(uuid) to authenticated;

create or replace function mk.products_after_change() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare u record; m mk.merchants;
begin
  select * into m from mk.merchants where id = new.merchant_id;
  if not mk.merchant_public(m) then return new; end if;
  -- retour en stock
  if tg_op = 'UPDATE' and old.stock <= 0 and new.stock > 0 and new.active then
    for u in delete from mk.stock_alerts where product_id = new.id returning user_id loop
      perform mk.notify(u.user_id, 'back_in_stock', jsonb_build_object('product_id', new.id, 'name', new.name, 'store', m.name));
    end loop;
  end if;
  -- nouveau produit d'une boutique suivie
  if tg_op = 'INSERT' and new.active then
    for u in select user_id from mk.follows where merchant_id = new.merchant_id limit 2000 loop
      perform mk.notify(u.user_id, 'new_product', jsonb_build_object('product_id', new.id, 'name', new.name, 'store', m.name));
    end loop;
  end if;
  return new;
end $$;
drop trigger if exists mk_products_after_change on mk.products;
create trigger mk_products_after_change after insert or update of stock on mk.products for each row execute function mk.products_after_change();

-- Vente flash : prévenir aussi les abonnés de la boutique (sauf ceux déjà prévenus comme anciens clients)
create or replace function mk.flash_after_insert() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare u record; p mk.products; m mk.merchants;
begin
  select * into p from mk.products where id = new.product_id;
  select * into m from mk.merchants where id = new.merchant_id;
  for u in select f.user_id from mk.follows f where f.merchant_id = new.merchant_id
             and not exists (select 1 from mk.orders o where o.client_id = f.user_id and o.merchant_id = new.merchant_id and o.status = 'delivered') limit 2000 loop
    perform mk.notify(u.user_id, 'flash_new', jsonb_build_object('product_id', p.id, 'name', p.name, 'price', new.flash_price, 'store', m.name));
  end loop;
  return new;
end $$;
drop trigger if exists mk_flash_after_insert on mk.flash_offers;
create trigger mk_flash_after_insert after insert on mk.flash_offers for each row execute function mk.flash_after_insert();

-- ---------------------------------------------------------------- 10. Le commerçant livre lui-même
create or replace function public.mk_merchant_self_deliver(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_id and merchant_id = mk.my_merchant() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status not in ('accepted', 'awaiting_assignment') then raise exception 'La livraison est déjà organisée.'; end if;
  update mk.orders set company_id = null, driver_id = auth.uid(), status = 'assigned_driver', updated_at = now() where id = p_id;
  perform mk.event(p_id, 'assigned_driver', 'merchant', 'Livraison par le commerçant');
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'assigned_driver'));
end $$;
grant execute on function public.mk_merchant_self_deliver(uuid) to authenticated;

-- ---------------------------------------------------------------- 11. Règlement du cash (société → commerçant)
create or replace function public.mk_company_balances() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(x order by (x->>'due')::numeric desc), '[]') from (
    select jsonb_build_object('merchant_id', m.id, 'merchant', m.name, 'phone', m.phone,
      'collected', coalesce(sum(o.cod_collected), 0), 'fees', coalesce(sum(o.delivery_fee), 0),
      'paid', (select coalesce(sum(amount), 0) from mk.settlements s where s.company_id = mk.my_company('manager') and s.merchant_id = m.id),
      'pending', (select coalesce(sum(amount), 0) from mk.settlements s where s.company_id = mk.my_company('manager') and s.merchant_id = m.id and s.confirmed_at is null),
      'due', coalesce(sum(o.cod_collected), 0) - coalesce(sum(o.delivery_fee), 0)
             - (select coalesce(sum(amount), 0) from mk.settlements s where s.company_id = mk.my_company('manager') and s.merchant_id = m.id)) x
      from mk.orders o join mk.merchants m on m.id = o.merchant_id
     where o.company_id = mk.my_company('manager') and o.status = 'delivered' group by m.id) z
$$;
grant execute on function public.mk_company_balances() to authenticated;

create or replace function public.mk_settlement_add(p_merchant uuid, p_amount numeric, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare cid uuid := mk.my_company('manager');
begin
  if cid is null then raise exception 'Société introuvable.'; end if;
  if coalesce(p_amount, 0) <= 0 then raise exception 'Montant invalide.'; end if;
  if not exists (select 1 from mk.orders where company_id = cid and merchant_id = p_merchant) then raise exception 'Aucun colis avec ce commerçant.'; end if;
  insert into mk.settlements (company_id, merchant_id, amount, note, created_by) values (cid, p_merchant, p_amount, left(p_note, 300), auth.uid());
  perform mk.notify((select owner_id from mk.merchants where id = p_merchant), 'settlement_new',
    jsonb_build_object('amount', p_amount, 'company', (select name from mk.companies where id = cid)));
end $$;
grant execute on function public.mk_settlement_add(uuid, numeric, text) to authenticated;

create or replace function public.mk_merchant_balances() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'companies', (select coalesce(jsonb_agg(x), '[]') from (
      select jsonb_build_object('company_id', c.id, 'company', c.name, 'phone', c.phone,
        'collected', coalesce(sum(o.cod_collected), 0), 'fees', coalesce(sum(o.delivery_fee), 0),
        'paid', (select coalesce(sum(amount), 0) from mk.settlements s where s.company_id = c.id and s.merchant_id = mk.my_merchant() and s.confirmed_at is not null),
        'due', coalesce(sum(o.cod_collected), 0) - coalesce(sum(o.delivery_fee), 0)
               - (select coalesce(sum(amount), 0) from mk.settlements s where s.company_id = c.id and s.merchant_id = mk.my_merchant() and s.confirmed_at is not null)) x
        from mk.orders o join mk.companies c on c.id = o.company_id
       where o.merchant_id = mk.my_merchant() and o.status = 'delivered' group by c.id) z),
    'settlements', (select coalesce(jsonb_agg(jsonb_build_object('id', s.id, 'company', c.name, 'amount', s.amount, 'note', s.note,
        'at', s.created_at, 'confirmed_at', s.confirmed_at) order by s.created_at desc), '[]')
        from mk.settlements s join mk.companies c on c.id = s.company_id where s.merchant_id = mk.my_merchant()))
$$;
grant execute on function public.mk_merchant_balances() to authenticated;

create or replace function public.mk_settlement_confirm(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare s mk.settlements;
begin
  update mk.settlements set confirmed_at = now() where id = p_id and merchant_id = mk.my_merchant() and confirmed_at is null returning * into s;
  if s.id is null then raise exception 'Règlement introuvable.'; end if;
  perform mk.notify((select owner_id from mk.companies where id = s.company_id), 'settlement_confirmed',
    jsonb_build_object('amount', s.amount, 'merchant', (select name from mk.merchants where id = s.merchant_id)));
end $$;
grant execute on function public.mk_settlement_confirm(uuid) to authenticated;

-- ---------------------------------------------------------------- Commande avec code promo
drop function if exists public.mk_place_order(uuid, jsonb, uuid, text, text);
create or replace function public.mk_place_order(p_merchant uuid, p_items jsonb, p_address_id uuid, p_payment text, p_client_key text, p_promo text default null)
returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare uid uuid := auth.uid(); a mk.accounts; ad mk.addresses; m mk.merchants; it jsonb; p mk.products; q int;
        items jsonb := '[]'; sub numeric := 0; fee numeric; o mk.orders; num text; vlabel text; vprice numeric; fl jsonb; pr jsonb; disc numeric := 0;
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
  if nullif(btrim(coalesce(p_promo, '')), '') is not null then
    pr := mk.promo_find(p_promo, m.id, uid, sub);
    disc := (pr->>'discount')::numeric;
  end if;
  fee := coalesce((select coalesce((c.prices->>ad.governorate)::numeric, (c.prices->>'default')::numeric) from mk.companies c
                    where c.id = m.preferred_company and c.status = 'approved'),
                  ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric, 7);
  num := 'LN-' || to_char(now(), 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 5));
  insert into mk.orders (number, client_id, merchant_id, items, subtotal, delivery_fee, total, payment_method, customer_name, phone, phone8,
    address, city, governorate, instructions, delivery_code, cod_expected, client_key, discount, promo_code)
  values (num, uid, m.id, items, sub, fee, sub - disc + fee, 'cod', a.full_name, a.phone, a.phone8, ad.address, ad.city, ad.governorate, ad.instructions,
    lpad((floor(random() * 10000))::int::text, 4, '0'), sub - disc + fee, p_client_key, disc, pr->>'code')
  returning * into o;
  if pr is not null then
    insert into mk.promo_uses (promo_id, client_id, order_id) values ((pr->>'id')::uuid, uid, o.id);
    update mk.promo_codes set used = used + 1 where id = (pr->>'id')::uuid;
  end if;
  perform mk.event(o.id, 'pending_merchant', 'client');
  insert into mk.agreements (order_id, version, number, snapshot, client_accepted_at)
  values (o.id, 1, 'AC-' || substr(num, 4), jsonb_build_object(
    'order_number', num, 'version', 1,
    'customer', jsonb_build_object('name', a.full_name, 'phone', a.phone, 'phone_verified_at', a.phone_verified_at,
       'address', ad.address, 'city', ad.city, 'governorate', ad.governorate, 'instructions', ad.instructions),
    'merchant', jsonb_build_object('name', m.name, 'phone', m.phone, 'address', m.address, 'governorate', m.governorate,
       'verified', m.verification = 'approved', 'legal', m.legal),
    'items', items, 'subtotal', sub, 'discount', disc, 'promo_code', pr->>'code', 'delivery_fee', fee, 'total', sub - disc + fee, 'payment', 'cod', 'terms', mk.terms_for(m)), now());
  perform mk.notify((select owner_id from mk.merchants where id = m.id), 'order_new', jsonb_build_object('order_id', o.id, 'number', num, 'total', o.total));
  return jsonb_build_object('id', o.id, 'number', num);
end $$;
grant execute on function public.mk_place_order(uuid, jsonb, uuid, text, text, text) to authenticated;
