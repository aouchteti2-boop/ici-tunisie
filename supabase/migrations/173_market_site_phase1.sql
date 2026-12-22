-- Phase 1 : boutique indépendante.
-- Collections propres à chaque boutique, pages produit et collection du site, Pixel Meta/TikTok,
-- statistiques de visites du site, index public des sites (pages pour Google et plan du site).

-- Collections -----------------------------------------------------------------------------------
create table if not exists mk.collections (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  name text not null check (char_length(name) between 2 and 60),
  description text,
  image text,
  sort int not null default 0,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists mk_collections_merchant on mk.collections (merchant_id, sort);
create table if not exists mk.collection_products (
  collection_id uuid not null references mk.collections(id) on delete cascade,
  product_id uuid not null references mk.products(id) on delete cascade,
  sort int not null default 0,
  primary key (collection_id, product_id)
);
create index if not exists mk_collection_products_product on mk.collection_products (product_id);
alter table mk.collections enable row level security;
alter table mk.collection_products enable row level security;
revoke all on mk.collections, mk.collection_products from anon, authenticated;

create or replace function public.mk_merchant_collections() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid;
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'description', c.description, 'image', c.image,
      'sort', c.sort, 'active', c.active,
      'products', coalesce((select jsonb_agg(cp.product_id order by cp.sort, cp.product_id) from mk.collection_products cp where cp.collection_id = c.id), '[]'))
      order by c.sort, c.created_at) from mk.collections c where c.merchant_id = m), '[]');
end $$;

create or replace function public.mk_collection_save(p_id uuid, p_name text, p_description text, p_image text, p_sort int, p_active boolean, p_products uuid[])
returns uuid language plpgsql security definer set search_path = mk, public as $$
declare m uuid; cid uuid; i int := 0; pid uuid;
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 then raise exception 'Donnez un nom à la collection.'; end if;
  if p_image is not null and p_image not like auth.uid()::text || '/%' then raise exception 'Photo invalide.'; end if;
  if exists (select 1 from unnest(coalesce(p_products, '{}')) x where not exists (select 1 from mk.products p where p.id = x and p.merchant_id = m)) then
    raise exception 'Produit introuvable dans votre boutique.';
  end if;
  if p_id is null then
    if (select count(*) from mk.collections where merchant_id = m) >= 50 then raise exception 'Maximum 50 collections.'; end if;
    insert into mk.collections (merchant_id, name, description, image, sort, active)
    values (m, left(btrim(p_name), 60), left(btrim(coalesce(p_description, '')), 400), p_image, coalesce(p_sort, 0), coalesce(p_active, true)) returning id into cid;
  else
    update mk.collections set name = left(btrim(p_name), 60), description = left(btrim(coalesce(p_description, '')), 400), image = p_image,
           sort = coalesce(p_sort, sort), active = coalesce(p_active, active), updated_at = now()
     where id = p_id and merchant_id = m returning id into cid;
    if cid is null then raise exception 'Collection introuvable.'; end if;
  end if;
  delete from mk.collection_products where collection_id = cid;
  foreach pid in array coalesce(p_products, '{}') loop
    i := i + 1;
    insert into mk.collection_products (collection_id, product_id, sort) values (cid, pid, i) on conflict do nothing;
  end loop;
  return cid;
end $$;

