-- 202 : LENA nouvelle app — un commerçant ne doit pas pouvoir espionner un autre commerçant.
-- 1. Plus de nombre de ventes (sold) dans les données publiques ; le classement « les plus vendus » reste calculé côté serveur.
-- 2. Stock public = 0 (épuisé) ou 99 (disponible, quantité cachée) + stock_level ('out' | 'low' | 'ok').
-- 3. Vente flash : plus de « reste N », seulement 'few' et une barre arrondie ('progress' par paliers de 25 %).
-- 4. Image de catégorie = produit le plus récent, plus le best-seller.
-- 5. Boutique privée : mk.merchants.market_hidden (hors marketplace, accessible par son lien).
-- 6. Anti-concurrents : liste de blocage par boutique, plafond de commandes en attente, refus dans plusieurs boutiques.
-- Le nombre de colis livrés d'une boutique est arrondi par paliers (0, 5, 10, 50, 100, 500, 1000).

alter table mk.merchants add column if not exists market_hidden boolean not null default false;

create table if not exists mk.merchant_blocks (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  phone8 text,
  client_id uuid,
  note text,
  created_at timestamptz not null default now(),
  check (phone8 is not null or client_id is not null)
);
create unique index if not exists merchant_blocks_phone_uq on mk.merchant_blocks (merchant_id, phone8) where phone8 is not null;
create unique index if not exists merchant_blocks_client_uq on mk.merchant_blocks (merchant_id, client_id) where client_id is not null;
alter table mk.merchant_blocks enable row level security;
revoke all on mk.merchant_blocks from public, anon, authenticated;

-- ---------------------------------------------------------------- helpers
create or replace function mk.stock_level(s integer) returns text
  language sql immutable set search_path = pg_catalog, pg_temp
as $$ select case when s is null then 'ok' when s <= 0 then 'out' when s <= 5 then 'low' else 'ok' end $$;

create or replace function mk.pub_stock(s integer) returns integer
  language sql immutable set search_path = pg_catalog, pg_temp
as $$ select case when s is null then null when s <= 0 then 0 else 99 end $$;

create or replace function mk.pub_variants(v jsonb) returns jsonb
  language sql immutable set search_path = pg_catalog, pg_temp
as $$
  select case when v is null or jsonb_typeof(v) <> 'array' then v else
    (select coalesce(jsonb_agg(case when x ? 'stock' and jsonb_typeof(x->'stock') = 'number'
                                    then (x - 'stock') || jsonb_build_object('stock', mk.pub_stock((x->>'stock')::numeric::int),
                                                                             'stock_level', mk.stock_level((x->>'stock')::numeric::int))
                                    else x end order by o), '[]'::jsonb)
       from jsonb_array_elements(v) with ordinality t(x, o)) end
$$;

create or replace function mk.count_bucket(n integer) returns integer
  language sql immutable set search_path = pg_catalog, pg_temp
as $$ select case when coalesce(n, 0) < 5 then 0 when n < 10 then 5 when n < 50 then 10 when n < 100 then 50
                  when n < 500 then 100 when n < 1000 then 500 else 1000 end $$;

create or replace function mk.in_market(m mk.merchants) returns boolean
  language sql stable set search_path = mk, public
as $$ select mk.merchant_public(m) and not coalesce(m.market_hidden, false) $$;

-- ---------------------------------------------------------------- cartes publiques
create or replace function mk.product_card(p mk.products, m mk.merchants)
 returns jsonb language sql stable set search_path to 'mk', 'public'
as $function$
  select jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'image', p.images[1],
    'stock', mk.pub_stock(p.stock), 'stock_level', mk.stock_level(p.stock),
    'merchant_id', m.id, 'merchant', m.name, 'verified', m.verification = 'approved', 'rating', m.rating,
    'ratings_count', m.ratings_count, 'delivered', mk.count_bucket(m.delivered_count), 'delivered_plus', true, 'success', m.success_rate,
    'category_id', p.category_id, 'created_at', p.created_at)
$function$;

