-- LENA : codes LENA par gouvernorat et personnels, livraison offerte, parrainage, alerte baisse de prix,
-- photo du colis, signature à la livraison, protection automatique, paiements des commissions.

-- ================================================================ Codes promo : gouvernorat + code personnel
alter table mk.promo_codes add column if not exists governorate text;
alter table mk.promo_codes add column if not exists owner_id uuid references auth.users(id) on delete cascade;

create or replace function mk.promo_find(p_code text, p_merchant uuid, p_client uuid, p_subtotal numeric) returns jsonb
language plpgsql stable security definer set search_path = mk, public as $$
declare pc mk.promo_codes; d numeric;
begin
  select * into pc from mk.promo_codes
   where upper(code) = upper(btrim(p_code)) and active and (merchant_id = p_merchant or merchant_id is null)
   order by merchant_id nulls last limit 1;
  if pc.id is null then raise exception 'Code promo invalide.'; end if;
  if pc.owner_id is not null and pc.owner_id is distinct from p_client then raise exception 'Code promo invalide.'; end if;
  if pc.ends_at is not null and pc.ends_at < now() then raise exception 'Code promo expiré.'; end if;
  if pc.max_uses is not null and pc.used >= pc.max_uses then raise exception 'Code promo épuisé.'; end if;
  if p_subtotal < pc.min_subtotal then raise exception 'Code valable dès % DT d''achat.', pc.min_subtotal; end if;
  if exists (select 1 from mk.promo_uses where promo_id = pc.id and client_id = p_client) then raise exception 'Code déjà utilisé.'; end if;
  if pc.first_order_only and exists (select 1 from mk.orders where client_id = p_client and status not in ('rejected', 'cancelled')) then
    raise exception 'Code réservé à la première commande.';
  end if;
  if pc.governorate is not null and not exists (select 1 from mk.addresses where user_id = p_client and governorate = pc.governorate) then
    raise exception 'Code valable seulement à %.', pc.governorate;
  end if;
  d := case when pc.kind = 'percent' then round(p_subtotal * least(pc.value, 90) / 100, 3) else least(pc.value, p_subtotal) end;
  return jsonb_build_object('id', pc.id, 'code', upper(pc.code), 'discount', d, 'kind', pc.kind, 'value', pc.value, 'lena', pc.merchant_id is null);
end $$;

create or replace function public.mk_admin_promo_gov(p_id uuid, p_gov text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  update mk.promo_codes set governorate = nullif(btrim(coalesce(p_gov, '')), '') where id = p_id and merchant_id is null;
end $$;

-- Mes codes personnels (parrainage)
create or replace function public.mk_my_codes() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('code', p.code, 'kind', p.kind, 'value', p.value, 'used', exists (select 1 from mk.promo_uses u where u.promo_id = p.id),
      'ends_at', p.ends_at) order by p.created_at desc), '[]')
    from mk.promo_codes p where p.owner_id = auth.uid()
$$;

-- ================================================================ Livraison offerte dès X DT (réglage plateforme)
create or replace function mk.trg_free_delivery() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare lim numeric := mk.setting_num('platform', 'free_delivery_above', 0);
begin
  if lim > 0 and new.subtotal - coalesce(new.discount, 0) >= lim and new.delivery_fee > 0 then
    new.total := new.total - new.delivery_fee;
    if new.cod_expected is not null then new.cod_expected := greatest(new.cod_expected - new.delivery_fee, 0); end if;
    new.delivery_fee := 0;
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_free_delivery on mk.orders;
create trigger mk_orders_free_delivery before insert on mk.orders for each row execute function mk.trg_free_delivery();

-- ================================================================ Parrainage
alter table mk.accounts add column if not exists referral_code text;
alter table mk.accounts add column if not exists referred_by uuid references auth.users(id);
alter table mk.accounts add column if not exists referral_rewarded_at timestamptz;
create unique index if not exists mk_accounts_referral on mk.accounts (referral_code) where referral_code is not null;

