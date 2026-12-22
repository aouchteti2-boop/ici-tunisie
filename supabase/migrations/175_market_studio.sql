-- LENA Studio : le site est fait de sections réordonnables ; le commerçant travaille sur un brouillon,
-- le publie quand il est prêt, et peut revenir à une version précédente (30 dernières gardées).

alter table mk.merchants add column if not exists site_draft jsonb;
create table if not exists mk.site_versions (
  id bigserial primary key,
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  site jsonb not null,
  slug text,
  created_at timestamptz not null default now(),
  created_by uuid
);
create index if not exists mk_site_versions_merchant on mk.site_versions (merchant_id, id desc);
alter table mk.site_versions enable row level security;
revoke all on mk.site_versions from anon, authenticated;

-- Nettoyage commun des réglages (clés connues, textes limités, sections vérifiées)
create or replace function mk.site_clean(p_site jsonb, p_merchant uuid, p_owner uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare clean jsonb := '{}'; k text; s jsonb; secs jsonb := '[]'; d jsonb; dk text; items jsonb; it jsonb;
        txt constant text[] := array['template', 'color', 'accent', 'font', 'title', 'subtitle', 'announce', 'about', 'featured', 'whatsapp', 'button', 'pixel_meta', 'pixel_tiktok'];
        flags constant text[] := array['show_reviews', 'show_trust', 'show_socials', 'show_search', 'show_categories', 'show_whatsapp', 'show_collections'];
        types constant text[] := array['hero', 'trust', 'collections', 'products', 'featured', 'text', 'faq', 'banner', 'countdown', 'video', 'about'];
        dkeys constant text[] := array['title', 'body', 'image', 'link', 'button', 'ends_at', 'url', 'product', 'collection', 'limit', 'align'];
begin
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
  if clean ? 'featured' and not exists (select 1 from mk.products p where p.id::text = clean->>'featured' and p.merchant_id = p_merchant) then
    clean := clean - 'featured';
  end if;
  -- Sections du Studio
  if jsonb_typeof(p_site->'sections') = 'array' then
    if jsonb_array_length(p_site->'sections') > 25 then raise exception 'Maximum 25 sections.'; end if;
    for s in select * from jsonb_array_elements(p_site->'sections') loop
      if jsonb_typeof(s) <> 'object' or not ((s->>'type') = any (types)) then continue; end if;
      d := '{}';
      foreach dk in array dkeys loop
        if jsonb_typeof(s->'data'->dk) in ('string', 'number') and btrim(s->'data'->>dk) <> '' then
          d := d || jsonb_build_object(dk, left(btrim(s->'data'->>dk), case when dk = 'body' then 1500 else 200 end));
        end if;
      end loop;
      if d ? 'image' and d->>'image' not like p_owner::text || '/%' then d := d - 'image'; end if;
      if d ? 'url' and d->>'url' !~ '^https://(www\.)?(youtube\.com|youtu\.be|m\.youtube\.com)/' then d := d - 'url'; end if;
      if d ? 'link' and d->>'link' !~ '^(https://|/b/)' then d := d - 'link'; end if;
      if d ? 'product' and not exists (select 1 from mk.products p where p.id::text = d->>'product' and p.merchant_id = p_merchant) then d := d - 'product'; end if;
      if d ? 'collection' and not exists (select 1 from mk.collections c where c.id::text = d->>'collection' and c.merchant_id = p_merchant) then d := d - 'collection'; end if;
      if d ? 'ends_at' and (d->>'ends_at') !~ '^\d{4}-\d{2}-\d{2}' then d := d - 'ends_at'; end if;
      if s->>'type' = 'faq' and jsonb_typeof(s->'data'->'items') = 'array' then
        items := '[]';
        for it in select * from jsonb_array_elements(s->'data'->'items') limit 12 loop
          if jsonb_typeof(it->'q') = 'string' and btrim(it->>'q') <> '' then
            items := items || jsonb_build_array(jsonb_build_object('q', left(btrim(it->>'q'), 200), 'a', left(btrim(coalesce(it->>'a', '')), 800)));
          end if;
        end loop;
        d := d || jsonb_build_object('items', items);
      end if;
      secs := secs || jsonb_build_array(jsonb_build_object('type', s->>'type', 'on', coalesce((s->>'on')::boolean, true), 'data', d));
    end loop;
    clean := clean || jsonb_build_object('sections', secs);
  end if;
  return clean;
end $$;
revoke all on function mk.site_clean(jsonb, uuid, uuid) from public, anon, authenticated;

create or replace function mk.slug_check(s text, p_merchant uuid) returns void language plpgsql stable security definer set search_path = mk, public as $$
begin
  if s !~ '^[a-z0-9]([a-z0-9-]{1,38})[a-z0-9]$' then
    raise exception 'Nom du site invalide : 3 à 40 caractères, lettres sans accents, chiffres et tirets.';
  end if;
  if s = any (array['admin', 'api', 'lena', 'app', 'www', 'b', 'p', 's', 'o', 'shop', 'store', 'help', 'aide', 'support', 'login', 'test', 'exemple', 'thumbs', 'demo', 'sitemap', 'preview']) then
    raise exception 'Ce nom est réservé, choisissez-en un autre.';
  end if;
  if exists (select 1 from mk.merchants x where lower(x.slug) = s and x.id <> p_merchant) then
    raise exception 'Ce nom est déjà pris, choisissez-en un autre.';
  end if;
end $$;
revoke all on function mk.slug_check(text, uuid) from public, anon, authenticated;

-- Enregistrer et publier tout de suite (compatibilité avec l'éditeur actuel) : garde aussi une version
create or replace function public.mk_merchant_site_save(p_slug text, p_site jsonb) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; s text := lower(btrim(coalesce(p_slug, ''))); clean jsonb;
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1 for update;
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  perform mk.slug_check(s, m.id);
  clean := mk.site_clean(p_site, m.id, m.owner_id);
  update mk.merchants set slug = s, site = clean, site_draft = null, updated_at = now() where id = m.id;
  insert into mk.site_versions (merchant_id, site, slug, created_by) values (m.id, clean, s, auth.uid());
  delete from mk.site_versions where merchant_id = m.id and id not in (select id from mk.site_versions where merchant_id = m.id order by id desc limit 30);
  return jsonb_build_object('slug', s, 'site', clean);
end $$;

-- Brouillon : enregistré sans changer le site en ligne
create or replace function public.mk_merchant_site_draft(p_slug text, p_site jsonb) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; s text := lower(btrim(coalesce(p_slug, ''))); clean jsonb;
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1 for update;
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  perform mk.slug_check(s, m.id);
  clean := mk.site_clean(p_site, m.id, m.owner_id);
  -- Le nom du site est gardé tout de suite (il sert à l'aperçu du brouillon)
  update mk.merchants set slug = coalesce(slug, s), site_draft = clean || jsonb_build_object('_slug', s), updated_at = now() where id = m.id;
  return jsonb_build_object('slug', s, 'draft', clean);
end $$;

create or replace function public.mk_merchant_site_publish() returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; s text; clean jsonb;
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1 for update;
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  if m.site_draft is null then raise exception 'Aucun brouillon à publier.'; end if;
  s := coalesce(m.site_draft->>'_slug', m.slug);
  perform mk.slug_check(s, m.id);
  clean := m.site_draft - '_slug';
  update mk.merchants set slug = s, site = clean, site_draft = null, updated_at = now() where id = m.id;
  insert into mk.site_versions (merchant_id, site, slug, created_by) values (m.id, clean, s, auth.uid());
  delete from mk.site_versions where merchant_id = m.id and id not in (select id from mk.site_versions where merchant_id = m.id order by id desc limit 30);
  return jsonb_build_object('slug', s, 'site', clean);
end $$;

create or replace function public.mk_merchant_site_discard() returns void language plpgsql security definer set search_path = mk, public as $$
begin
  update mk.merchants set site_draft = null, updated_at = now() where owner_id = auth.uid();
end $$;

create or replace function public.mk_merchant_site_versions() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid;
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'created_at', v.created_at, 'slug', v.slug, 'template', v.site->>'template',
      'sections', jsonb_array_length(coalesce(v.site->'sections', '[]'))) order by v.id desc)
    from mk.site_versions v where v.merchant_id = m), '[]');