create or replace function mk.site_product(p mk.products)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price,
    'images', to_jsonb(coalesce(p.images, '{}')), 'description', left(coalesce(p.description, ''), 600),
    'stock', mk.pub_stock(p.stock), 'stock_level', mk.stock_level(p.stock),
    'category_id', p.category_id, 'category', c.name_fr, 'category_ar', c.name_ar, 'variants', mk.pub_variants(p.variants), 'condition', p.condition)
  from (select 1) z left join mk.categories c on c.id = p.category_id
$function$;

create or replace function mk.flash_for(p_product uuid)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select jsonb_build_object('id', f.id, 'price', f.flash_price, 'ends_at', f.ends_at,
           'few', (f.qty - f.sold) <= 3,
           'progress', least(75, (floor(f.sold::numeric / nullif(f.qty, 0) * 4) * 25)::int))
    from mk.flash_offers f where f.product_id = p_product and f.active and now() between f.starts_at and f.ends_at and f.sold < f.qty
   order by f.flash_price limit 1
$function$;

create or replace function mk.merchant_card(m mk.merchants)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select jsonb_build_object('id', m.id, 'name', m.name, 'description', m.description, 'governorate', m.governorate,
    'logo', m.logo_path, 'cover', m.cover_path, 'verified', m.verification = 'approved', 'rating', m.rating,
    'ratings_count', m.ratings_count, 'socials', m.socials, 'policies', m.policies, 'phone', m.phone,
    'delivered', mk.count_bucket(m.delivered_count), 'delivered_plus', true, 'success', m.success_rate,
    'closed_until', case when m.closed_until >= current_date then m.closed_until end, 'closed_note', case when m.closed_until >= current_date then m.closed_note end,
    'kind', m.kind, 'products', (select count(*) from mk.products p where p.merchant_id = m.id and p.active),
    'legal', mk.merchant_legal(m))
$function$;

-- ---------------------------------------------------------------- RPC publiques
create or replace function public.mk_flash_live()
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select coalesce(jsonb_agg(mk.product_card(p, m) || jsonb_build_object('flash', mk.flash_for(p.id)) order by f.ends_at), '[]')
    from mk.flash_offers f join mk.products p on p.id = f.product_id join mk.merchants m on m.id = p.merchant_id
   where f.active and now() between f.starts_at and f.ends_at and f.sold < f.qty and p.active and mk.in_market(m)
$function$;

create or replace function public.mk_home()
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select jsonb_build_object(
    'categories', (select coalesce(jsonb_agg(to_jsonb(c) || jsonb_build_object('cover', (select p.images[1] from mk.products p join mk.merchants m on m.id = p.merchant_id where p.category_id = c.id and p.active and not coalesce(p.admin_hidden, false) and mk.in_market(m) and coalesce(array_length(p.images, 1), 0) > 0 order by p.created_at desc limit 1)) order by c.sort), '[]') from mk.categories c),
    'flash', public.mk_flash_live(),
    'stores', (select coalesce(jsonb_agg(mk.merchant_card(m) order by m.verification = 'approved' desc, m.ratings_count desc, m.created_at desc), '[]')
                 from (select * from mk.merchants m where mk.in_market(m) limit 12) m),
    'latest', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.created_at desc), '[]') from
                 (select p.* from mk.products p join mk.merchants m on m.id = p.merchant_id where p.active and mk.in_market(m) order by p.created_at desc limit 12) p
                 join mk.merchants m on m.id = p.merchant_id),
    'popular', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.sold desc), '[]') from
                 (select p.* from mk.products p join mk.merchants m on m.id = p.merchant_id where p.active and mk.in_market(m) order by p.sold desc, p.created_at desc limit 12) p
                 join mk.merchants m on m.id = p.merchant_id))
$function$;

create or replace function public.mk_cart_check(p_ids uuid[])
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price,
      'stock', mk.pub_stock(p.stock), 'stock_level', mk.stock_level(p.stock), 'variants', mk.pub_variants(p.variants),
      'available', p.active and mk.merchant_public(m), 'flash', mk.flash_for(p.id))), '[]')
    from mk.products p join mk.merchants m on m.id = p.merchant_id where p.id = any(p_ids)
$function$;

