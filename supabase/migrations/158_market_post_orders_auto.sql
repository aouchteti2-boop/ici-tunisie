-- 158 · Commande depuis un post : 100 % automatique.
--   1. La boutique du post est déjà sur LENA (page Facebook / Instagram / TikTok / site enregistrée) → la demande lui va directement.
--   2. Sinon → invitation créée tout de suite ; le client l'envoie à la boutique en un geste.
--   3. La boutique donne son prix : prix ≤ prix du post → commande LENA créée tout de suite ;
--      plus cher → le client accepte ou refuse sous 24 h.
--   4. Boutique sans réponse en 48 h → demande expirée, le client est prévenu.
--   La commande créée est une vraie commande : contrat, code de livraison, sociétés de livraison, litiges.

alter table mk.product_requests add column if not exists handle text;
alter table mk.product_requests add column if not exists expires_at timestamptz;
alter table mk.product_requests add column if not exists quote_total numeric;
alter table mk.product_requests add column if not exists quote_until timestamptz;
alter table mk.product_requests add column if not exists order_id uuid references mk.orders(id) on delete set null;
alter table mk.product_requests add column if not exists auto boolean not null default false;
alter table mk.product_requests drop constraint if exists product_requests_status_check;
alter table mk.product_requests add constraint product_requests_status_check
  check (status in ('open', 'quoted', 'ordered', 'confirmed', 'on_the_way', 'delivered', 'found', 'closed', 'cancelled', 'expired'));

insert into mk.settings (key, value) values ('post_orders', '{}') on conflict (key) do nothing;
update mk.settings set value = value || jsonb_build_object(
  'merchant_hours', coalesce((value->>'merchant_hours')::int, 48),
  'client_hours', coalesce((value->>'client_hours')::int, 24)) where key = 'post_orders';

-- « facebook:mapage », « instagram:moncompte », « tiktok:moncompte », « web:monsite.tn »
create or replace function mk.social_key(p_network text, p_value text) returns text language plpgsql immutable as $$
declare v text := lower(btrim(coalesce(p_value, ''))); n text := lower(coalesce(p_network, '')); h text;
begin
  if v = '' then return null; end if;
  if v ~ '^https?://' or v ~ '^(www\.|m\.)?(facebook|fb|instagram|tiktok)\.' then
    v := regexp_replace(v, '^https?://', '');
    v := regexp_replace(v, '^(www\.|m\.|web\.|mobile\.)', '');
    h := split_part(v, '/', 1);
    if h like 'facebook.%' or h like 'fb.%' then n := 'facebook';
    elsif h like 'instagram.%' then n := 'instagram';
    elsif h like 'tiktok.%' then n := 'tiktok';
    else return 'web:' || h; end if;
    v := split_part(split_part(split_part(v, '/', 2), '?', 1), '#', 1);
    if v = '' or v in ('profile.php', 'share', 'sharer', 'watch', 'permalink.php', 'story.php', 'groups', 'photo', 'photo.php', 'p', 'reel', 'reels', 'tv', 'stories', 'video', 'l.php', 'marketplace') then return null; end if;
  end if;
  v := regexp_replace(v, '^@', '');
  if v = '' or n = '' then return null; end if;
  if n = 'web' then return 'web:' || regexp_replace(v, '^www\.', ''); end if;
  return n || ':' || v;
end $$;

-- Toutes les clés des pages d'une boutique
create or replace function mk.merchant_social_keys(m mk.merchants) returns text[] language sql stable as $$
  select coalesce(array_agg(k) filter (where k is not null), '{}') from (
    select mk.social_key(e.key, e.value) k from jsonb_each_text(coalesce(m.socials, '{}')) e
  ) x
$$;

-- Boutique du post déjà sur LENA ?
create or replace function mk.merchant_for_post(p_network text, p_handle text, p_link text) returns uuid language plpgsql stable security definer set search_path = mk, public as $$
declare k1 text := mk.social_key(p_network, p_handle); k2 text := mk.social_key(p_network, p_link); r uuid;
begin
  if k1 is null and k2 is null then return null; end if;
  select m.id into r from mk.merchants m
   where m.status = 'approved' and mk.merchant_public(m)
     and (mk.merchant_social_keys(m) && array_remove(array[k1, k2], null))
   order by m.delivered_count desc nulls last limit 1;
  return r;
end $$;