create or replace function public.mk_collection_delete(p_id uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare m uuid;
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  delete from mk.collections where id = p_id and merchant_id = m;
  if not found then raise exception 'Collection introuvable.'; end if;
end $$;

revoke all on function public.mk_merchant_collections(), public.mk_collection_save(uuid, text, text, text, int, boolean, uuid[]), public.mk_collection_delete(uuid) from public, anon;
grant execute on function public.mk_merchant_collections(), public.mk_collection_save(uuid, text, text, text, int, boolean, uuid[]), public.mk_collection_delete(uuid) to authenticated;

-- Journal : les collections aussi
create or replace function mk.trg_merchant_log() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare keys text[]; o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end; n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
        d jsonb; mid uuid; owner uuid; who uuid := auth.uid(); src text;
begin
  keys := case tg_table_name
    when 'products' then array['name', 'description', 'price', 'old_price', 'stock', 'active', 'images', 'variants', 'specs', 'category_id', 'admin_hidden', 'condition', 'defects', 'size_guide']
    when 'merchants' then array['name', 'description', 'phone', 'email', 'address', 'governorate', 'policies', 'socials', 'site', 'slug', 'logo_path', 'cover_path', 'preferred_company', 'closed_until', 'status']
    when 'promo_codes' then array['code', 'kind', 'value', 'min_subtotal', 'max_uses', 'ends_at', 'active', 'first_order_only']
    when 'flash_offers' then array['product_id', 'flash_price', 'qty', 'starts_at', 'ends_at', 'active']
    when 'collections' then array['name', 'description', 'image', 'sort', 'active'] end;
  mid := case when tg_table_name = 'merchants' then coalesce(n->>'id', o->>'id') else coalesce(n->>'merchant_id', o->>'merchant_id') end::uuid;
  if mid is null then return null; end if;
  if tg_op = 'UPDATE' then
    d := mk.jdiff(o, n, keys);
    if d->'after' = '{}'::jsonb then return null; end if;
  elsif tg_op = 'INSERT' then
    d := jsonb_build_object('before', null, 'after', (select jsonb_object_agg(k, n->k) from unnest(keys) k where n ? k));
  else
    d := jsonb_build_object('before', (select jsonb_object_agg(k, o->k) from unnest(keys) k where o ? k), 'after', null);
  end if;
  select owner_id into owner from mk.merchants where id = mid;
  src := coalesce(nullif(current_setting('lena.source', true), ''),
    case when who is null then 'systeme' when who = owner then 'commercant'
         when mk.is_admin() or exists (select 1 from mk.staff s where s.user_id = who) then 'equipe_lena' else 'autre' end);
  if tg_table_name = 'products' and tg_op = 'UPDATE' and src in ('autre', 'systeme') and (d->'after') - 'stock' - 'active' = '{}'::jsonb then
    return null;
  end if;
  insert into mk.merchant_actions_log (merchant_id, actor, source, action, target, target_id, before, after)
  values (mid, who, src, lower(tg_op), tg_table_name, coalesce(n->>'id', o->>'id'), d->'before', d->'after');
  return null;
end $$;
drop trigger if exists mk_collections_log on mk.collections;
create trigger mk_collections_log after insert or update or delete on mk.collections for each row execute function mk.trg_merchant_log();

-- Réglages du site : Pixel Meta et TikTok en plus ---------------------------------------------
create or replace function public.mk_merchant_site_save(p_slug text, p_site jsonb) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; s text := lower(btrim(coalesce(p_slug, ''))); clean jsonb := '{}'; k text;
        txt constant text[] := array['template', 'color', 'accent', 'font', 'title', 'subtitle', 'announce', 'about', 'featured', 'whatsapp', 'button', 'pixel_meta', 'pixel_tiktok'];
        flags constant text[] := array['show_reviews', 'show_trust', 'show_socials', 'show_search', 'show_categories', 'show_whatsapp', 'show_collections'];
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1 for update;
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  if s !~ '^[a-z0-9]([a-z0-9-]{1,38})[a-z0-9]$' then
    raise exception 'Nom du site invalide : 3 à 40 caractères, lettres sans accents, chiffres et tirets.';
  end if;
  if s = any (array['admin', 'api', 'lena', 'app', 'www', 'b', 'p', 's', 'o', 'shop', 'store', 'help', 'aide', 'support', 'login', 'test', 'exemple', 'thumbs', 'demo', 'sitemap']) then
    raise exception 'Ce nom est réservé, choisissez-en un autre.';
  end if;
  if exists (select 1 from mk.merchants x where lower(x.slug) = s and x.id <> m.id) then
    raise exception 'Ce nom est déjà pris, choisissez-en un autre.';
  end if;
  foreach k in array txt loop
    if jsonb_typeof(p_site->k) = 'string' and btrim(p_site->>k) <> '' then
      clean := clean || jsonb_build_object(k, left(btrim(p_site->>k), case when k = 'about' then 800 else 160 end));
    end if;
  end loop;
  foreach k in array flags loop
    if jsonb_typeof(p_site->k) = 'boolean' then clean := clean || jsonb_build_object(k, (p_site->>k)::boolean); end if;
  end loop;
  if clean ? 'color' and clean->>'color' !~ '^#[0-9a-fA-F]{6}$' then clean := clean - 'color'; end if;
  if clean ? 'accent' and clean->>'accent' !~ '^#[0-9a-fA-F]{6}$' then clean := clean - 'accent'; end if;
  if clean ? 'pixel_meta' and clean->>'pixel_meta' !~ '^[0-9]{6,20}$' then raise exception 'Identifiant Pixel Meta invalide (chiffres seulement).'; end if;
  if clean ? 'pixel_tiktok' and clean->>'pixel_tiktok' !~ '^[A-Z0-9]{10,30}$' then raise exception 'Identifiant Pixel TikTok invalide (lettres majuscules et chiffres).'; end if;
  if clean ? 'featured' and not exists (select 1 from mk.products p where p.id::text = clean->>'featured' and p.merchant_id = m.id) then
    clean := clean - 'featured';
  end if;
  update mk.merchants set slug = s, site = clean, updated_at = now() where id = m.id;
  return jsonb_build_object('slug', s, 'site', clean);
end $$;

-- Site public : collections en plus, produit seul pour la page produit --------------------------
create or replace function public.mk_site(p_slug text) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select mk.merchant_card(m) || jsonb_build_object('slug', m.slug, 'site', m.site, 'terms', mk.terms_for(m),
    'products_total', (select count(*) from mk.products p where p.merchant_id = m.id and p.active and not coalesce(p.admin_hidden, false)),
    'products', (select coalesce(jsonb_agg(mk.site_product(p) order by (p.id::text = m.site->>'featured') desc, p.sold desc nulls last, p.created_at desc, p.id), '[]')
       from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active and not coalesce(q.admin_hidden, false)
             order by (q.id::text = m.site->>'featured') desc, q.sold desc nulls last, q.created_at desc, q.id limit 120)),
    'collections', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name, 'description', c.description, 'image', c.image,
        'products', (select coalesce(jsonb_agg(cp.product_id order by cp.sort), '[]') from mk.collection_products cp
                       join mk.products p on p.id = cp.product_id and p.active and not coalesce(p.admin_hidden, false) where cp.collection_id = c.id))
        order by c.sort, c.created_at), '[]') from mk.collections c where c.merchant_id = m.id and c.active))
  from mk.merchants m
  where lower(m.slug) = lower(btrim(p_slug)) and mk.site_visible(m)
