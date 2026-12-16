-- 113 : « Acheter depuis un post » (social_orders). Le client partage un post Instagram / Facebook / TikTok,
-- l'équipe Lena contacte le vendeur et donne le prix final, le client accepte, un livreur Lena achète et livre
-- (course « achats ») ou la boutique envoie. Paiement à la livraison. Pas de frais en plus (commission normale).

insert into public.app_settings (key, value)
values ('social_orders', '{"enabled": false, "test": true, "max_total": 100, "governorates": [], "quote_hours": 24}'::jsonb)
on conflict (key) do nothing;

create table if not exists public.social_orders (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default ('PS-' || upper(substr(md5(random()::text || clock_timestamp()::text), 1, 6))),
  client_id uuid not null references public.profiles(id),
  client_is_guest boolean not null default false,
  post_url text not null check (char_length(post_url) between 12 and 500),
  network text not null check (network in ('instagram', 'facebook', 'tiktok')),
  shop_name text check (char_length(shop_name) <= 80),
  shop_handle text check (char_length(shop_handle) <= 60),
  shop_phone text check (char_length(shop_phone) <= 20),
  item text not null check (char_length(item) between 2 and 120),
  options text check (char_length(options) <= 200),
  quantity integer not null default 1 check (quantity between 1 and 20),
  price_seen numeric(10,3) check (price_seen is null or price_seen between 0 and 100000),
  customer_name text not null check (char_length(customer_name) between 2 and 80),
  customer_phone text not null check (char_length(customer_phone) between 8 and 20),
  dropoff_address text not null check (char_length(dropoff_address) between 3 and 300),
  dropoff_lat double precision, dropoff_lng double precision,
  governorate_id smallint references public.governorates(id),
  delegation_id integer references public.delegations(id),
  method text check (method in ('lena_courier', 'seller_ships')),
  pickup_address text check (char_length(pickup_address) <= 300),
  pickup_lat double precision, pickup_lng double precision,
  unit_price numeric(10,3), delivery_fee numeric(10,3),
  quote_note text check (char_length(quote_note) <= 500),
  quoted_at timestamptz, quote_expires_at timestamptz, expiring_notified boolean not null default false,
  phone_confirmed boolean not null default false,
  delivery_job_id uuid references public.delivery_jobs(id),
  status text not null default 'requested'
    check (status in ('requested', 'quoted', 'confirmed', 'shipping', 'delivered', 'cancelled', 'unavailable', 'expired')),
  cancel_reason text check (char_length(cancel_reason) <= 300),
  handled_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  confirmed_at timestamptz, delivered_at timestamptz
);
create index if not exists social_orders_client on public.social_orders (client_id, created_at desc);
create index if not exists social_orders_status on public.social_orders (status, created_at desc);
create unique index if not exists social_orders_job on public.social_orders (delivery_job_id) where delivery_job_id is not null;
-- Aucune règle : personne n'écrit ni ne lit directement, tout passe par les fonctions ci-dessous
alter table public.social_orders enable row level security;

create table if not exists public.post_reads (
  user_id uuid not null,
  at timestamptz not null default now()
);
create index if not exists post_reads_user on public.post_reads (user_id, at desc);
alter table public.post_reads enable row level security;

-- Réglages + « est-ce que je vois la fonction ? » (éteinte : seulement les admins, ou le mode test)
create or replace function public.social_orders_settings() returns jsonb
language sql stable security definer set search_path = public as $$
  select s || jsonb_build_object('visible',
           coalesce((s->>'enabled')::boolean, false) or coalesce((s->>'test')::boolean, false)
           or public.admin_role_any() is not null)
    from (select coalesce((select value from app_settings where key = 'social_orders'),
                          '{"enabled": false, "max_total": 100, "governorates": [], "quote_hours": 24}'::jsonb) s) x
$$;

-- Lecture d'un post : 30 par heure et par personne (membre ou invité)
create or replace function public.post_read_allow() returns boolean
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  delete from post_reads where user_id = me and at < now() - interval '1 day';
  if (select count(*) from post_reads where user_id = me and at > now() - interval '1 hour') >= 30 then
    return false;
  end if;
  insert into post_reads (user_id) values (me);
  return true;