create or replace function public.mk_product(p_id uuid)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select (case when m.owner_id = auth.uid() or mk.is_admin() then to_jsonb(p)
               else (to_jsonb(p) - 'sold' - 'stock' - 'variants' - 'admin_hidden')
                    || jsonb_build_object('stock', mk.pub_stock(p.stock), 'stock_level', mk.stock_level(p.stock), 'variants', mk.pub_variants(p.variants)) end)
    || jsonb_build_object('merchant', mk.merchant_card(m), 'terms', mk.terms_for(m), 'flash', mk.flash_for(p.id),
    'delivery_fee', coalesce((select (c.prices->>'default')::numeric from mk.companies c where c.id = m.preferred_company and c.status = 'approved'),
                             ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric),
    'category', (select jsonb_build_object('id', c.id, 'name_fr', c.name_fr, 'name_ar', c.name_ar, 'name_en', c.name_en, 'fields', c.fields, 'checks', c.checks)
                   from mk.categories c where c.id = p.category_id),
    'sheet_missing', case when m.owner_id = auth.uid() or mk.is_admin()
                          then to_jsonb(mk.product_sheet_missing(p.category_id, p.description, p.images, p.specs)) end)
    from mk.products p join mk.merchants m on m.id = p.merchant_id
   where p.id = p_id and ((p.active and mk.merchant_public(m)) or m.owner_id = auth.uid() or mk.is_admin())
$function$;

create or replace function public.mk_search(p_q text default null::text, p_category integer default null::integer, p_merchant uuid default null::uuid, p_limit integer default 40)
 returns jsonb language plpgsql stable security definer set search_path to 'mk', 'public', 'extensions'
as $function$
declare q text := mk.norm(p_q); w text[];
begin
  w := case when q = '' then '{}'::text[] else regexp_split_to_array(regexp_replace(q, '\s+', ' ', 'g'), ' ') end;
  return (select coalesce(jsonb_agg(mk.product_card(z.prod, m) order by z.rank desc, z.sold desc, z.created_at desc), '[]') from (
    select p as prod, p.sold, p.created_at, p.merchant_id, case when q = '' then 0
                     when mk.norm(p.name) like '%' || q || '%' then 3
                     when (select bool_and(mk.norm(p.name || ' ' || coalesce(p.description, '') || ' ' || m2.name) like '%' || x || '%') from unnest(w) x) then 2
                     else 1 end as rank
      from mk.products p join mk.merchants m2 on m2.id = p.merchant_id
     where p.active and mk.merchant_public(m2)
       and (p_merchant is not null or not coalesce(m2.market_hidden, false))
       and (p_category is null or p.category_id = p_category)
       and (p_merchant is null or p.merchant_id = p_merchant)
       and (q = ''
            or (select bool_and(mk.norm(p.name || ' ' || coalesce(p.description, '') || ' ' || m2.name) like '%' || x || '%') from unnest(w) x)
            or extensions.word_similarity(q, mk.norm(p.name)) >= 0.45)
     order by rank desc, p.sold desc, p.created_at desc limit least(coalesce(p_limit, 40), 100)) z
  join mk.merchants m on m.id = z.merchant_id);
end $function$;

create or replace function public.mk_related(p_product uuid)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  with me as (select * from mk.products where id = p_product),
  together as (
    select (it->>'product_id')::uuid pid, count(*) n
      from mk.orders o, jsonb_array_elements(o.items) it
     where o.status not in ('rejected', 'cancelled')
       and o.items @> jsonb_build_array(jsonb_build_object('product_id', p_product::text))
       and (it->>'product_id') <> p_product::text
     group by 1 order by 2 desc limit 8),
  sim as (
    select p.id pid from mk.products p, me
     where p.id <> me.id and p.active and (p.category_id = me.category_id or p.merchant_id = me.merchant_id)
     order by (p.category_id = me.category_id) desc, p.sold desc, p.created_at desc limit 12)
  select jsonb_build_object(
    'together', (select coalesce(jsonb_agg(mk.product_card(p, m) order by t.n desc), '[]') from together t
                   join mk.products p on p.id = t.pid and p.active join mk.merchants m on m.id = p.merchant_id, me
                  where mk.merchant_public(m) and (p.merchant_id = me.merchant_id or mk.in_market(m))),
    'similar', (select coalesce(jsonb_agg(mk.product_card(p, m)), '[]') from sim s
                   join mk.products p on p.id = s.pid join mk.merchants m on m.id = p.merchant_id, me
                  where mk.merchant_public(m) and (p.merchant_id = me.merchant_id or mk.in_market(m)) and p.id not in (select pid from together)))