$$;

create or replace function public.mk_site_product(p_slug text, p_id uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select mk.site_product(p) || jsonb_build_object('images', to_jsonb(coalesce(p.images, '{}')), 'description', coalesce(p.description, ''), 'specs', p.specs,
           'size_guide', p.size_guide)
  from mk.merchants m join mk.products p on p.merchant_id = m.id
  where lower(m.slug) = lower(btrim(p_slug)) and mk.site_visible(m) and p.id = p_id and p.active and not coalesce(p.admin_hidden, false)
$$;
grant execute on function public.mk_site(text), public.mk_site_product(text, uuid) to anon, authenticated;

-- Statistiques du site ------------------------------------------------------------------------
create table if not exists mk.site_stats (
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  day date not null,
  visits int not null default 0,
  product_views int not null default 0,
  order_clicks int not null default 0,
  primary key (merchant_id, day)
);
alter table mk.site_stats enable row level security;
revoke all on mk.site_stats from anon, authenticated;

create or replace function public.mk_site_track(p_slug text, p_kind text) returns void language plpgsql security definer set search_path = mk, public as $$
declare m uuid; d date := (now() at time zone 'Africa/Tunis')::date;
begin
  if p_kind not in ('visit', 'product', 'order') then return; end if;
  select id into m from mk.merchants where lower(slug) = lower(btrim(p_slug)) and slug is not null;
  if m is null then return; end if;
  insert into mk.site_stats (merchant_id, day, visits, product_views, order_clicks)
  values (m, d, (p_kind = 'visit')::int, (p_kind = 'product')::int, (p_kind = 'order')::int)
  on conflict (merchant_id, day) do update set
    visits = mk.site_stats.visits + (p_kind = 'visit')::int,
    product_views = mk.site_stats.product_views + (p_kind = 'product')::int,
    order_clicks = mk.site_stats.order_clicks + (p_kind = 'order')::int;
end $$;
grant execute on function public.mk_site_track(text, text) to anon, authenticated;

create or replace function public.mk_merchant_site_stats(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid; n int := least(greatest(coalesce(p_days, 30), 7), 90); since date := (now() at time zone 'Africa/Tunis')::date - n + 1;
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  return jsonb_build_object('days', n,
    'visits', (select coalesce(sum(visits), 0) from mk.site_stats where merchant_id = m and day >= since),
    'product_views', (select coalesce(sum(product_views), 0) from mk.site_stats where merchant_id = m and day >= since),
    'order_clicks', (select coalesce(sum(order_clicks), 0) from mk.site_stats where merchant_id = m and day >= since),
    'orders', (select count(*) from mk.orders where merchant_id = m and created_at >= since),
    'series', coalesce((select jsonb_agg(jsonb_build_object('day', g::date, 'visits', coalesce(s.visits, 0), 'order_clicks', coalesce(s.order_clicks, 0)) order by g)
                 from generate_series(since, since + n - 1, interval '1 day') g left join mk.site_stats s on s.merchant_id = m and s.day = g::date), '[]'));
end $$;
revoke all on function public.mk_merchant_site_stats(int) from public, anon;
grant execute on function public.mk_merchant_site_stats(int) to authenticated;

-- Index public des sites (pages pour Google, plan du site) ------------------------------------
create or replace function public.mk_sites_index() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('slug', m.slug, 'name', m.name, 'description', coalesce(m.site->>'subtitle', m.description, ''),
      'logo', m.logo_path, 'cover', m.cover_path, 'governorate', m.governorate, 'updated_at', m.updated_at, 'verified', m.verification = 'approved',
      'products', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'image', p.images[1], 'description', left(coalesce(p.description, ''), 200)) order by p.sold desc nulls last, p.created_at desc), '[]')
                     from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active and not coalesce(q.admin_hidden, false)
                                                       order by q.sold desc nulls last, q.created_at desc limit 50)),
      'collections', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name)), '[]') from mk.collections c where c.merchant_id = m.id and c.active))
    order by m.slug), '[]')
  from mk.merchants m where m.slug is not null and mk.merchant_public(m)
$$;
grant execute on function public.mk_sites_index() to anon, authenticated;