end $$;

-- Équipe Lena (admin principal et opérations) : reçoit les alertes
create or replace function public.social_notify_team(p_kind text, p_data jsonb) returns void
language sql security definer set search_path = public as $$
  select public.notify(p.id, p_kind, p_data) from profiles p
   where p.is_active and p.deleted_at is null and p.role in ('admin_main', 'admin_ops')
$$;

create or replace function public.social_order_json(o social_orders) returns jsonb
language sql stable security definer set search_path = public as $$
  select to_jsonb(o) - 'handled_by' - 'phone_confirmed' - 'expiring_notified'
    || jsonb_build_object(
      'goods_total', case when o.unit_price is not null then round(o.unit_price * o.quantity, 3) end,
      'total', case when o.unit_price is not null then round(o.unit_price * o.quantity + coalesce(o.delivery_fee, 0), 3) end,
      'expired', o.status = 'quoted' and o.quote_expires_at < now())
$$;

create or replace function public.social_order_create(
  p_post_url text, p_network text, p_shop_name text, p_shop_handle text, p_shop_phone text,
  p_item text, p_options text, p_quantity integer, p_price_seen numeric,
  p_customer_name text, p_customer_phone text, p_address text,
  p_lat double precision default null, p_lng double precision default null,
  p_gov smallint default null, p_deleg integer default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  s jsonb := public.social_orders_settings();
  govs jsonb := coalesce(s->'governorates', '[]'::jsonb);
  ph text := regexp_replace(coalesce(p_customer_phone, ''), '\D', '', 'g');
  o social_orders;
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  if not coalesce((s->>'visible')::boolean, false) then raise exception 'Cette fonction n''est pas encore ouverte.'; end if;
  if p_network not in ('instagram', 'facebook', 'tiktok') then raise exception 'Seuls Instagram, Facebook et TikTok sont acceptés.'; end if;
  if p_post_url !~* '^https://([a-z0-9-]+\.)*(instagram\.com|facebook\.com|fb\.watch|fb\.me|tiktok\.com)/' then
    raise exception 'Lien de post invalide.';
  end if;
  if char_length(btrim(coalesce(p_item, ''))) < 2 then raise exception 'Écrivez le produit.'; end if;
  if char_length(btrim(coalesce(p_customer_name, ''))) < 2 then raise exception 'Écrivez votre nom.'; end if;
  if right(ph, 8) !~ '^[2-9][0-9]{7}$' or not (length(ph) = 8 or (length(ph) = 11 and ph like '216%')) then
    raise exception 'Numéro de téléphone tunisien invalide (8 chiffres).';
  end if;
  if char_length(btrim(coalesce(p_address, ''))) < 3 then raise exception 'Écrivez l''adresse de livraison.'; end if;
  if jsonb_array_length(govs) > 0 and (p_gov is null or not govs @> to_jsonb(p_gov)) then
    raise exception 'Pas encore disponible dans votre gouvernorat.';
  end if;
  if (select count(*) from social_orders where client_id = me and created_at > now() - interval '1 hour') >= 10 then
    raise exception 'Trop de demandes en une heure. Réessayez plus tard.';
  end if;
  if public.is_guest_session() then
    perform public.guest_order_guard(ph, 0);
    if (select count(*) from social_orders where client_id = me and status in ('requested', 'quoted', 'confirmed', 'shipping'))
       >= coalesce((public.guest_mode_settings()->>'max_open')::int, 3) then
      raise exception 'Sans compte, vous pouvez avoir % demandes en cours. Créez un compte Lena.',
        coalesce((public.guest_mode_settings()->>'max_open')::int, 3);
    end if;
  end if;
  insert into social_orders (client_id, client_is_guest, post_url, network, shop_name, shop_handle, shop_phone,
      item, options, quantity, price_seen, customer_name, customer_phone, dropoff_address, dropoff_lat, dropoff_lng,
      governorate_id, delegation_id)
  values (me, public.is_guest_session(), left(btrim(p_post_url), 500), p_network,
      nullif(left(btrim(coalesce(p_shop_name, '')), 80), ''), nullif(left(btrim(coalesce(p_shop_handle, '')), 60), ''),
      nullif(left(btrim(coalesce(p_shop_phone, '')), 20), ''),
      left(btrim(p_item), 120), nullif(left(btrim(coalesce(p_options, '')), 200), ''),
      greatest(1, least(coalesce(p_quantity, 1), 20)),
      case when p_price_seen > 0 then round(p_price_seen, 3) end,
      left(btrim(p_customer_name), 80), '+216' || right(ph, 8), left(btrim(p_address), 300), p_lat, p_lng, p_gov, p_deleg)
  returning * into o;
  perform public.social_notify_team('social_new', jsonb_build_object('social_id', o.id, 'number', o.number, 'item', o.item));
  return public.social_order_json(o);
end $$;

-- Offres passées de date : « expirée » (aussi fait toutes les 15 minutes)
create or replace function public.social_orders_tick() returns void
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in update social_orders set status = 'expired', updated_at = now()
            where status = 'quoted' and quote_expires_at < now() returning id, client_id, number loop
    perform public.notify(r.client_id, 'social_expired', jsonb_build_object('social_id', r.id, 'number', r.number));
  end loop;
  for r in update social_orders set expiring_notified = true
            where status = 'quoted' and not expiring_notified
              and quote_expires_at between now() and now() + interval '2 hours' returning id, client_id, number loop
    perform public.notify(r.client_id, 'social_offer_expiring', jsonb_build_object('social_id', r.id, 'number', r.number));
  end loop;
end $$;

create or replace function public.my_social_orders() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(public.social_order_json(o) order by o.created_at desc), '[]'::jsonb)
    from social_orders o where o.client_id = auth.uid()
