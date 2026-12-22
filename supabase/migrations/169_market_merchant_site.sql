-- Site web de chaque commerçant : lien court /b/<nom>, modèle choisi parmi 14, couleurs et textes réglables.
-- Le site est une page légère (chargement rapide pour la publicité) ; la commande se fait dans LENA (accord de vente, protection).

alter table mk.merchants add column if not exists slug text;
alter table mk.merchants add column if not exists site jsonb not null default '{}';
create unique index if not exists mk_merchants_slug on mk.merchants (lower(slug)) where slug is not null;

-- Nom court proposé à partir du nom de la boutique
create or replace function mk.slugify(p text) returns text language sql immutable as $$
  select left(trim(both '-' from regexp_replace(lower(translate(coalesce(p, ''),
    'àâäáãéèêëíìîïóòôöõúùûüçñÀÂÄÁÃÉÈÊËÍÌÎÏÓÒÔÖÕÚÙÛÜÇÑ', 'aaaaaeeeeiiiiooooouuuucnaaaaaeeeeiiiiooooouuuucn')), '[^a-z0-9]+', '-', 'g')), 40)
$$;

-- Lecture publique du site (visiteur sans compte)
create or replace function public.mk_site(p_slug text) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select mk.merchant_card(m) || jsonb_build_object('slug', m.slug, 'site', m.site, 'terms', mk.terms_for(m),
    'products', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price,
        'images', to_jsonb(coalesce(p.images, '{}')), 'description', left(coalesce(p.description, ''), 600), 'stock', p.stock,
        'sold', p.sold, 'category_id', p.category_id, 'category', c.name_fr, 'category_ar', c.name_ar, 'variants', p.variants, 'condition', p.condition)
        order by (p.id::text = m.site->>'featured') desc, p.sold desc nulls last, p.created_at desc), '[]')
       from mk.products p left join mk.categories c on c.id = p.category_id
      where p.merchant_id = m.id and p.active and not coalesce(p.admin_hidden, false)))
  from mk.merchants m
  where lower(m.slug) = lower(btrim(p_slug)) and m.slug is not null
    and (mk.merchant_public(m) or m.is_demo or m.owner_id = auth.uid() or mk.is_admin())
$$;
grant execute on function public.mk_site(text) to anon, authenticated;

-- Le commerçant lit ses réglages (nom court proposé s'il n'en a pas)
create or replace function public.mk_merchant_site() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  return jsonb_build_object('slug', coalesce(m.slug, mk.slugify(m.name)), 'saved', m.slug is not null, 'site', m.site,
    'products', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name) order by p.created_at desc), '[]')
                   from mk.products p where p.merchant_id = m.id and p.active));
end $$;

-- Enregistrement : nom court vérifié, réglages filtrés (seulement les clés connues, textes limités)
create or replace function public.mk_merchant_site_save(p_slug text, p_site jsonb) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; s text := lower(btrim(coalesce(p_slug, ''))); clean jsonb := '{}'; k text;
        txt constant text[] := array['template', 'color', 'accent', 'font', 'title', 'subtitle', 'announce', 'about', 'featured', 'whatsapp', 'button'];
        flags constant text[] := array['show_reviews', 'show_trust', 'show_socials', 'show_search', 'show_categories', 'show_whatsapp'];
begin
  select * into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1 for update;
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  if s !~ '^[a-z0-9]([a-z0-9-]{1,38})[a-z0-9]$' then
    raise exception 'Nom du site invalide : 3 à 40 caractères, lettres sans accents, chiffres et tirets.';
  end if;
  if s = any (array['admin', 'api', 'lena', 'app', 'www', 'b', 'p', 's', 'o', 'shop', 'store', 'help', 'aide', 'support', 'login', 'test']) then
    raise exception 'Ce nom est réservé, choisissez-en un autre.';
  end if;
  if exists (select 1 from mk.merchants x where lower(x.slug) = s and x.id <> m.id) then
    raise exception 'Ce nom est déjà pris, choisissez-en un autre.';
  end if;
  foreach k in array txt loop
    if jsonb_typeof(p_site->k) = 'string' then clean := clean || jsonb_build_object(k, left(btrim(p_site->>k), case when k = 'about' then 800 else 160 end)); end if;
  end loop;
  foreach k in array flags loop
    if jsonb_typeof(p_site->k) = 'boolean' then clean := clean || jsonb_build_object(k, (p_site->>k)::boolean); end if;
  end loop;
  if clean ? 'color' and clean->>'color' !~ '^#[0-9a-fA-F]{6}$' then clean := clean - 'color'; end if;
  if clean ? 'accent' and clean->>'accent' !~ '^#[0-9a-fA-F]{6}$' then clean := clean - 'accent'; end if;
  if clean ? 'featured' and not exists (select 1 from mk.products p where p.id::text = clean->>'featured' and p.merchant_id = m.id) then
    clean := clean - 'featured';
  end if;
  update mk.merchants set slug = s, site = clean, updated_at = now() where id = m.id;
  return jsonb_build_object('slug', s, 'site', clean);
end $$;

revoke all on function public.mk_merchant_site(), public.mk_merchant_site_save(text, jsonb) from public, anon;
grant execute on function public.mk_merchant_site(), public.mk_merchant_site_save(text, jsonb) to authenticated;
