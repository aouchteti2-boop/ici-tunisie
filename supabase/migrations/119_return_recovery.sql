-- 119 : Phase 2 — colis retournés et offres flash.
--   * un colis refusé devient automatiquement un colis retourné (ou le commerçant l'ajoute à la main) ;
--   * le commerçant crée une offre flash (brouillon), puis la publie lui-même (approbation obligatoire) ;
--   * à la publication, TOUS les utilisateurs Lena sont prévenus (en mode test : seulement l'équipe et le commerçant) ;
--   * une commande sur une offre n'est confirmée qu'après l'accord du commerçant ET, si le colis est encore
--     chez le transporteur, la confirmation que le transporteur peut le rediriger.
-- Rien n'est supprimé ; les offres flash et commandes existantes ne changent pas.

insert into public.app_settings (key, value)
values ('return_offers', '{"enabled": false, "test": true}'::jsonb)
on conflict (key) do nothing;

create or replace function public.return_offers_settings() returns jsonb
language sql stable security definer set search_path = public as $$
  select s || jsonb_build_object('visible',
           coalesce((s->>'enabled')::boolean, false) or coalesce((s->>'test')::boolean, false)
           or public.admin_role_any() is not null)
    from (select coalesce((select value from app_settings where key = 'return_offers'),
                          '{"enabled": false, "test": false}'::jsonb) s) x
$$;
grant execute on function public.return_offers_settings() to anon, authenticated;

create table if not exists public.returned_parcels (
  id uuid primary key default gen_random_uuid(),
  order_id uuid unique,
  commerce_id uuid not null,
  client_phone8 text,
  items jsonb,
  title text not null,
  order_number text,
  delivery_area text,
  status text not null default 'returning'
    check (status in ('returning', 'at_courier', 'back_at_merchant', 'reserved', 'resold', 'closed')),
  courier_name text,
  parcel_location text,
  return_fee numeric check (return_fee is null or return_fee >= 0),
  condition_ok boolean,
  condition_note text,
  location_confirmed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists returned_parcels_commerce on public.returned_parcels (commerce_id, created_at desc);
alter table public.returned_parcels enable row level security;

create table if not exists public.return_offers (
  id uuid primary key default gen_random_uuid(),
  parcel_id uuid not null references public.returned_parcels(id),
  commerce_id uuid not null,
  title text not null check (char_length(btrim(title)) between 3 and 80),
  details text check (details is null or char_length(details) <= 500),
  price numeric not null check (price > 0 and price < 100000),
  old_price numeric check (old_price is null or old_price > 0),
  images text[] not null default '{}',
  condition_note text check (condition_note is null or char_length(condition_note) <= 300),
  available_confirmed boolean not null default false,
  hours integer not null default 24 check (hours between 1 and 168),
  status text not null default 'draft' check (status in ('draft', 'published', 'cancelled', 'sold')),
  published_at timestamptz,
  ends_at timestamptz,
  notified integer not null default 0,
  views integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists return_offers_live on public.return_offers (status, ends_at);
alter table public.return_offers enable row level security;

create table if not exists public.return_offer_orders (
  id uuid primary key default gen_random_uuid(),
  number text unique,
  offer_id uuid not null references public.return_offers(id),
  commerce_id uuid not null,
  client_id uuid,
  customer_name text not null,
  customer_phone text not null,
  address text not null,
  lat double precision,
  lng double precision,
  price numeric not null,
  status text not null default 'requested'
    check (status in ('requested', 'waiting_courier', 'confirmed', 'shipped', 'delivered', 'refused', 'unavailable', 'cancelled')),
  note text,
  merchant_confirmed_at timestamptz,
  courier_confirmed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists return_offer_orders_offer on public.return_offer_orders (offer_id);
create index if not exists return_offer_orders_client on public.return_offer_orders (client_id, created_at desc);
alter table public.return_offer_orders enable row level security;

-- ---------- Commerçant : colis retournés ----------
create or replace function public.my_returned_parcels() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(p) - 'client_phone8' || jsonb_build_object(
      'offer', (select jsonb_build_object('id', o.id, 'status', o.status, 'price', o.price, 'ends_at', o.ends_at, 'views', o.views,
                  'orders', (select count(*) from return_offer_orders x where x.offer_id = o.id))
                  from return_offers o where o.parcel_id = p.id and o.status <> 'cancelled' order by o.created_at desc limit 1))
    order by p.created_at desc), '[]'::jsonb)
    from returned_parcels p where p.commerce_id = auth.uid()
$$;
grant execute on function public.my_returned_parcels() to authenticated;

-- Ajouter à la main un colis retourné (ex. vendu hors Lena, revenu par un transporteur)
create or replace function public.returned_parcel_add(p_title text, p_order_number text, p_courier text, p_location text,
  p_fee numeric, p_area text, p_status text) returns uuid
language plpgsql security definer set search_path = public as $$
declare new_id uuid;
begin
  if auth.uid() is null or not exists (select 1 from professional_profiles where user_id = auth.uid()) then raise exception 'Réservé aux commerces.'; end if;
  if char_length(btrim(coalesce(p_title, ''))) < 3 then raise exception 'Écrivez le produit.'; end if;
  if coalesce(p_status, 'returning') not in ('returning', 'at_courier', 'back_at_merchant') then raise exception 'Statut invalide.'; end if;
  if (select count(*) from returned_parcels where commerce_id = auth.uid() and created_at > now() - interval '1 day') >= 30 then
    raise exception 'Trop de colis ajoutés aujourd''hui.';
  end if;
  insert into returned_parcels (commerce_id, title, order_number, courier_name, parcel_location, return_fee, delivery_area, status)
  values (auth.uid(), left(btrim(p_title), 160), left(btrim(coalesce(p_order_number, '')), 40), left(btrim(coalesce(p_courier, '')), 80),
          left(btrim(coalesce(p_location, '')), 160), p_fee, left(btrim(coalesce(p_area, '')), 80), coalesce(p_status, 'returning'))
  returning returned_parcels.id into new_id;
  return new_id;
end $$;
revoke all on function public.returned_parcel_add(text, text, text, text, numeric, text, text) from public, anon;
grant execute on function public.returned_parcel_add(text, text, text, text, numeric, text, text) to authenticated;

-- Mettre à jour : où est le colis, transporteur, frais de retour, état
create or replace function public.returned_parcel_update(p_id uuid, p_status text, p_courier text, p_location text,
  p_fee numeric, p_condition_ok boolean, p_condition_note text) returns void
language plpgsql security definer set search_path = public as $$
declare p returned_parcels;
begin
  select * into p from returned_parcels where id = p_id and commerce_id = auth.uid() for update;
  if p.id is null then raise exception 'Colis introuvable.'; end if;
  if p_status is not null and p_status not in ('returning', 'at_courier', 'back_at_merchant', 'closed') then raise exception 'Statut invalide.'; end if;
  if p.status in ('reserved', 'resold') and p_status is not null and p_status <> p.status then
    raise exception 'Ce colis est déjà revendu ou réservé.';
  end if;
  update returned_parcels set
    status = coalesce(p_status, status),
    courier_name = coalesce(left(btrim(p_courier), 80), courier_name),
    parcel_location = coalesce(left(btrim(p_location), 160), parcel_location),
    return_fee = coalesce(p_fee, return_fee),
    condition_ok = coalesce(p_condition_ok, condition_ok),
    condition_note = coalesce(left(btrim(p_condition_note), 300), condition_note),
    location_confirmed_at = case when coalesce(p_status, status) = 'back_at_merchant' then coalesce(location_confirmed_at, now()) else location_confirmed_at end,
    updated_at = now()
  where id = p_id;
end $$;
revoke all on function public.returned_parcel_update(uuid, text, text, text, numeric, boolean, text) from public, anon;
grant execute on function public.returned_parcel_update(uuid, text, text, text, numeric, boolean, text) to authenticated;

-- ---------- Commerçant : offre flash (brouillon → publication) ----------
create or replace function public.return_offer_save(p_id uuid, p_parcel uuid, p_title text, p_details text, p_price numeric,
  p_old_price numeric, p_images text[], p_condition_note text, p_available boolean, p_hours integer) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); p returned_parcels; o return_offers; new_id uuid; img text;
begin
  select * into p from returned_parcels where id = p_parcel and commerce_id = uid;
  if p.id is null then raise exception 'Colis introuvable.'; end if;
  if p.status in ('reserved', 'resold', 'closed') then raise exception 'Ce colis n''est plus disponible.'; end if;
  foreach img in array coalesce(p_images, '{}') loop
    if img not like uid::text || '/%' then raise exception 'Photo invalide.'; end if;
  end loop;
  if coalesce(array_length(p_images, 1), 0) > 6 then raise exception '6 photos maximum.'; end if;
  if p_id is null then
    if exists (select 1 from return_offers where parcel_id = p_parcel and status in ('draft', 'published')) then
      raise exception 'Une offre existe déjà pour ce colis.';
    end if;
    insert into return_offers (parcel_id, commerce_id, title, details, price, old_price, images, condition_note, available_confirmed, hours)
    values (p_parcel, uid, btrim(p_title), nullif(btrim(coalesce(p_details, '')), ''), p_price, p_old_price, coalesce(p_images, '{}'),
            nullif(btrim(coalesce(p_condition_note, '')), ''), coalesce(p_available, false), coalesce(p_hours, 24))
    returning return_offers.id into new_id;
  else
    select * into o from return_offers where id = p_id and commerce_id = uid for update;
    if o.id is null then raise exception 'Offre introuvable.'; end if;
    if o.status <> 'draft' then raise exception 'Une offre publiée ne se modifie plus : annulez-la et créez-en une autre.'; end if;
    update return_offers set title = btrim(p_title), details = nullif(btrim(coalesce(p_details, '')), ''), price = p_price, old_price = p_old_price,
      images = coalesce(p_images, '{}'), condition_note = nullif(btrim(coalesce(p_condition_note, '')), ''),
      available_confirmed = coalesce(p_available, false), hours = coalesce(p_hours, 24), updated_at = now()
     where id = p_id;
    new_id := p_id;
  end if;
  return new_id;
end $$;
revoke all on function public.return_offer_save(uuid, uuid, text, text, numeric, numeric, text[], text, boolean, integer) from public, anon;
grant execute on function public.return_offer_save(uuid, uuid, text, text, numeric, numeric, text[], text, boolean, integer) to authenticated;

-- Publier (approbation du commerçant) et prévenir tout le monde
create or replace function public.return_offer_publish(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); o return_offers; p returned_parcels; s jsonb := public.return_offers_settings();
        n int := 0; u record; live boolean := coalesce((s->>'enabled')::boolean, false); biz text;
begin
  select * into o from return_offers where id = p_id and commerce_id = uid for update;
  if o.id is null then raise exception 'Offre introuvable.'; end if;
  if o.status <> 'draft' then raise exception 'Offre déjà publiée ou annulée.'; end if;
  if not coalesce((s->>'visible')::boolean, false) then raise exception 'Les offres flash de retours ne sont pas encore ouvertes.'; end if;
  if not o.available_confirmed then raise exception 'Confirmez que le produit est disponible et en bon état.'; end if;
  if coalesce(array_length(o.images, 1), 0) = 0 then raise exception 'Ajoutez au moins une photo.'; end if;
  select * into p from returned_parcels where id = o.parcel_id;
  if p.status in ('reserved', 'resold', 'closed') then raise exception 'Ce colis n''est plus disponible.'; end if;
  if (select count(*) from return_offers where commerce_id = uid and published_at > now() - interval '1 day') >= 5 then
    raise exception 'Maximum 5 offres flash publiées par jour.';
  end if;
  update return_offers set status = 'published', published_at = now(), ends_at = now() + make_interval(hours => o.hours), updated_at = now()
   where id = p_id;
  select business_name into biz from professional_profiles where user_id = uid;
  -- Tous les utilisateurs Lena (ceux qui ont refusé les campagnes exceptés). En mode test : l'équipe et le commerçant seulement.
  for u in
    select pr.id from profiles pr
     where pr.is_active and pr.deleted_at is null
       and (case when live then not coalesce(pr.privacy_no_campaigns, false)
                 else (pr.role::text in ('admin_main', 'admin_ops') or pr.id = uid) end)
     limit 50000
  loop
    perform public.notify(u.id, 'flash_return', jsonb_build_object('offer_id', p_id, 'title', o.title, 'price', o.price,
      'old_price', o.old_price, 'shop', biz));
    n := n + 1;
  end loop;
  update return_offers set notified = n where id = p_id;
  return jsonb_build_object('ok', true, 'notified', n, 'test', not live);
end $$;
revoke all on function public.return_offer_publish(uuid) from public, anon;
grant execute on function public.return_offer_publish(uuid) to authenticated;

create or replace function public.return_offer_cancel(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare o return_offers; r record;
begin
  select * into o from return_offers where id = p_id and commerce_id = auth.uid() for update;
  if o.id is null then raise exception 'Offre introuvable.'; end if;
  if o.status not in ('draft', 'published') then raise exception 'Offre déjà terminée.'; end if;
  update return_offers set status = 'cancelled', updated_at = now() where id = p_id;
  for r in select * from return_offer_orders where offer_id = p_id and status in ('requested', 'waiting_courier') loop
    update return_offer_orders set status = 'unavailable', note = 'Offre annulée par le vendeur', updated_at = now() where id = r.id;
    if r.client_id is not null then
      perform public.notify(r.client_id, 'return_order_status', jsonb_build_object('order_id', r.id, 'status', 'unavailable'));
    end if;
  end loop;
end $$;
revoke all on function public.return_offer_cancel(uuid) from public, anon;
grant execute on function public.return_offer_cancel(uuid) to authenticated;

-- ---------- Clients : offres en cours ----------
create or replace function public.return_offers_live(p_limit integer default 20) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x->>'published_at' desc), '[]'::jsonb) from (
    select jsonb_build_object('id', o.id, 'title', o.title, 'details', o.details, 'price', o.price, 'old_price', o.old_price,
             'images', o.images, 'condition_note', o.condition_note, 'ends_at', o.ends_at, 'published_at', o.published_at,
             'shop', pp.business_name, 'shop_id', o.commerce_id, 'shop_photo', pp.photo_path) x
      from return_offers o join professional_profiles pp on pp.user_id = o.commerce_id
     where o.status = 'published' and o.ends_at > now()
       and coalesce((public.return_offers_settings()->>'visible')::boolean, false)
     order by o.published_at desc limit least(coalesce(p_limit, 20), 50)) z
$$;
grant execute on function public.return_offers_live(integer) to anon, authenticated;

create or replace function public.return_offer_get(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r jsonb;
begin
  select jsonb_build_object('id', o.id, 'title', o.title, 'details', o.details, 'price', o.price, 'old_price', o.old_price,
           'images', o.images, 'condition_note', o.condition_note, 'ends_at', o.ends_at, 'status', o.status,
           'live', o.status = 'published' and o.ends_at > now(),
           'shop', pp.business_name, 'shop_id', o.commerce_id, 'shop_photo', pp.photo_path,
           'terms', public.merchant_terms(o.commerce_id))
    into r
    from return_offers o join professional_profiles pp on pp.user_id = o.commerce_id
   where o.id = p_id and (o.status in ('published', 'sold') or o.commerce_id = auth.uid());
  if r is not null and auth.uid() is distinct from (r->>'shop_id')::uuid then
    update return_offers set views = views + 1 where id = p_id;
  end if;
  return r;
end $$;
grant execute on function public.return_offer_get(uuid) to anon, authenticated;

-- Commander une offre (le client ou un invité) : en attente de l'accord du vendeur
create or replace function public.return_offer_order_create(p_offer uuid, p_name text, p_phone text, p_address text,
  p_lat double precision default null, p_lng double precision default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); o return_offers; rid uuid; num text; ph text := public.phone8(p_phone);
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  perform public.protection_guard(p_phone);
  select * into o from return_offers where id = p_offer for update;
  if o.id is null or o.status <> 'published' or o.ends_at <= now() then raise exception 'Cette offre n''est plus disponible.'; end if;
  if o.commerce_id = uid then raise exception 'C''est votre propre offre.'; end if;
  if ph is null then raise exception 'Numéro de téléphone invalide.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 or char_length(btrim(coalesce(p_address, ''))) < 3 then raise exception 'Nom et adresse obligatoires.'; end if;
  if exists (select 1 from return_offer_orders where offer_id = p_offer and client_id = uid and status in ('requested', 'waiting_courier', 'confirmed')) then
    raise exception 'Vous avez déjà commandé cette offre.';
  end if;
  if (select count(*) from return_offer_orders where client_id = uid and created_at > now() - interval '1 day') >= 5 then
    raise exception 'Trop de commandes aujourd''hui.';
  end if;
  num := 'FO-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 6));
  insert into return_offer_orders (number, offer_id, commerce_id, client_id, customer_name, customer_phone, address, lat, lng, price)
  values (num, p_offer, o.commerce_id, uid, left(btrim(p_name), 120), left(btrim(p_phone), 30), left(btrim(p_address), 300), p_lat, p_lng, o.price)
  returning return_offer_orders.id into rid;
  insert into order_agreements (number, order_kind, order_id, client_id, commerce_id, client_phone8, snapshot, client_confirmed_at, history)
  values ('AC-' || upper(substr(replace(rid::text, '-', ''), 1, 8)), 'return_offer', rid, uid, o.commerce_id, ph,
    jsonb_build_object('order_number', num, 'flash', true,
      'customer', jsonb_build_object('name', btrim(p_name), 'phone', btrim(p_phone), 'address', btrim(p_address)),
      'merchant', public.merchant_info(o.commerce_id),
      'items', jsonb_build_array(jsonb_build_object('name', o.title, 'options', o.condition_note, 'quantity', 1, 'unit_price', o.price, 'total', o.price)),
      'subtotal', o.price, 'discount', 0, 'delivery_fee', null, 'total', o.price, 'fulfillment', 'delivery', 'payment', 'cash_on_delivery',
      'terms', public.merchant_terms(o.commerce_id)),
    now(), jsonb_build_array(jsonb_build_object('event', 'client_confirmed', 'at', now())));
  perform public.notify(o.commerce_id, 'return_order_new', jsonb_build_object('order_id', rid, 'number', num, 'title', o.title));
  return jsonb_build_object('id', rid, 'number', num);
end $$;
revoke all on function public.return_offer_order_create(uuid, text, text, text, double precision, double precision) from public, anon;
grant execute on function public.return_offer_order_create(uuid, text, text, text, double precision, double precision) to authenticated;

-- Commerçant : disponible → (transporteur OK si le colis est encore chez lui) → expédiée → livrée ; ou indisponible / refusée
create or replace function public.return_offer_order_action(p_id uuid, p_action text, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); r return_offer_orders; p returned_parcels; o return_offers; nxt text; x record;
begin
  select * into r from return_offer_orders where id = p_id for update;
  if r.id is null then raise exception 'Commande introuvable.'; end if;
  if uid = r.client_id and p_action = 'cancel' then
    if r.status not in ('requested', 'waiting_courier') then raise exception 'Trop tard pour annuler.'; end if;
    update return_offer_orders set status = 'cancelled', updated_at = now() where id = p_id;
    perform public.notify(r.commerce_id, 'return_order_status', jsonb_build_object('order_id', p_id, 'status', 'cancelled', 'role', 'merchant'));
    return;
  end if;
  if uid is distinct from r.commerce_id then raise exception 'Commande introuvable.'; end if;
  select * into o from return_offers where id = r.offer_id;
  select * into p from returned_parcels where id = o.parcel_id for update;
  if p_action = 'available' and r.status = 'requested' then
    if exists (select 1 from return_offer_orders where offer_id = r.offer_id and id <> r.id and status in ('waiting_courier', 'confirmed', 'shipped', 'delivered')) then
      raise exception 'Une autre commande est déjà acceptée pour ce colis.';
    end if;
    -- Colis encore en route ou chez le transporteur : il faut d'abord sa confirmation
    nxt := case when p.status = 'back_at_merchant' then 'confirmed' else 'waiting_courier' end;
    update return_offer_orders set status = nxt, merchant_confirmed_at = now(), updated_at = now() where id = p_id;
  elsif p_action = 'courier_ok' and r.status = 'waiting_courier' then
    nxt := 'confirmed';
    update return_offer_orders set status = 'confirmed', courier_confirmed_at = now(), note = coalesce(nullif(btrim(p_note), ''), note), updated_at = now() where id = p_id;
    update returned_parcels set location_confirmed_at = now(), updated_at = now() where id = p.id;
  elsif p_action = 'shipped' and r.status = 'confirmed' then
    nxt := 'shipped';
    update return_offer_orders set status = 'shipped', updated_at = now() where id = p_id;
  elsif p_action = 'delivered' and r.status = 'shipped' then
    nxt := 'delivered';
    update return_offer_orders set status = 'delivered', updated_at = now() where id = p_id;
    update returned_parcels set status = 'resold', updated_at = now() where id = p.id;
  elsif p_action = 'refused' and r.status = 'shipped' then
    nxt := 'refused';
    update return_offer_orders set status = 'refused', note = left(btrim(coalesce(p_note, '')), 300), updated_at = now() where id = p_id;
    insert into client_refusals (phone8, client_id, commerce_id, order_kind, order_id, kind, reason, created_by)
    values (coalesce(public.phone8(r.customer_phone), '00000000'), r.client_id, r.commerce_id, 'return_offer', r.id, 'refused', left(btrim(coalesce(p_note, '')), 300), uid)
    on conflict do nothing;
    perform public.protection_check(public.phone8(r.customer_phone));
    update returned_parcels set status = 'returning', location_confirmed_at = null, updated_at = now() where id = p.id;
    update return_offers set status = 'cancelled', updated_at = now() where id = o.id and status = 'sold';
  elsif p_action = 'unavailable' and r.status in ('requested', 'waiting_courier') then
    nxt := 'unavailable';
    update return_offer_orders set status = 'unavailable', note = left(btrim(coalesce(p_note, '')), 300), updated_at = now() where id = p_id;
  else
    raise exception 'Action impossible pour cette commande.';
  end if;
  -- Confirmée : le colis est réservé, l'offre est vendue, les autres demandes sont prévenues
  if nxt = 'confirmed' then
    update returned_parcels set status = 'reserved', updated_at = now() where id = p.id;
    update return_offers set status = 'sold', updated_at = now() where id = o.id;
    for x in select * from return_offer_orders where offer_id = r.offer_id and id <> r.id and status in ('requested', 'waiting_courier') loop
      update return_offer_orders set status = 'unavailable', note = 'Déjà vendu', updated_at = now() where id = x.id;
      if x.client_id is not null then
        perform public.notify(x.client_id, 'return_order_status', jsonb_build_object('order_id', x.id, 'status', 'unavailable'));
      end if;
    end loop;
    update order_agreements set merchant_confirmed_at = now(), history = history || jsonb_build_array(jsonb_build_object('event', 'merchant_confirmed', 'at', now()))
     where order_kind = 'return_offer' and order_id = p_id;
  else
    update order_agreements set history = history || jsonb_build_array(jsonb_build_object('event', nxt, 'at', now()))
     where order_kind = 'return_offer' and order_id = p_id;
  end if;
  if r.client_id is not null then
    perform public.notify(r.client_id, 'return_order_status', jsonb_build_object('order_id', p_id, 'status', nxt));
  end if;
end $$;
revoke all on function public.return_offer_order_action(uuid, text, text) from public, anon;
grant execute on function public.return_offer_order_action(uuid, text, text) to authenticated;

create or replace function public.my_return_offer_orders(p_as text) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(r) || jsonb_build_object('title', o.title, 'image', o.images[1], 'shop', pp.business_name,
      'parcel_status', p.status, 'courier', p.courier_name, 'location', p.parcel_location) order by r.created_at desc), '[]'::jsonb)
    from return_offer_orders r
    join return_offers o on o.id = r.offer_id
    join returned_parcels p on p.id = o.parcel_id
    left join professional_profiles pp on pp.user_id = r.commerce_id
   where (p_as = 'merchant' and r.commerce_id = auth.uid()) or (p_as = 'client' and r.client_id = auth.uid())