$$;

create or replace function public.social_order_get(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select public.social_order_json(o) from social_orders o where o.id = p_id and o.client_id = auth.uid()
$$;

-- Crée la course « achats » pour le livreur Lena (le client est le demandeur)
create or replace function public.social_make_job(o social_orders) returns uuid
language plpgsql security definer set search_path = public as $$
declare jid uuid;
begin
  jid := public.delivery_create(null, o.governorate_id, o.delegation_id,
           coalesce(o.pickup_address, o.shop_name, 'Boutique'), o.dropoff_address,
           'Achat depuis un post ' || o.number, o.delivery_fee, o.customer_phone, null,
           o.pickup_lat, o.pickup_lng, o.dropoff_lat, o.dropoff_lng, null);
  perform public.delivery_set_errand(jid,
    o.quantity || ' × ' || o.item || coalesce(' (' || o.options || ')', '')
      || ' chez ' || coalesce(o.shop_name, o.shop_handle, 'la boutique')
      || coalesce(' · ' || o.shop_phone, '') || ' · post : ' || o.post_url,
    round(o.unit_price * o.quantity, 3));
  return jid;
end $$;
revoke all on function public.social_make_job(social_orders) from public, anon, authenticated;

-- Le client accepte : même total que celui affiché, offre encore valable ; un seul livreur même après deux appuis
create or replace function public.social_order_confirm(p_id uuid, p_expected_total numeric) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); o social_orders; total numeric; jid uuid;
begin
  select * into o from social_orders where id = p_id and client_id = me for update;
  if o.id is null then raise exception 'Demande introuvable.'; end if;
  if o.status = 'confirmed' then return public.social_order_json(o); end if;
  if o.status <> 'quoted' then raise exception 'Cette offre n''est plus disponible.'; end if;
  if o.quote_expires_at < now() then
    update social_orders set status = 'expired', updated_at = now() where id = p_id;
    raise exception 'Offre expirée : demandez un nouveau prix.';
  end if;
  total := round(o.unit_price * o.quantity + coalesce(o.delivery_fee, 0), 3);
  if p_expected_total is null or round(p_expected_total, 3) <> total then
    raise exception 'Le prix a changé : vérifiez la nouvelle offre.';
  end if;
  if o.method = 'lena_courier' then
    jid := public.social_make_job(o);
  end if;
  update social_orders set status = 'confirmed', delivery_job_id = jid, confirmed_at = now(), updated_at = now()
   where id = p_id returning * into o;
  perform public.social_notify_team('social_offer_accepted', jsonb_build_object('social_id', o.id, 'number', o.number));
  return public.social_order_json(o);