create or replace function public.mk_my_referral() returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare c text; tries int := 0;
begin
  if auth.uid() is null then raise exception 'Connectez-vous.'; end if;
  select referral_code into c from mk.accounts where user_id = auth.uid();
  while c is null and tries < 5 loop
    begin
      c := 'L' || upper(substr(md5(random()::text || auth.uid()::text), 1, 6));
      update mk.accounts set referral_code = c where user_id = auth.uid();
      if not found then raise exception 'Complétez votre profil d''abord.'; end if;
    exception when unique_violation then c := null; tries := tries + 1;
    end;
  end loop;
  return jsonb_build_object('code', c, 'reward', mk.setting_num('platform', 'referral_reward', 5),
    'friends', (select count(*) from mk.accounts where referred_by = auth.uid()),
    'rewarded', (select count(*) from mk.accounts where referred_by = auth.uid() and referral_rewarded_at is not null),
    'can_apply', (select referred_by is null from mk.accounts where user_id = auth.uid())
                 and not exists (select 1 from mk.orders where client_id = auth.uid() and status = 'delivered'));
end $$;

create or replace function public.mk_referral_apply(p_code text) returns void language plpgsql security definer set search_path = mk, public as $$
declare who uuid;
begin
  if auth.uid() is null then raise exception 'Connectez-vous.'; end if;
  select user_id into who from mk.accounts where referral_code = upper(btrim(p_code));
  if who is null then raise exception 'Code ami introuvable.'; end if;
  if who = auth.uid() then raise exception 'Ce code est le vôtre.'; end if;
  if exists (select 1 from mk.orders where client_id = auth.uid() and status = 'delivered') then raise exception 'Le code ami est pour les nouveaux clients.'; end if;
  update mk.accounts set referred_by = who where user_id = auth.uid() and referred_by is null;
  if not found then raise exception 'Vous avez déjà un code ami.'; end if;
end $$;

-- Première commande livrée d'un filleul : un code personnel pour chacun
create or replace function mk.trg_referral_reward() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare a mk.accounts; v numeric := mk.setting_num('platform', 'referral_reward', 5); u uuid;
begin
  if new.status <> 'delivered' or old.status = 'delivered' then return new; end if;
  select * into a from mk.accounts where user_id = new.client_id;
  if a.referred_by is null or a.referral_rewarded_at is not null then return new; end if;
  update mk.accounts set referral_rewarded_at = now() where user_id = new.client_id;
  foreach u in array array[new.client_id, a.referred_by] loop
    insert into mk.promo_codes (merchant_id, code, kind, value, max_uses, owner_id, ends_at)
    values (null, 'AMI' || upper(substr(md5(random()::text || u::text), 1, 6)), 'amount', v, 1, u, now() + interval '60 days');
    perform mk.notify(u, 'referral_reward', jsonb_build_object('value', v));
  end loop;
  return new;
exception when others then return new;
end $$;
drop trigger if exists mk_orders_referral on mk.orders;
create trigger mk_orders_referral after update of status on mk.orders for each row execute function mk.trg_referral_reward();

-- ================================================================ Alerte baisse de prix (favoris)
create table if not exists mk.price_watch (
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id uuid not null references mk.products(id) on delete cascade,
  price numeric not null,
  created_at timestamptz not null default now(),
  primary key (user_id, product_id)
);
alter table mk.price_watch enable row level security;

create or replace function public.mk_price_watch(p_product uuid, p_on boolean) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if auth.uid() is null then return; end if;
  if p_on then
    insert into mk.price_watch (user_id, product_id, price) select auth.uid(), id, price from mk.products where id = p_product
    on conflict (user_id, product_id) do nothing;
  else
    delete from mk.price_watch where user_id = auth.uid() and product_id = p_product;
  end if;
end $$;

create or replace function mk.trg_price_drop() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare w record;
begin
  if new.price < old.price and new.active then
    for w in select * from mk.price_watch where product_id = new.id and price > new.price loop
      perform mk.notify(w.user_id, 'price_drop', jsonb_build_object('product_id', new.id, 'name', new.name, 'old', w.price, 'price', new.price));
      update mk.price_watch set price = new.price where user_id = w.user_id and product_id = new.id;
    end loop;
  end if;
  return new;