-- Demande du client (remplace l'ancienne version)
drop function if exists public.mk_social_order(text, text, text, text, text, numeric, int, text, text, uuid);
create or replace function public.mk_social_order(p_link text, p_network text, p_shop text, p_item text, p_image text,
  p_price numeric, p_qty int, p_options text, p_note text, p_address_id uuid, p_handle text default null)
returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare v uuid; n int; a mk.addresses; acc mk.accounts; fee numeric; mid uuid; mname text; c text;
        hrs int := mk.setting_num('post_orders', 'merchant_hours', 48)::int;
begin
  if auth.uid() is null then raise exception 'Connectez-vous pour commander.'; end if;
  if char_length(btrim(coalesce(p_item, ''))) < 2 then raise exception 'Indiquez le produit.'; end if;
  if coalesce(p_qty, 0) not between 1 and 20 then raise exception 'Quantité de 1 à 20.'; end if;
  select * into a from mk.addresses where id = p_address_id and user_id = auth.uid();
  if a.id is null then raise exception 'Choisissez votre adresse de livraison.'; end if;
  select * into acc from mk.accounts where user_id = auth.uid();
  select count(*) into n from mk.product_requests where client_id = auth.uid() and created_at > now() - interval '1 day';
  if n >= 10 then raise exception 'Trop de demandes aujourd''hui, réessayez demain.'; end if;
  fee := mk.setting_num('platform', 'default_delivery_fee', 7);
  mid := mk.merchant_for_post(p_network, p_handle, p_link);
  if mid is not null and (select owner_id from mk.merchants where id = mid) = auth.uid() then mid := null; end if;
  insert into mk.product_requests (client_id, link, network, shop_name, handle, title, image, price, qty, options, note,
         address_id, customer_name, phone, address, city, governorate, delivery_fee, merchant_id, auto, expires_at)
  values (auth.uid(), left(nullif(btrim(p_link), ''), 1000), left(nullif(btrim(p_network), ''), 20), left(nullif(btrim(p_shop), ''), 120),
          left(nullif(btrim(p_handle), ''), 80), left(btrim(p_item), 200), left(nullif(btrim(p_image), ''), 400), case when p_price > 0 then p_price end, p_qty,
          left(nullif(btrim(p_options), ''), 200), left(nullif(btrim(p_note), ''), 500),
          a.id, coalesce(acc.full_name, ''), coalesce(acc.phone, ''), a.address, a.city, a.governorate, fee, mid, true,
          now() + make_interval(hours => hrs))
  returning id into v;
  if mid is not null then
    select name into mname from mk.merchants where id = mid;
    perform mk.notify((select owner_id from mk.merchants where id = mid), 'request_new',
      jsonb_build_object('request_id', v, 'title', left(btrim(p_item), 80), 'hours', hrs));
    return jsonb_build_object('id', v, 'merchant', mname);
  end if;
  c := upper(substr(md5(random()::text || v::text || clock_timestamp()::text), 1, 8));
  insert into mk.merchant_invites (code, request_id, created_by, shop_name) values (c, v, auth.uid(), left(nullif(btrim(p_shop), ''), 120));
  return jsonb_build_object('id', v, 'invite', c, 'title', left(btrim(p_item), 200), 'shop', nullif(btrim(p_shop), ''));
end $$;

-- La demande devient une vraie commande LENA
create or replace function mk.request_to_order(p_id uuid) returns uuid language plpgsql security definer set search_path = mk, public as $$
declare r mk.product_requests; m mk.merchants; acc mk.accounts; ad mk.addresses; items jsonb; sub numeric; fee numeric; num text; o mk.orders;
begin
  select * into r from mk.product_requests where id = p_id for update;
  if r.id is null or r.order_id is not null then return r.order_id; end if;
  select * into m from mk.merchants where id = r.merchant_id;
  select * into acc from mk.accounts where user_id = r.client_id;
  select * into ad from mk.addresses where id = r.address_id;
  sub := r.quote_total;
  fee := coalesce((select coalesce((c.prices->>coalesce(ad.governorate, r.governorate))::numeric, (c.prices->>'default')::numeric) from mk.companies c
                    where c.id = m.preferred_company and c.status = 'approved'), r.delivery_fee, mk.setting_num('platform', 'default_delivery_fee', 7));
  items := jsonb_build_array(jsonb_build_object('product_id', null, 'name', r.title, 'variant', r.options, 'qty', r.qty,
    'unit_price', round(sub / greatest(r.qty, 1), 3), 'total', sub, 'image', r.image, 'source', 'post', 'link', r.link, 'request_id', r.id));
  num := 'LN-' || to_char(now(), 'YYMMDD') || '-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 5));
  insert into mk.orders (number, client_id, merchant_id, items, subtotal, delivery_fee, total, payment_method, customer_name, phone, phone8,
    address, city, governorate, instructions, delivery_code, cod_expected, client_key, discount)
  values (num, r.client_id, m.id, items, sub, fee, sub + fee, 'cod', coalesce(nullif(acc.full_name, ''), r.customer_name), coalesce(acc.phone, r.phone), acc.phone8,
    coalesce(ad.address, r.address), coalesce(ad.city, r.city), coalesce(ad.governorate, r.governorate), ad.instructions,
    lpad((floor(random() * 10000))::int::text, 4, '0'), sub + fee, 'post-' || r.id, 0)
  returning * into o;
  perform mk.event(o.id, 'pending_merchant', 'client', 'Commande depuis un post');
  insert into mk.agreements (order_id, version, number, snapshot, client_accepted_at)
  values (o.id, 1, 'AC-' || substr(num, 4), jsonb_build_object(
    'order_number', num, 'version', 1, 'source', 'post', 'link', r.link,
    'customer', jsonb_build_object('name', o.customer_name, 'phone', o.phone, 'phone_verified_at', acc.phone_verified_at,
       'address', o.address, 'city', o.city, 'governorate', o.governorate, 'instructions', o.instructions),
    'merchant', jsonb_build_object('name', m.name, 'phone', m.phone, 'address', m.address, 'governorate', m.governorate,
       'verified', m.verification = 'approved', 'legal', m.legal),
    'items', items, 'subtotal', sub, 'discount', 0, 'delivery_fee', fee, 'total', sub + fee, 'payment', 'cod', 'terms', mk.terms_for(m)), now());
  update mk.product_requests set status = 'ordered', order_id = o.id, final_total = o.total, quote_until = null, expires_at = null, updated_at = now() where id = r.id;
  perform mk.notify(r.client_id, 'request_ordered', jsonb_build_object('request_id', r.id, 'order_id', o.id, 'number', num, 'title', coalesce(r.title, 'Produit'), 'total', o.total));
  perform mk.notify(m.owner_id, 'order_new', jsonb_build_object('order_id', o.id, 'number', num, 'total', o.total));
  return o.id;
end $$;

-- Boutique : son prix pour les produits (sans la livraison)
drop function if exists public.mk_merchant_request_confirm(uuid, numeric, text);
create or replace function public.mk_merchant_request_confirm(p_id uuid, p_total numeric, p_note text default null) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare r mk.product_requests; mid uuid := mk.my_merchant(); post_total numeric; oid uuid;
begin
  if mid is null or not exists (select 1 from mk.merchants m where m.id = mid and m.status = 'approved') then raise exception 'Boutique pas encore validée par LENA.'; end if;
  if coalesce(p_total, 0) <= 0 then raise exception 'Indiquez le prix des produits.'; end if;
  select * into r from mk.product_requests where id = p_id and merchant_id = mid and status in ('open', 'found') for update;
  if r.id is null then raise exception 'Demande introuvable.'; end if;
  post_total := r.price * r.qty;
  update mk.product_requests set quote_total = round(p_total, 3), admin_note = coalesce(left(nullif(btrim(p_note), ''), 500), admin_note), updated_at = now()
   where id = r.id;
  if post_total is not null and p_total <= post_total then
    oid := mk.request_to_order(r.id);
    return jsonb_build_object('status', 'ordered', 'order_id', oid);
  end if;
  update mk.product_requests set status = 'quoted', expires_at = null,
         quote_until = now() + make_interval(hours => mk.setting_num('post_orders', 'client_hours', 24)::int) where id = r.id;
  perform mk.notify(r.client_id, 'request_quote', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit'),
    'total', round(p_total, 3) + coalesce(r.delivery_fee, 0), 'post', post_total));
  return jsonb_build_object('status', 'quoted');
