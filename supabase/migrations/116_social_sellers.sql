-- 116 : « Acheter depuis un post », suite :
--   * vendeurs mémorisés (adresse de retrait, nombre de demandes) ;
--   * estimation immédiate pour le client (produit + livraison) ;
--   * page de réponse du vendeur sans compte (lien secret par demande) ;
--   * photo du produit prise par le livreur au retrait, visible par le client.
-- Rien n'est supprimé ; les commandes, courses et commissions existantes ne changent pas.

alter table public.social_orders
  add column if not exists seller_token text unique,
  add column if not exists seller_answer jsonb,
  add column if not exists seller_answered_at timestamptz;

create table if not exists public.social_sellers (
  id uuid primary key default gen_random_uuid(),
  network text,
  handle text,
  phone8 text,
  name text,
  pickup_address text,
  pickup_lat double precision,
  pickup_lng double precision,
  quotes integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index if not exists social_sellers_handle_uq on public.social_sellers (network, lower(handle)) where coalesce(handle, '') <> '';
create unique index if not exists social_sellers_phone_uq on public.social_sellers (phone8) where coalesce(phone8, '') <> '';
alter table public.social_sellers enable row level security; -- aucune politique : lu seulement par les fonctions ci-dessous

-- Vendeur connu d'une demande (par compte, sinon par téléphone)
create or replace function public.social_seller_of(p_network text, p_handle text, p_phone text) returns public.social_sellers
language sql stable security definer set search_path = public as $$
  select s.* from social_sellers s
   where (coalesce(p_handle, '') <> '' and s.network = p_network and lower(s.handle) = lower(btrim(p_handle, '@ ')))
      or (length(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g')) >= 8 and s.phone8 = right(regexp_replace(p_phone, '\D', '', 'g'), 8))
   order by s.quotes desc limit 1
$$;
revoke all on function public.social_seller_of(text, text, text) from public, anon, authenticated;

-- Quand l'équipe envoie une offre : on retient le vendeur (adresse de retrait…) pour la prochaine fois
create or replace function public.social_remember_seller() returns trigger
language plpgsql security definer set search_path = public as $$
declare h text := nullif(lower(btrim(coalesce(new.shop_handle, ''), '@ ')), '');
        p text := nullif(right(regexp_replace(coalesce(new.shop_phone, ''), '\D', '', 'g'), 8), '');
        sid uuid;
begin
  if new.status <> 'quoted' or old.status = 'quoted' or (h is null and (p is null or length(p) < 8)) then return new; end if;
  select id into sid from public.social_seller_of(new.network, h, p);
  if sid is null then
    insert into social_sellers (network, handle, phone8, name, pickup_address, pickup_lat, pickup_lng, quotes)
    values (new.network, h, case when length(p) = 8 then p end, new.shop_name, new.pickup_address, new.pickup_lat, new.pickup_lng, 1)
    on conflict do nothing;
  else
    update social_sellers set
      name = coalesce(nullif(new.shop_name, ''), name),
      phone8 = coalesce(phone8, case when length(p) = 8 and not exists (select 1 from social_sellers x where x.phone8 = p) then p end),
      handle = coalesce(handle, h),
      pickup_address = coalesce(nullif(new.pickup_address, ''), pickup_address),
      pickup_lat = coalesce(new.pickup_lat, pickup_lat), pickup_lng = coalesce(new.pickup_lng, pickup_lng),
      quotes = quotes + 1, updated_at = now()
    where id = sid;
  end if;
  return new;
end $$;
drop trigger if exists social_remember_seller on public.social_orders;
create trigger social_remember_seller after update of status on public.social_orders
  for each row execute function public.social_remember_seller();

-- Le client ne voit jamais le lien secret du vendeur ; il voit la photo prise au retrait
create or replace function public.social_order_json(o social_orders) returns jsonb
language sql stable security definer set search_path = public as $$
  select to_jsonb(o) - 'handled_by' - 'phone_confirmed' - 'expiring_notified' - 'seller_token' - 'seller_answer' - 'seller_answered_at'
    || jsonb_build_object(
      'goods_total', case when o.unit_price is not null then round(o.unit_price * o.quantity, 3) end,
      'total', case when o.unit_price is not null then round(o.unit_price * o.quantity + coalesce(o.delivery_fee, 0), 3) end,
      'expired', o.status = 'quoted' and o.quote_expires_at < now(),
      'pickup_photo', (select j.receipt_path from delivery_jobs j where j.id = o.delivery_job_id),
      'seller_known', (select s.quotes from public.social_seller_of(o.network, o.shop_handle, o.shop_phone) s))
$$;

-- Estimation immédiate (client) : produit + livraison. Livraison exacte si le vendeur est connu, sinon « à partir de ».
create or replace function public.social_estimate(p_network text, p_handle text, p_phone text,
  p_price numeric, p_quantity integer, p_lat double precision default null, p_lng double precision default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s social_sellers; goods numeric; fee numeric; exact boolean := false;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if not coalesce((public.social_orders_settings()->>'visible')::boolean, false) then return null; end if;
  select * into s from public.social_seller_of(p_network, p_handle, p_phone);
  goods := case when p_price > 0 and p_price < 100000 then round(p_price * greatest(1, least(coalesce(p_quantity, 1), 20)), 3) end;
  if s.id is not null and s.pickup_lat is not null and p_lat is not null then
    fee := public.lena_delivery_fee(s.pickup_lat, s.pickup_lng, p_lat, p_lng); exact := true;
  else
    fee := public.lena_delivery_fee(null, null, null, null); -- tarif de base
  end if;
  return jsonb_build_object('goods', goods, 'delivery', fee, 'delivery_exact', exact,
    'total', case when goods is not null then goods + fee end,
    'seller_known', s.id is not null, 'seller_quotes', coalesce(s.quotes, 0));
end $$;
revoke all on function public.social_estimate(text, text, text, numeric, integer, double precision, double precision) from public, anon;
grant execute on function public.social_estimate(text, text, text, numeric, integer, double precision, double precision) to authenticated;

-- Équipe : lien de réponse pour le vendeur (+ ce qu'on sait déjà de lui)
create or replace function public.admin_social_seller_link(p_id uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare o social_orders; s social_sellers; tok text;
begin
  perform public.admin_begin('commerce', false);
  select * into o from social_orders where id = p_id;
  if o.id is null then raise exception 'Demande introuvable.'; end if;
  tok := o.seller_token;
  if tok is null then
    tok := left(replace(gen_random_uuid()::text, '-', ''), 20);
    update social_orders set seller_token = tok where id = p_id and seller_token is null returning seller_token into tok;
    if tok is null then select seller_token into tok from social_orders where id = p_id; end if;
  end if;
  select * into s from public.social_seller_of(o.network, o.shop_handle, o.shop_phone);
  return jsonb_build_object('token', tok, 'answer', o.seller_answer, 'answered_at', o.seller_answered_at,
    'seller', case when s.id is not null then jsonb_build_object('name', s.name, 'pickup_address', s.pickup_address,
      'pickup_lat', s.pickup_lat, 'pickup_lng', s.pickup_lng, 'quotes', s.quotes) end);
end $$;
revoke all on function public.admin_social_seller_link(uuid) from public, anon;
grant execute on function public.admin_social_seller_link(uuid) to authenticated;

-- Page vendeur (sans compte) : ce qu'il voit. Jamais le nom, le téléphone ni l'adresse du client.
create or replace function public.social_seller_view(p_token text) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('number', o.number, 'item', o.item, 'options', o.options, 'quantity', o.quantity,
      'post_url', o.post_url, 'network', o.network, 'shop_name', o.shop_name, 'price_seen', o.price_seen,
      'open', o.status = 'requested', 'answer', o.seller_answer,
      'requests', (select count(*) from social_orders x
                    where x.created_at > now() - interval '90 days'
                      and ((coalesce(o.shop_handle, '') <> '' and x.network = o.network and lower(x.shop_handle) = lower(o.shop_handle))
                        or (coalesce(o.shop_phone, '') <> '' and right(x.shop_phone, 8) = right(o.shop_phone, 8)))))
    from social_orders o
   where length(coalesce(p_token, '')) between 10 and 40 and o.seller_token = p_token
$$;
grant execute on function public.social_seller_view(text) to anon, authenticated;

create or replace function public.social_seller_answer(p_token text, p_available boolean, p_price numeric,
  p_pickup_address text, p_reason text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare o social_orders; a jsonb;
begin
  if length(coalesce(p_token, '')) not between 10 and 40 then raise exception 'Lien invalide.'; end if;
  select * into o from social_orders where seller_token = p_token for update;
  if o.id is null then raise exception 'Lien invalide.'; end if;
  if o.status <> 'requested' then raise exception 'Cette demande est déjà traitée. Merci !'; end if;
  if o.seller_answered_at is not null and o.seller_answered_at > now() - interval '20 seconds' then raise exception 'Réponse déjà reçue.'; end if;
  if p_available then
    if p_price is null or p_price <= 0 or p_price > 100000 then raise exception 'Écrivez le prix exact.'; end if;
    if char_length(btrim(coalesce(p_pickup_address, ''))) < 3 then raise exception 'Écrivez où récupérer le produit.'; end if;
    a := jsonb_build_object('available', true, 'price', round(p_price, 3), 'pickup_address', left(btrim(p_pickup_address), 200));
  else
    a := jsonb_build_object('available', false, 'reason', left(btrim(coalesce(p_reason, '')), 120));
  end if;
  update social_orders set seller_answer = a, seller_answered_at = now(), updated_at = now() where id = o.id;
  perform public.social_notify_team('social_seller_answered', jsonb_build_object('social_id', o.id, 'number', o.number,
    'available', p_available));
  return jsonb_build_object('ok', true);
end $$;
grant execute on function public.social_seller_answer(text, boolean, numeric, text, text) to anon, authenticated;