end $$;

-- Livreur perdu : le client relance la recherche
create or replace function public.social_order_rebook(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); o social_orders; jid uuid;
begin
  select * into o from social_orders where id = p_id and client_id = me for update;
  if o.id is null or o.status <> 'confirmed' or o.method <> 'lena_courier' then raise exception 'Demande introuvable.'; end if;
  if o.delivery_job_id is not null and exists (select 1 from delivery_jobs j where j.id = o.delivery_job_id
       and j.status in ('pending', 'accepted', 'picked_up') and (j.expires_at is null or j.expires_at > now() or j.driver_id is not null)) then
    return public.social_order_json(o);
  end if;
  jid := public.social_make_job(o);
  update social_orders set delivery_job_id = jid, updated_at = now() where id = p_id returning * into o;
  return public.social_order_json(o);
end $$;

create or replace function public.social_order_cancel(p_id uuid, p_reason text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); o social_orders;
begin
  update social_orders set status = 'cancelled', cancel_reason = nullif(left(btrim(coalesce(p_reason, '')), 300), ''), updated_at = now()
   where id = p_id and client_id = me and status in ('requested', 'quoted', 'expired') returning * into o;
  if o.id is null then raise exception 'Impossible d''annuler maintenant.'; end if;
  return public.social_order_json(o);
end $$;

-- Courses liées : ramassé → en route ; livré → livré ; livreur perdu → retour « confirmé » + alerte équipe
create or replace function public.trg_social_job() returns trigger
language plpgsql security definer set search_path = public as $$
declare o social_orders;
begin
  if new.status is not distinct from old.status then return new; end if;
  select * into o from social_orders where delivery_job_id = new.id;
  if o.id is null then return new; end if;
  if new.status = 'picked_up' then
    update social_orders set status = 'shipping', updated_at = now() where id = o.id and status = 'confirmed';
    perform public.notify(o.client_id, 'social_shipped', jsonb_build_object('social_id', o.id, 'number', o.number, 'job_id', new.id));
  elsif new.status = 'delivered' then
    update social_orders set status = 'delivered', delivered_at = now(), updated_at = now() where id = o.id;
    perform public.notify(o.client_id, 'social_delivered', jsonb_build_object('social_id', o.id, 'number', o.number));
  elsif new.status in ('cancelled', 'declined') and o.status in ('confirmed', 'shipping') then
    update social_orders set status = 'confirmed', updated_at = now() where id = o.id;
    perform public.social_notify_team('social_courier_lost', jsonb_build_object('social_id', o.id, 'number', o.number));
    perform public.notify(o.client_id, 'social_courier_lost', jsonb_build_object('social_id', o.id, 'number', o.number));
  end if;
  return new;
end $$;
drop trigger if exists social_job on public.delivery_jobs;
create trigger social_job after update of status on public.delivery_jobs
  for each row execute function public.trg_social_job();