end $$;

-- Client : accepter ou refuser le prix de la boutique
create or replace function public.mk_request_answer(p_id uuid, p_accept boolean) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare r mk.product_requests; oid uuid;
begin
  select * into r from mk.product_requests where id = p_id and client_id = auth.uid() for update;
  if r.id is null or r.status <> 'quoted' then raise exception 'Demande introuvable.'; end if;
  if r.quote_until < now() then raise exception 'Le délai pour répondre est passé.'; end if;
  if not coalesce(p_accept, false) then
    update mk.product_requests set status = 'cancelled', quote_until = null, updated_at = now() where id = r.id;
    perform mk.notify((select owner_id from mk.merchants where id = r.merchant_id), 'request_declined', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit')));
    return jsonb_build_object('status', 'cancelled');
  end if;
  oid := mk.request_to_order(r.id);
  return jsonb_build_object('status', 'ordered', 'order_id', oid);
end $$;

-- Invitation acceptée : la page du post est rattachée à la boutique (les prochains posts iront directement)
create or replace function mk.trg_invite_link_social() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare r mk.product_requests; m mk.merchants; k text;
begin
  if new.merchant_id is null or old.merchant_id is not null then return new; end if;
  select * into r from mk.product_requests where id = new.request_id;
  if r.network not in ('facebook', 'instagram', 'tiktok') or nullif(btrim(r.handle), '') is null then return new; end if;
  select * into m from mk.merchants where id = new.merchant_id;
  k := mk.social_key(r.network, r.handle);
  if k is null or k = any(mk.merchant_social_keys(m)) then return new; end if;
  if nullif(btrim(coalesce(m.socials->>r.network, '')), '') is null then
    update mk.merchants set socials = coalesce(socials, '{}') || jsonb_build_object(r.network, r.handle), updated_at = now() where id = m.id;
  end if;
  update mk.product_requests set expires_at = now() + make_interval(hours => mk.setting_num('post_orders', 'merchant_hours', 48)::int) where id = r.id and status = 'open';
  return new;
end $$;
drop trigger if exists mk_invites_link_social on mk.merchant_invites;
create trigger mk_invites_link_social after update of merchant_id on mk.merchant_invites for each row execute function mk.trg_invite_link_social();

-- Délais : boutique sans réponse en 48 h, client sans réponse en 24 h
create or replace function mk.post_requests_tick() returns void language plpgsql security definer set search_path = mk, public as $$
declare r record;
begin
  for r in select * from mk.product_requests where status = 'open' and auto and expires_at < now() loop
    update mk.product_requests set status = 'expired', updated_at = now() where id = r.id;
    perform mk.notify(r.client_id, 'request_expired', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit')));
  end loop;
  for r in select * from mk.product_requests where status = 'quoted' and quote_until < now() loop
    update mk.product_requests set status = 'cancelled', quote_until = null, updated_at = now() where id = r.id;
    perform mk.notify(r.client_id, 'request_expired', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit')));
    perform mk.notify((select owner_id from mk.merchants where id = r.merchant_id), 'request_declined', jsonb_build_object('request_id', r.id, 'title', coalesce(r.title, 'Produit')));
  end loop;
end $$;
do $$ begin perform cron.unschedule('lena-mk-post-requests'); exception when others then null; end $$;
select cron.schedule('lena-mk-post-requests', '11,41 * * * *', 'select mk.post_requests_tick()');

-- Ce que le client et la boutique voient
create or replace function public.mk_my_requests() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'link', r.link, 'network', r.network, 'shop', r.shop_name, 'title', r.title,
      'image', r.image, 'price', r.price, 'qty', r.qty, 'options', r.options, 'note', r.note, 'delivery_fee', r.delivery_fee,
      'final_total', r.final_total, 'address', r.address, 'city', r.city, 'governorate', r.governorate,
      'status', r.status, 'product_id', r.product_id, 'admin_note', r.admin_note, 'created_at', r.created_at, 'updated_at', r.updated_at,
      'agreement', r.agreement, 'merchant_id', r.merchant_id, 'merchant', (select m.name from mk.merchants m where m.id = r.merchant_id),
      'quote_total', r.quote_total, 'quote_until', r.quote_until, 'expires_at', r.expires_at, 'order_id', r.order_id, 'auto', r.auto,
      'invite', (select i.code from mk.merchant_invites i where i.request_id = r.id and i.merchant_id is null))
      order by r.created_at desc), '[]')
    from mk.product_requests r where r.client_id = auth.uid()
$$;

create or replace function public.mk_merchant_invited_requests() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'title', r.title, 'link', r.link, 'image', r.image, 'price', r.price, 'qty', r.qty,
      'options', r.options, 'note', r.note, 'city', r.city, 'governorate', r.governorate, 'status', r.status, 'final_total', r.final_total,
      'delivery_fee', r.delivery_fee, 'quote_total', r.quote_total, 'expires_at', r.expires_at, 'order_id', r.order_id, 'created_at', r.created_at)
      order by r.created_at desc), '[]')
    from mk.product_requests r where r.merchant_id = mk.my_merchant() and r.status not in ('cancelled', 'expired', 'closed')
$$;

revoke all on function mk.request_to_order(uuid) from public, anon, authenticated;
revoke all on function mk.post_requests_tick() from public, anon, authenticated;
revoke all on function mk.merchant_for_post(text, text, text) from public, anon, authenticated;
do $$ declare f text; begin
  foreach f in array array['public.mk_social_order(text, text, text, text, text, numeric, int, text, text, uuid, text)',
    'public.mk_merchant_request_confirm(uuid, numeric, text)', 'public.mk_request_answer(uuid, boolean)'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
