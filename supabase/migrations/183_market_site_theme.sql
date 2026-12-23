-- Réglages avancés des modèles de site (theme) : en-tête, bannière, cartes, boutons, espacements, effets, couleurs, polices.
create or replace function mk.site_clean(p_site jsonb, p_merchant uuid, p_owner uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare clean jsonb := '{}'; k text; s jsonb; secs jsonb := '[]'; d jsonb; dk text; items jsonb; it jsonb; th jsonb := '{}'; tv text; e record;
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
  -- Réglages avancés du modèle (theme) : seulement des valeurs connues
  if jsonb_typeof(p_site->'theme') = 'object' then
    for e in select * from (values
        ('layout', '^(grid2|grid3|masonry|list|compact|magazine|catalog|carousel|alternate)$'),
        ('hero', '^(cover|centered|split|banner|minimal|slider|gradient|none)$'),
        ('hero_h', '^(sm|md|lg|xl)$'), ('hero_align', '^(start|center)$'),
        ('header', '^(classic|center|minimal|color|dark)$'),
        ('card', '^(classic|minimal|overlay|shadow|outline|glass)$'),
        ('ratio', '^(square|portrait|landscape)$'), ('btn', '^(rounded|pill|square|outline)$'),
        ('space', '^(compact|normal|airy)$'), ('shadow', '^(none|soft|strong)$'),
        ('bgfx', '^(none|dots|grid|gradient|waves)$'), ('titles', '^(plain|line|center|badge|caps)$'),
        ('price', '^(plain|tag)$'), ('mode', '^(light|dark)$'),
        ('bg', '^#[0-9a-fA-F]{6}$'), ('surface', '^#[0-9a-fA-F]{6}$'), ('text', '^#[0-9a-fA-F]{6}$'),
        ('hfont', '^[A-Za-z0-9 ]{2,40}$'), ('cols', '^[2-6]$'), ('mcols', '^[12]$'), ('radius', '^([0-9]|[1-3][0-9]|40)$'), ('scale', '^(8[5-9]|9[0-9]|1[01][0-9]|12[0-5])$')
      ) v(key, re) loop
      tv := p_site->'theme'->>e.key;
      if tv is not null and tv ~ e.re then
        th := th || jsonb_build_object(e.key, case when e.key in ('cols', 'mcols', 'radius', 'scale') then to_jsonb(tv::int) else to_jsonb(tv) end);
      end if;
    end loop;
    foreach k in array array['anim', 'marquee', 'quick_add'] loop
      if jsonb_typeof(p_site->'theme'->k) = 'boolean' then th := th || jsonb_build_object(k, (p_site->'theme'->>k)::boolean); end if;
    end loop;
    if th <> '{}' then clean := clean || jsonb_build_object('theme', th); end if;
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