$function$;

create or replace function public.mk_popular_in(p_gov text)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select coalesce(jsonb_agg(mk.product_card(p, m) order by x.n desc, p.sold desc), '[]') from (
    select (it->>'product_id')::uuid pid, count(*) n
      from mk.orders o, jsonb_array_elements(o.items) it
     where o.governorate = p_gov and o.created_at > now() - interval '60 days' and o.status not in ('rejected', 'cancelled')
     group by 1 order by 2 desc limit 12) x
  join mk.products p on p.id = x.pid and p.active join mk.merchants m on m.id = p.merchant_id
  where mk.in_market(m)
$function$;

create or replace function public.mk_sites_index()
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('slug', m.slug, 'name', m.name, 'description', coalesce(m.site->>'subtitle', m.description, ''),
      'logo', m.logo_path, 'cover', m.cover_path, 'governorate', m.governorate, 'updated_at', m.updated_at, 'verified', m.verification = 'approved',
      'products', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'image', p.images[1], 'description', left(coalesce(p.description, ''), 200)) order by p.sold desc nulls last, p.created_at desc), '[]')
                     from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active and not coalesce(q.admin_hidden, false)
                                                       order by q.sold desc nulls last, q.created_at desc limit 50)),
      'collections', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name)), '[]') from mk.collections c where c.merchant_id = m.id and c.active))
    order by m.slug), '[]')
  from mk.merchants m where m.slug is not null and mk.in_market(m)
$function$;

-- ---------------------------------------------------------------- messages de stock sans chiffre
do $$
declare d text;
begin
  d := pg_get_functiondef('public.mk_place_order'::regproc);
  if position('(reste %).'', p.name, p.stock' in d) = 0 then raise exception 'mk_place_order : motif stock introuvable'; end if;
  d := replace(d, 'raise exception ''Stock insuffisant pour « % » (reste %).'', p.name, p.stock;',
                  'raise exception ''Quantité non disponible pour « % ». Essayez une quantité plus petite.'', p.name;');
  execute d;

  d := pg_get_functiondef('mk.trg_orders_variant_check'::regproc);
  if position('il en reste %.''' in d) = 0 then raise exception 'trg_orders_variant_check : motif stock introuvable'; end if;
  d := replace(d, 'raise exception ''Stock insuffisant pour « % (%) » : il en reste %.'', it->>''name'', it->>''variant'', s;',
                  'raise exception ''Quantité non disponible pour « % (%) ». Essayez une quantité plus petite.'', it->>''name'', it->>''variant'';');
  execute d;
end $$;

-- ---------------------------------------------------------------- 6. protection contre les commandes de concurrents
create or replace function mk.orders_before_insert()
 returns trigger language plpgsql security definer set search_path to 'mk', 'public'
as $function$
declare n int; lim int := mk.setting_num('protection', 'refusal_limit', 3); win int := mk.setting_num('protection', 'window_days', 90);
        m mk.merchants; rate numeric;