end $$;

-- Revenir à une version : elle devient le brouillon (à vérifier puis publier)
create or replace function public.mk_merchant_site_restore(p_version bigint) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m uuid; v mk.site_versions;
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  select * into v from mk.site_versions where id = p_version and merchant_id = m;
  if v.id is null then raise exception 'Version introuvable.'; end if;
  update mk.merchants set site_draft = v.site || jsonb_build_object('_slug', coalesce(v.slug, slug)), updated_at = now() where id = m;
  return v.site;
end $$;

-- Lecture pour l'éditeur : le brouillon s'il existe, sinon le site publié
create or replace function public.mk_merchant_site() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  return jsonb_build_object('slug', coalesce(m.site_draft->>'_slug', m.slug, mk.slugify(m.name)), 'saved', m.slug is not null,
    'published_slug', m.slug, 'site', coalesce(m.site_draft - '_slug', m.site), 'has_draft', m.site_draft is not null,
    'products', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name) order by p.created_at desc), '[]')
                   from mk.products p where p.merchant_id = m.id and p.active),
    'collections', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name) order by c.sort), '[]')
                   from mk.collections c where c.merchant_id = m.id and c.active));
end $$;

-- Aperçu du brouillon (propriétaire seulement)
create or replace function public.mk_site_draft(p_slug text) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m mk.merchants; r jsonb;
begin
  select * into m from mk.merchants where owner_id = auth.uid() and (lower(slug) = lower(btrim(p_slug)) or lower(site_draft->>'_slug') = lower(btrim(p_slug)))
   order by created_at limit 1;
  if m.id is null then return null; end if;
  r := public.mk_site(m.slug);
  if r is null then return null; end if;
  return r || jsonb_build_object('site', coalesce(m.site_draft - '_slug', m.site), 'draft', m.site_draft is not null);
end $$;

revoke all on function public.mk_merchant_site_draft(text, jsonb), public.mk_merchant_site_publish(), public.mk_merchant_site_discard(),
  public.mk_merchant_site_versions(), public.mk_merchant_site_restore(bigint), public.mk_site_draft(text) from public, anon;
grant execute on function public.mk_merchant_site_draft(text, jsonb), public.mk_merchant_site_publish(), public.mk_merchant_site_discard(),
  public.mk_merchant_site_versions(), public.mk_merchant_site_restore(bigint), public.mk_site_draft(text) to authenticated;
