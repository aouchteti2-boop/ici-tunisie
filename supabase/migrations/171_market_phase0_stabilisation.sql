-- Phase 0 : stabilisation avant les nouvelles fonctions.
-- 1) Journal des modifications faites dans une boutique (qui, quand, avant, après, origine).
-- 2) Autotest serveur : voir 172 (table selftest_runs créée ici).
-- 3) Droit visiteur retiré sur une fonction d'administration.
-- 4) Pagination des produits d'une boutique (app et site /b/).

-- 1) Journal des modifications -------------------------------------------------------------
create table if not exists mk.merchant_actions_log (
  id bigserial primary key,
  merchant_id uuid not null,
  actor uuid,
  source text not null,
  action text not null,
  target text not null,
  target_id text,
  before jsonb,
  after jsonb,
  created_at timestamptz not null default now()
);
create index if not exists mk_mal_merchant on mk.merchant_actions_log (merchant_id, id desc);
alter table mk.merchant_actions_log enable row level security;
revoke all on mk.merchant_actions_log from anon, authenticated;

-- Garde seulement les champs suivis qui ont changé
create or replace function mk.jdiff(o jsonb, n jsonb, keys text[]) returns jsonb language sql immutable as $$
  select jsonb_build_object(
    'before', coalesce((select jsonb_object_agg(k, o->k) from unnest(keys) k where (o->k) is distinct from (n->k)), '{}'),
    'after', coalesce((select jsonb_object_agg(k, n->k) from unnest(keys) k where (o->k) is distinct from (n->k)), '{}'))
$$;

create or replace function mk.trg_merchant_log() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare keys text[]; o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end; n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
        d jsonb; mid uuid; owner uuid; who uuid := auth.uid(); src text;
begin
  keys := case tg_table_name
    when 'products' then array['name', 'description', 'price', 'old_price', 'stock', 'active', 'images', 'variants', 'specs', 'category_id', 'admin_hidden', 'condition', 'defects', 'size_guide']
    when 'merchants' then array['name', 'description', 'phone', 'email', 'address', 'governorate', 'policies', 'socials', 'site', 'slug', 'logo_path', 'cover_path', 'preferred_company', 'closed_until', 'status']
    when 'promo_codes' then array['code', 'kind', 'value', 'min_subtotal', 'max_uses', 'ends_at', 'active', 'first_order_only']
    when 'flash_offers' then array['product_id', 'flash_price', 'qty', 'starts_at', 'ends_at', 'active'] end;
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
  -- Les baisses de stock dues aux ventes ne remplissent pas le journal
  if tg_table_name = 'products' and tg_op = 'UPDATE' and src in ('autre', 'systeme') and (d->'after') - 'stock' - 'active' = '{}'::jsonb then
    return null;
  end if;
  insert into mk.merchant_actions_log (merchant_id, actor, source, action, target, target_id, before, after)
  values (mid, who, src, lower(tg_op), tg_table_name, coalesce(n->>'id', o->>'id'), d->'before', d->'after');
  return null;
end $$;

do $$ declare t text;
begin
  foreach t in array array['products', 'merchants', 'promo_codes', 'flash_offers'] loop
    execute format('drop trigger if exists mk_%s_log on mk.%I', t, t);
    execute format('create trigger mk_%s_log after insert or update or delete on mk.%I for each row execute function mk.trg_merchant_log()', t, t);
  end loop;
end $$;

-- Lecture : le commerçant voit le journal de sa boutique, l'administration celui de toutes
create or replace function public.mk_merchant_actions(p_before bigint default null, p_limit int default 50) returns jsonb
language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid;
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  return coalesce((select jsonb_agg(to_jsonb(l) - 'merchant_id' order by l.id desc) from (
    select * from mk.merchant_actions_log where merchant_id = m and (p_before is null or id < p_before)
    order by id desc limit least(greatest(coalesce(p_limit, 50), 1), 200)) l), '[]');
end $$;

create or replace function public.mk_admin_merchant_actions(p_merchant uuid, p_before bigint default null, p_limit int default 50) returns jsonb
language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return coalesce((select jsonb_agg(to_jsonb(l) order by l.id desc) from (
    select * from mk.merchant_actions_log where merchant_id = p_merchant and (p_before is null or id < p_before)
    order by id desc limit least(greatest(coalesce(p_limit, 50), 1), 200)) l), '[]');
end $$;

revoke all on function public.mk_merchant_actions(bigint, int), public.mk_admin_merchant_actions(uuid, bigint, int) from public, anon;
grant execute on function public.mk_merchant_actions(bigint, int), public.mk_admin_merchant_actions(uuid, bigint, int) to authenticated;