$$;
grant execute on function public.my_return_offer_orders(text) to authenticated;

-- Résultats des offres (commerçant)
create or replace function public.my_return_offers() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(o) || jsonb_build_object(
      'parcel_title', p.title, 'parcel_status', p.status,
      'orders', (select count(*) from return_offer_orders r where r.offer_id = o.id),
      'sold', exists (select 1 from return_offer_orders r where r.offer_id = o.id and r.status = 'delivered'),
      'live', o.status = 'published' and o.ends_at > now()) order by o.created_at desc), '[]'::jsonb)
    from return_offers o join returned_parcels p on p.id = o.parcel_id where o.commerce_id = auth.uid()
$$;
grant execute on function public.my_return_offers() to authenticated;

-- ---------- Admin : suivi ----------
create or replace function public.admin_returns() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('commerce', false);
  return jsonb_build_object(
    'counts', jsonb_build_object(
      'parcels', (select count(*) from returned_parcels where status not in ('resold', 'closed')),
      'at_courier', (select count(*) from returned_parcels where status in ('returning', 'at_courier')),
      'live_offers', (select count(*) from return_offers where status = 'published' and ends_at > now()),
      'orders_open', (select count(*) from return_offer_orders where status in ('requested', 'waiting_courier', 'confirmed', 'shipped')),
      'resold', (select count(*) from returned_parcels where status = 'resold')),
    'parcels', (select coalesce(jsonb_agg(to_jsonb(p) || jsonb_build_object('shop', pp.business_name) order by p.created_at desc), '[]'::jsonb)
                  from (select * from returned_parcels order by created_at desc limit 200) p
                  left join professional_profiles pp on pp.user_id = p.commerce_id),
    'offers', (select coalesce(jsonb_agg(to_jsonb(o) || jsonb_build_object('shop', pp.business_name,
                  'orders', (select count(*) from return_offer_orders r where r.offer_id = o.id)) order by o.created_at desc), '[]'::jsonb)
                  from (select * from return_offers order by created_at desc limit 200) o
                  left join professional_profiles pp on pp.user_id = o.commerce_id),
    'orders', (select coalesce(jsonb_agg(to_jsonb(r) || jsonb_build_object('title', o.title, 'shop', pp.business_name) order by r.created_at desc), '[]'::jsonb)
                  from (select * from return_offer_orders order by created_at desc limit 200) r
                  join return_offers o on o.id = r.offer_id
                  left join professional_profiles pp on pp.user_id = r.commerce_id));
end $$;
revoke all on function public.admin_returns() from public, anon;
grant execute on function public.admin_returns() to authenticated;

-- Offres terminées sans acheteur : passent « expirées » d'elles-mêmes (affichage), rien à faire ici.