-- ===== Équipe Lena (admin web) =====
create or replace function public.admin_social_orders(p_status text default null, p_search text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare q text := nullif(btrim(coalesce(p_search, '')), '');
begin
  perform public.admin_begin('commerce', false);
  update social_orders set status = 'expired', updated_at = now() where status = 'quoted' and quote_expires_at < now();
  return coalesce((select jsonb_agg(to_jsonb(o) || jsonb_build_object(
      'total', case when o.unit_price is not null then round(o.unit_price * o.quantity + coalesce(o.delivery_fee, 0), 3) end,
      'job_status', (select j.status from delivery_jobs j where j.id = o.delivery_job_id))
      order by o.created_at desc)
    from (select * from social_orders o
           where (p_status is null or o.status = p_status)
             and (q is null or o.number ilike '%' || q || '%' or o.item ilike '%' || q || '%'
                  or coalesce(o.shop_name, '') ilike '%' || q || '%' or coalesce(o.shop_handle, '') ilike '%' || q || '%'
                  or o.customer_phone ilike '%' || q || '%' or o.customer_name ilike '%' || q || '%')
           order by o.created_at desc limit 200) o), '[]'::jsonb);
end $$;

create or replace function public.admin_social_counts() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_begin('commerce', false);
  return jsonb_build_object('new', (select count(*) from social_orders where status = 'requested'),
                            'lost', (select count(*) from social_orders o where o.status = 'confirmed' and o.method = 'lena_courier'
                                      and not exists (select 1 from delivery_jobs j where j.id = o.delivery_job_id and j.status in ('pending', 'accepted', 'picked_up'))));
end $$;

create or replace function public.admin_social_fee(p_lat1 double precision, p_lng1 double precision, p_lat2 double precision, p_lng2 double precision) returns numeric
language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_begin('commerce', false);
  return public.lena_delivery_fee(p_lat1, p_lng1, p_lat2, p_lng2);
end $$;

create or replace function public.admin_social_order_quote(p_id uuid, p_unit_price numeric, p_method text,
  p_pickup_address text, p_pickup_lat double precision, p_pickup_lng double precision,
  p_delivery_fee numeric, p_note text, p_phone_confirmed boolean default false) returns jsonb
language plpgsql security definer set search_path = public as $$
declare adm uuid := public.admin_begin('commerce'); s jsonb := public.social_orders_settings(); o social_orders;
begin
  select * into o from social_orders where id = p_id for update;
  if o.id is null or o.status not in ('requested', 'quoted', 'expired') then raise exception 'Demande introuvable ou déjà traitée.'; end if;
  if p_method not in ('lena_courier', 'seller_ships') then raise exception 'Mode de livraison invalide.'; end if;
  if p_unit_price is null or p_unit_price <= 0 then raise exception 'Prix unitaire obligatoire.'; end if;
  if p_delivery_fee is null or p_delivery_fee < 0 then raise exception 'Frais de livraison obligatoires.'; end if;
  -- le livreur avance l'argent au vendeur : plafond
  if p_method = 'lena_courier' and p_unit_price * o.quantity > coalesce((s->>'max_total')::numeric, 100) then
    raise exception 'Montant des articles au-dessus du plafond (% DT) pour une course Lena.', coalesce((s->>'max_total')::numeric, 100);
  end if;
  if p_method = 'lena_courier' and char_length(btrim(coalesce(p_pickup_address, ''))) < 3 then
    raise exception 'Adresse de retrait chez le vendeur obligatoire.';
  end if;
  if o.client_is_guest and not coalesce(p_phone_confirmed, false) and not o.phone_confirmed then
    raise exception 'Client invité : appelez-le et cochez « Client confirmé par téléphone ».';
  end if;
  update social_orders set unit_price = round(p_unit_price, 3), method = p_method,
      pickup_address = nullif(left(btrim(coalesce(p_pickup_address, '')), 300), ''),
      pickup_lat = p_pickup_lat, pickup_lng = p_pickup_lng, delivery_fee = round(p_delivery_fee, 3),
      quote_note = nullif(left(btrim(coalesce(p_note, '')), 500), ''),
      phone_confirmed = phone_confirmed or coalesce(p_phone_confirmed, false),
      quoted_at = now(), quote_expires_at = now() + make_interval(hours => coalesce((s->>'quote_hours')::int, 24)),
      expiring_notified = false, status = 'quoted', handled_by = adm, updated_at = now()
   where id = p_id returning * into o;
  perform public.admin_log(adm, 'social_quote', 'social_order', o.id::text,
    jsonb_build_object('unit_price', o.unit_price, 'fee', o.delivery_fee, 'method', o.method));
  perform public.notify(o.client_id, 'social_offer_ready', jsonb_build_object('social_id', o.id, 'number', o.number,
    'total', round(o.unit_price * o.quantity + o.delivery_fee, 3)));
  return to_jsonb(o);
end $$;

create or replace function public.admin_social_order_unavailable(p_id uuid, p_reason text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare adm uuid := public.admin_begin('commerce'); o social_orders;
begin
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then raise exception 'Indiquez la raison.'; end if;
  update social_orders set status = 'unavailable', cancel_reason = left(btrim(p_reason), 300), handled_by = adm, updated_at = now()
   where id = p_id and status in ('requested', 'quoted', 'confirmed', 'expired') returning * into o;
  if o.id is null then raise exception 'Demande introuvable ou déjà en livraison.'; end if;
  if o.delivery_job_id is not null then
    update delivery_jobs set status = 'cancelled', cancelled_at = now(), cancel_reason = 'Produit indisponible'
     where id = o.delivery_job_id and status = 'pending';
  end if;
  perform public.admin_log(adm, 'social_unavailable', 'social_order', o.id::text, jsonb_build_object('reason', o.cancel_reason));
  perform public.notify(o.client_id, 'social_unavailable', jsonb_build_object('social_id', o.id, 'number', o.number, 'reason', o.cancel_reason));
  return to_jsonb(o);
end $$;

-- « La boutique envoie » seulement : confirmé → en route → livré
create or replace function public.admin_social_order_advance(p_id uuid, p_status text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare adm uuid := public.admin_begin('commerce'); o social_orders;
begin
  select * into o from social_orders where id = p_id for update;
  if o.id is null or o.method is distinct from 'seller_ships' then raise exception 'Réservé à « livré par la boutique ».'; end if;
  if not ((o.status = 'confirmed' and p_status = 'shipping') or (o.status = 'shipping' and p_status = 'delivered')) then
    raise exception 'Étape impossible.';
  end if;
  update social_orders set status = p_status, handled_by = adm, updated_at = now(),
      delivered_at = case when p_status = 'delivered' then now() end
   where id = p_id returning * into o;
  perform public.admin_log(adm, 'social_' || p_status, 'social_order', o.id::text, '{}'::jsonb);
  perform public.notify(o.client_id, case when p_status = 'shipping' then 'social_shipped' else 'social_delivered' end,
    jsonb_build_object('social_id', o.id, 'number', o.number));
  return to_jsonb(o);
end $$;

-- Droits : rien pour anon ; les fonctions internes ne sont pas appelables
revoke all on function public.social_orders_settings(), public.post_read_allow(), public.social_notify_team(text, jsonb),
  public.social_order_json(social_orders), public.social_orders_tick(), public.my_social_orders(), public.social_order_get(uuid),
  public.social_order_create(text, text, text, text, text, text, text, integer, numeric, text, text, text, double precision, double precision, smallint, integer),
  public.social_order_confirm(uuid, numeric), public.social_order_rebook(uuid), public.social_order_cancel(uuid, text),
  public.admin_social_orders(text, text), public.admin_social_counts(), public.admin_social_fee(double precision, double precision, double precision, double precision),
  public.admin_social_order_quote(uuid, numeric, text, text, double precision, double precision, numeric, text, boolean),
  public.admin_social_order_unavailable(uuid, text), public.admin_social_order_advance(uuid, text)
  from public, anon;
grant execute on function public.social_orders_settings(), public.post_read_allow(), public.my_social_orders(), public.social_order_get(uuid),
  public.social_order_create(text, text, text, text, text, text, text, integer, numeric, text, text, text, double precision, double precision, smallint, integer),
  public.social_order_confirm(uuid, numeric), public.social_order_rebook(uuid), public.social_order_cancel(uuid, text),
  public.admin_social_orders(text, text), public.admin_social_counts(), public.admin_social_fee(double precision, double precision, double precision, double precision),
  public.admin_social_order_quote(uuid, numeric, text, text, double precision, double precision, numeric, text, boolean),
  public.admin_social_order_unavailable(uuid, text), public.admin_social_order_advance(uuid, text)
  to authenticated;
revoke all on function public.social_notify_team(text, jsonb), public.social_orders_tick(), public.social_order_json(social_orders) from authenticated;

select cron.schedule('lena-social-orders', '*/15 * * * *', $$select public.social_orders_tick()$$);