-- Conservation : 1 an
select cron.unschedule('lena-mk-actions-retention') where exists (select 1 from cron.job where jobname = 'lena-mk-actions-retention');
select cron.schedule('lena-mk-actions-retention', '37 4 1 * *', $c$delete from mk.merchant_actions_log where created_at < now() - interval '365 days'$c$);

-- 3) Droit visiteur retiré ------------------------------------------------------------------
revoke execute on function public.mk_admin_uncovered(text[]) from anon, public;
grant execute on function public.mk_admin_uncovered(text[]) to authenticated;

-- 4) Pagination -------------------------------------------------------------------------------
-- App : la boutique renvoie les 60 premiers produits + le total ; la suite par mk_store_products
create or replace function public.mk_store(p_id uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select mk.merchant_card(m) || jsonb_build_object('terms', mk.terms_for(m),
    'products_total', (select count(*) from mk.products p where p.merchant_id = m.id and p.active),
    'products', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.created_at desc, p.id), '[]')
                   from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active order by q.created_at desc, q.id limit 60)))
    from mk.merchants m where m.id = p_id and (mk.merchant_public(m) or m.owner_id = auth.uid() or mk.is_admin())
$$;

create or replace function public.mk_store_products(p_id uuid, p_offset int default 0, p_limit int default 60) returns jsonb
language sql stable security definer set search_path = mk, public as $$
  select coalesce((select jsonb_agg(mk.product_card(p, m) order by p.created_at desc, p.id)
    from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active order by q.created_at desc, q.id
          offset greatest(coalesce(p_offset, 0), 0) limit least(greatest(coalesce(p_limit, 60), 1), 100))), '[]')
  from mk.merchants m where m.id = p_id and (mk.merchant_public(m) or m.owner_id = auth.uid() or mk.is_admin())
$$;
grant execute on function public.mk_store_products(uuid, int, int) to anon, authenticated;

-- Site /b/ : 120 premiers produits + total ; la suite par mk_site_products
create or replace function mk.site_product(p mk.products) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price,
    'images', to_jsonb(coalesce(p.images, '{}')), 'description', left(coalesce(p.description, ''), 600), 'stock', p.stock,
    'sold', p.sold, 'category_id', p.category_id, 'category', c.name_fr, 'category_ar', c.name_ar, 'variants', p.variants, 'condition', p.condition)
  from (select 1) z left join mk.categories c on c.id = p.category_id
$$;

create or replace function mk.site_visible(m mk.merchants) returns boolean language sql stable security definer set search_path = mk, public as $$
  select m.slug is not null and (mk.merchant_public(m) or m.is_demo or m.owner_id = auth.uid() or mk.is_admin())
$$;

create or replace function public.mk_site(p_slug text) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select mk.merchant_card(m) || jsonb_build_object('slug', m.slug, 'site', m.site, 'terms', mk.terms_for(m),
    'products_total', (select count(*) from mk.products p where p.merchant_id = m.id and p.active and not coalesce(p.admin_hidden, false)),
    'products', (select coalesce(jsonb_agg(mk.site_product(p) order by (p.id::text = m.site->>'featured') desc, p.sold desc nulls last, p.created_at desc, p.id), '[]')
       from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active and not coalesce(q.admin_hidden, false)
             order by (q.id::text = m.site->>'featured') desc, q.sold desc nulls last, q.created_at desc, q.id limit 120)))
  from mk.merchants m
  where lower(m.slug) = lower(btrim(p_slug)) and mk.site_visible(m)
$$;

create or replace function public.mk_site_products(p_slug text, p_offset int default 0, p_limit int default 60) returns jsonb
language sql stable security definer set search_path = mk, public as $$
  select coalesce((select jsonb_agg(mk.site_product(p) order by (p.id::text = m.site->>'featured') desc, p.sold desc nulls last, p.created_at desc, p.id)
    from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active and not coalesce(q.admin_hidden, false)
          order by (q.id::text = m.site->>'featured') desc, q.sold desc nulls last, q.created_at desc, q.id
          offset greatest(coalesce(p_offset, 0), 0) limit least(greatest(coalesce(p_limit, 60), 1), 100))), '[]')
  from mk.merchants m where lower(m.slug) = lower(btrim(p_slug)) and mk.site_visible(m)
$$;
grant execute on function public.mk_site(text), public.mk_site_products(text, int, int) to anon, authenticated;
revoke all on function mk.site_product(mk.products), mk.site_visible(mk.merchants) from public, anon, authenticated;

-- 2) Autotest serveur ------------------------------------------------------------------------
create table if not exists mk.selftest_runs (
  id bigserial primary key,
  ran_at timestamptz not null default now(),
  ok boolean not null,
  passed int not null,
  failed int not null,
  results jsonb not null
);
alter table mk.selftest_runs enable row level security;
revoke all on mk.selftest_runs from anon, authenticated;