exception when others then return new;
end $$;
drop trigger if exists mk_products_price_drop on mk.products;
create trigger mk_products_price_drop after update of price on mk.products for each row execute function mk.trg_price_drop();

-- ================================================================ Photo du colis (commerçant) et signature (livreur)
alter table mk.orders add column if not exists pack_photo text;
alter table mk.orders add column if not exists signature_path text;

create or replace function public.mk_merchant_pack_photo(p_id uuid, p_path text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  update mk.orders set pack_photo = p_path, updated_at = now()
   where id = p_id and merchant_id = mk.my_merchant() and status in ('accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver');
  if not found then raise exception 'Commande introuvable ou déjà partie.'; end if;
  perform mk.event(p_id, 'pack_photo', 'merchant', 'Photo du colis');
end $$;

create or replace function public.mk_driver_signature(p_id uuid, p_path text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  update mk.orders set signature_path = p_path where id = p_id and driver_id = auth.uid() and status in ('out_for_delivery', 'in_transit', 'delivered');
  if not found then raise exception 'Commande introuvable.'; end if;
end $$;

-- ================================================================ Protection automatique : boutique avec trop de refus mise en pause
insert into mk.settings (key, value) values ('guard', '{"enabled": true, "merchant_refusal_pct": 40, "merchant_min_orders": 10, "days": 30}')
on conflict (key) do nothing;

create or replace function mk.auto_guard() returns int language plpgsql security definer set search_path = mk, public as $$
declare g jsonb := (select value from mk.settings where key = 'guard'); r record; n int := 0;
begin
  if coalesce((g->>'enabled')::boolean, false) is not true then return 0; end if;
  for r in
    select m.id, m.owner_id, m.name,
           count(*) filter (where o.status in ('refused', 'failed', 'returning', 'returned')) bad,
           count(*) filter (where o.status in ('delivered', 'refused', 'failed', 'returning', 'returned')) done
      from mk.merchants m join mk.orders o on o.merchant_id = m.id
     where m.status = 'approved' and o.created_at > now() - make_interval(days => coalesce((g->>'days')::int, 30))
     group by m.id
  loop
    if r.done >= coalesce((g->>'merchant_min_orders')::int, 10) and 100.0 * r.bad / r.done >= coalesce((g->>'merchant_refusal_pct')::numeric, 40) then
      update mk.merchants set status = 'suspended', review_note = format('Pause automatique : %s%% de colis refusés ou retournés sur %s jours. Contactez LENA.',
             round(100.0 * r.bad / r.done), coalesce((g->>'days')::int, 30)), updated_at = now() where id = r.id;
      perform mk.notify(r.owner_id, 'merchant_review', jsonb_build_object('status', 'suspended', 'auto', true));
      perform mk.notify_admins('auto_paused', jsonb_build_object('merchant_id', r.id, 'name', r.name, 'pct', round(100.0 * r.bad / r.done)));
      insert into mk.admin_log (admin_id, action, target, target_id, note) values (null, 'auto_pause', 'merchant', r.name, round(100.0 * r.bad / r.done) || '% refus');
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
do $$ begin
  perform cron.unschedule('lena-mk-guard') where exists (select 1 from cron.job where jobname = 'lena-mk-guard');
  perform cron.schedule('lena-mk-guard', '37 * * * *', 'select mk.auto_guard()');
end $$;

-- ================================================================ Commissions : paiements des boutiques
create table if not exists mk.commission_payments (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  amount numeric not null check (amount > 0),
  note text,
  by_admin uuid references auth.users(id),
  created_at timestamptz not null default now()
);
alter table mk.commission_payments enable row level security;

create or replace function public.mk_admin_commission_paid(p_merchant uuid, p_amount numeric, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if coalesce(p_amount, 0) <= 0 then raise exception 'Montant invalide.'; end if;
  select * into m from mk.merchants where id = p_merchant;
  if m.id is null then raise exception 'Boutique introuvable.'; end if;
  insert into mk.commission_payments (merchant_id, amount, note, by_admin) values (p_merchant, p_amount, left(p_note, 300), auth.uid());
  perform mk.notify(m.owner_id, 'commission_paid', jsonb_build_object('amount', p_amount));
  perform mk.alog('commission_paid', 'merchant', m.name, p_amount || ' DT ' || coalesce(p_note, ''));
end $$;

create or replace function public.mk_admin_billing() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'fees', (select value from mk.settings where key = 'fees'),
    'requests', (select coalesce(jsonb_agg(to_jsonb(s) || jsonb_build_object('merchant', m.name, 'subscribed_until', m.subscribed_until)
                   order by (s.status = 'pending') desc, s.created_at desc), '[]')
                 from mk.subscription_requests s join mk.merchants m on m.id = s.merchant_id),
    'commissions', (select coalesce(jsonb_agg(x order by (x->>'balance')::numeric desc), '[]') from (
                   select jsonb_build_object('merchant_id', m.id, 'merchant', m.name, 'subscribed_until', m.subscribed_until,
                     'due', coalesce((select sum(o.commission) from mk.orders o where o.merchant_id = m.id and o.status = 'delivered'), 0),
                     'paid', coalesce((select sum(p.amount) from mk.commission_payments p where p.merchant_id = m.id), 0),
                     'balance', coalesce((select sum(o.commission) from mk.orders o where o.merchant_id = m.id and o.status = 'delivered'), 0)
                                - coalesce((select sum(p.amount) from mk.commission_payments p where p.merchant_id = m.id), 0),
                     'orders', (select count(*) from mk.orders o where o.merchant_id = m.id and o.status = 'delivered'),
                     'history', (select coalesce(jsonb_agg(jsonb_build_object('amount', p.amount, 'note', p.note, 'at', p.created_at) order by p.created_at desc), '[]')
                                   from mk.commission_payments p where p.merchant_id = m.id)) x
                   from mk.merchants m) z),
    'total_due', (select coalesce(sum(commission), 0) from mk.orders where status = 'delivered')
                 - (select coalesce(sum(amount), 0) from mk.commission_payments));
end $$;

create or replace function public.mk_merchant_billing() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'fees', (select value from mk.settings where key = 'fees'),
    'subscribed_until', (select subscribed_until from mk.merchants where id = mk.my_merchant()),
    'commission_due', (select coalesce(sum(commission), 0) from mk.orders where merchant_id = mk.my_merchant() and status = 'delivered')
                      - (select coalesce(sum(amount), 0) from mk.commission_payments where merchant_id = mk.my_merchant()),
    'commission_paid', (select coalesce(sum(amount), 0) from mk.commission_payments where merchant_id = mk.my_merchant()),
    'commission_30d', (select coalesce(sum(commission), 0) from mk.orders where merchant_id = mk.my_merchant() and status = 'delivered' and created_at > now() - interval '30 days'),
    'payments', (select coalesce(jsonb_agg(jsonb_build_object('amount', amount, 'note', note, 'at', created_at) order by created_at desc), '[]')
                   from mk.commission_payments where merchant_id = mk.my_merchant()),
    'requests', (select coalesce(jsonb_agg(to_jsonb(s) order by s.created_at desc), '[]') from mk.subscription_requests s where s.merchant_id = mk.my_merchant()))
$$;

-- ================================================================ Droits
do $$ declare f text; begin
  foreach f in array array['public.mk_admin_promo_gov(uuid, text)', 'public.mk_my_codes()', 'public.mk_my_referral()', 'public.mk_referral_apply(text)',
    'public.mk_price_watch(uuid, boolean)', 'public.mk_merchant_pack_photo(uuid, text)', 'public.mk_driver_signature(uuid, text)',
    'public.mk_admin_commission_paid(uuid, numeric, text)', 'public.mk_admin_billing()', 'public.mk_merchant_billing()'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke all on function mk.auto_guard() from public, anon, authenticated;
