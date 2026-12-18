-- Nouvelle app LENA — vérification complète : durcissement et corrections de logique.

-- 1) Sécurité : les fonctions mk_ ne sont plus appelables par les visiteurs non connectés,
--    sauf celles faites pour être lues par tous (catalogue, boutiques, bannières, partage).
do $$
declare f record;
  public_read text[] := array['mk_home','mk_search','mk_stores','mk_store','mk_product','mk_settings','mk_flash_live','mk_store_reviews',
    'mk_store_social','mk_banners','mk_share_index','mk_delivery_fee','mk_cart_check','mk_fees'];
  server_only text[] := array['mk_phone_code_issue','mk_push_payload','mk_push_forget'];
begin
  for f in select p.oid::regprocedure as sig, p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname like 'mk\_%' loop
    execute format('revoke all on function %s from public, anon', f.sig);
    if f.proname = any(server_only) then
      execute format('revoke all on function %s from authenticated', f.sig);
      execute format('grant execute on function %s to service_role', f.sig);
    else
      execute format('grant execute on function %s to authenticated', f.sig);
      if f.proname = any(public_read) then execute format('grant execute on function %s to anon', f.sig); end if;
    end if;
  end loop;
end $$;

-- Chemin de recherche fixe pour les petites fonctions internes
alter function mk.phone8(text) set search_path = mk, public;
alter function mk.merchant_public(mk.merchants) set search_path = mk, public;
alter function mk.product_card(mk.products, mk.merchants) set search_path = mk, public;

-- 2) Commission calculée sur le montant réellement vendu (après code promo)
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
  new.commission := round(greatest(new.subtotal - coalesce(new.discount, 0), 0) * rate / 100, 3);
  return new;
end $$;

-- 3) Commande refusée / annulée avant l'envoi : pièces flash ET code promo rendus
create or replace function mk.orders_release_flash() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare it jsonb; f uuid; pu record;
begin
  if new.status in ('rejected', 'cancelled') and old.status in ('pending_merchant', 'accepted', 'awaiting_assignment') then
    for it in select * from jsonb_array_elements(new.items) loop
      f := null;
      select fo.id into f from mk.flash_offers fo
       where fo.product_id = (it->>'product_id')::uuid and fo.flash_price = (it->>'unit_price')::numeric and fo.created_at <= new.created_at
       order by fo.created_at desc limit 1;
      if f is not null then update mk.flash_offers set sold = greatest(0, sold - (it->>'qty')::int) where id = f; end if;
    end loop;
    for pu in delete from mk.promo_uses where order_id = new.id returning promo_id loop
      update mk.promo_codes set used = greatest(0, used - 1) where id = pu.promo_id;
    end loop;
  end if;
  return new;
end $$;

-- 4) La société choisie doit desservir le gouvernorat du client
create or replace function public.mk_assign_company(p_id uuid, p_company uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; c mk.companies;
begin
  select * into o from mk.orders where id = p_id and merchant_id = mk.my_merchant() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status not in ('accepted', 'awaiting_assignment') then raise exception 'Acceptez d''abord la commande (ou elle est déjà confiée).'; end if;
  select * into c from mk.companies where id = p_company and status = 'approved';
  if c.id is null then raise exception 'Société de livraison indisponible.'; end if;
  if cardinality(c.governorates) > 0 and not (o.governorate = any(c.governorates)) then
    raise exception 'Cette société ne livre pas à % .', o.governorate;
  end if;
  update mk.orders set company_id = c.id, driver_id = null, status = 'assigned_company', updated_at = now() where id = p_id;
  perform mk.event(p_id, 'assigned_company', 'merchant', c.name);
  perform mk.notify(c.owner_id, 'parcel_new', jsonb_build_object('order_id', p_id, 'number', o.number, 'governorate', o.governorate));
  perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', p_id, 'number', o.number, 'status', 'assigned_company'));
end $$;
grant execute on function public.mk_assign_company(uuid, uuid) to authenticated;

-- 5) Colis revenu chez le commerçant : remettre les articles en stock (une seule fois)
alter table mk.orders add column if not exists restocked_at timestamptz;
create or replace function public.mk_merchant_restock(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; it jsonb;
begin
  select * into o from mk.orders where id = p_id and merchant_id = mk.my_merchant() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status <> 'returned' then raise exception 'Le colis n''est pas encore revenu.'; end if;
  if o.restocked_at is not null or exists (select 1 from mk.flash_offers where source_order = p_id) then raise exception 'Déjà remis en stock.'; end if;
  for it in select * from jsonb_array_elements(o.items) loop
    update mk.products set stock = stock + (it->>'qty')::int, sold = greatest(0, sold - (it->>'qty')::int), updated_at = now()
     where id = (it->>'product_id')::uuid and merchant_id = o.merchant_id;
  end loop;
  update mk.orders set restocked_at = now() where id = p_id;
  perform mk.event(p_id, 'restocked', 'merchant');
end $$;
grant execute on function public.mk_merchant_restock(uuid) to authenticated;

-- La vente flash d'un colis retourné compte comme remise en stock
create or replace function mk.flash_mark_restocked() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if new.source_order is not null then
    if (select restocked_at from mk.orders where id = new.source_order) is not null then
      raise exception 'Ce colis a déjà été remis en stock : créez la vente flash depuis le produit.';
    end if;
    update mk.orders set restocked_at = now() where id = new.source_order;
  end if;
  return new;
end $$;
drop trigger if exists mk_flash_mark_restocked on mk.flash_offers;
create trigger mk_flash_mark_restocked before insert on mk.flash_offers for each row execute function mk.flash_mark_restocked();

-- 6) Rappel au commerçant : commande acceptée mais pas confiée à une livraison depuis 24 h
alter table mk.orders add column if not exists reminded_at timestamptz;
create or replace function mk.expire_orders() returns int language plpgsql security definer set search_path = mk, public as $$
declare o record; n int := 0;
begin
  for o in select * from mk.orders where status = 'pending_merchant' and created_at < now() - interval '48 hours' for update skip locked loop
    update mk.orders set status = 'cancelled', reason = 'expired', updated_at = now() where id = o.id;
    perform mk.event(o.id, 'cancelled', 'system', 'expired');
    perform mk.notify(o.client_id, 'order_status', jsonb_build_object('order_id', o.id, 'number', o.number, 'status', 'cancelled', 'reason', 'expired'));
    perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'order_status',
      jsonb_build_object('order_id', o.id, 'number', o.number, 'status', 'cancelled', 'reason', 'expired'));
    n := n + 1;
  end loop;
  for o in select * from mk.orders where status in ('accepted', 'awaiting_assignment') and reminded_at is null and updated_at < now() - interval '24 hours'
           for update skip locked loop
    update mk.orders set reminded_at = now() where id = o.id;
    perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'order_status',
      jsonb_build_object('order_id', o.id, 'number', o.number, 'status', 'awaiting_assignment', 'reason', 'reminder'));
  end loop;
  return n;
end $$;