begin
  select count(*) into n from mk.refusals r
   where r.status = 'counted' and r.created_at > now() - make_interval(days => win)
     and (r.client_id = new.client_id or (new.phone8 is not null and r.phone8 = new.phone8));
  if n >= lim then
    raise exception 'Commandes suspendues : % colis refusés récemment. Vous pouvez faire un recours depuis Profil > Ma fiabilité.', n;
  end if;

  -- Colis refusés dans plusieurs boutiques différentes en peu de temps (commandes de concurrents).
  select count(distinct o.merchant_id) into n from mk.refusals r join mk.orders o on o.id = r.order_id
   where r.status = 'counted' and r.created_at > now() - interval '30 days'
     and (r.client_id = new.client_id or (new.phone8 is not null and r.phone8 = new.phone8));
  if n >= mk.setting_num('protection', 'multi_shop_refusals', 2) then
    raise exception 'Commandes suspendues : colis refusés dans % boutiques ce mois-ci. Vous pouvez faire un recours depuis Profil > Ma fiabilité.', n;
  end if;

  -- Boutique qui a bloqué ce client.
  if exists (select 1 from mk.merchant_blocks b where b.merchant_id = new.merchant_id
              and (b.client_id = new.client_id or (new.phone8 is not null and b.phone8 = new.phone8))) then
    raise exception 'Cette boutique ne peut pas accepter votre commande.';
  end if;

  -- Trop de commandes en attente en même temps.
  select count(*) into n from mk.orders o
   where o.status = 'pending_merchant'
     and (o.client_id = new.client_id or (new.phone8 is not null and o.phone8 = new.phone8));
  if n >= mk.setting_num('protection', 'pending_limit', 5) then
    raise exception 'Vous avez déjà % commandes en attente. Attendez qu''elles soient confirmées avant d''en passer une autre.', n;
  end if;

  select * into m from mk.merchants where id = new.merchant_id;
  rate := case when m.subscribed_until >= current_date then mk.setting_num('fees', 'commission_subscribed', 0)
               else mk.setting_num('fees', 'commission_free', 5) end;
  new.commission := round(greatest(new.subtotal - coalesce(new.discount, 0), 0) * rate / 100, 3);
  return new;
end $function$;

-- ---------------------------------------------------------------- RPC commerçant
create or replace function public.mk_merchant_blocks()
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'phone8', b.phone8, 'note', b.note, 'created_at', b.created_at,
           'name', (select o.customer_name from mk.orders o where o.merchant_id = b.merchant_id
                     and (o.client_id = b.client_id or o.phone8 = b.phone8) order by o.created_at desc limit 1))
           order by b.created_at desc), '[]')
    from mk.merchant_blocks b where b.merchant_id = mk.my_merchant()
$function$;

create or replace function public.mk_merchant_block(p_order uuid default null, p_phone text default null, p_note text default null)
 returns jsonb language plpgsql security definer set search_path to 'mk', 'public'
as $function$
declare mid uuid := mk.my_merchant(); ph text; cid uuid;
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  if p_order is not null then
    select o.phone8, o.client_id into ph, cid from mk.orders o where o.id = p_order and o.merchant_id = mid;
    if not found then raise exception 'Commande introuvable.'; end if;
  else
    ph := right(regexp_replace(coalesce(p_phone, ''), '\D', '', 'g'), 8);
    if char_length(ph) <> 8 then raise exception 'Numéro invalide (8 chiffres).'; end if;
  end if;
  if ph is null and cid is null then raise exception 'Client introuvable.'; end if;
  if not exists (select 1 from mk.merchant_blocks b where b.merchant_id = mid and ((ph is not null and b.phone8 = ph) or (cid is not null and b.client_id = cid))) then
    insert into mk.merchant_blocks (merchant_id, phone8, client_id, note) values (mid, ph, cid, nullif(left(btrim(coalesce(p_note, '')), 200), ''));
  end if;
  return public.mk_merchant_blocks();
end $function$;

create or replace function public.mk_merchant_unblock(p_id uuid)
 returns jsonb language plpgsql security definer set search_path to 'mk', 'public'
as $function$
declare mid uuid := mk.my_merchant();
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  delete from mk.merchant_blocks where id = p_id and merchant_id = mid;
  return public.mk_merchant_blocks();
end $function$;

create or replace function public.mk_merchant_privacy(p_hidden boolean default null)
 returns jsonb language plpgsql security definer set search_path to 'mk', 'public'
as $function$
declare mid uuid := mk.my_merchant(); h boolean;
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  if p_hidden is not null then update mk.merchants set market_hidden = p_hidden, updated_at = now() where id = mid; end if;
  select market_hidden into h from mk.merchants where id = mid;
  return jsonb_build_object('market_hidden', h);
end $function$;

revoke execute on function public.mk_merchant_blocks(), public.mk_merchant_block(uuid, text, text), public.mk_merchant_unblock(uuid), public.mk_merchant_privacy(boolean) from public, anon;
grant execute on function public.mk_merchant_blocks(), public.mk_merchant_block(uuid, text, text), public.mk_merchant_unblock(uuid), public.mk_merchant_privacy(boolean) to authenticated, service_role;
