-- LENA IA (gratuit) : la fonction edge « mk-ai » écrit des propositions avec Gemini (offre gratuite, sans facturation)
-- ou, si la clé manque ou si la limite gratuite est atteinte, avec des modèles de texte intégrés.
-- Rien n'est appliqué sans l'accord du commerçant : chaque proposition attend « Appliquer » ou « Refuser ».
-- Seules des données de la boutique et des produits sont envoyées (jamais de données de clients).

create table if not exists mk.ai_suggestions (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  task text not null check (task in ('product_description', 'site_texts')),
  ref uuid,
  payload jsonb not null,
  source text not null default 'modele' check (source in ('gemini', 'modele')),
  status text not null default 'pending' check (status in ('pending', 'applied', 'rejected')),
  created_by uuid,
  created_at timestamptz not null default now(),
  decided_by uuid,
  decided_at timestamptz
);
create index if not exists mk_ai_suggestions_m on mk.ai_suggestions (merchant_id, created_at desc);
create table if not exists mk.ai_usage (
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  day date not null default current_date,
  calls int not null default 0,
  primary key (merchant_id, day)
);
alter table mk.ai_suggestions enable row level security;
alter table mk.ai_usage enable row level security;
revoke all on mk.ai_suggestions, mk.ai_usage from anon, authenticated;

-- Contexte envoyé à l'IA (et compteur : 40 demandes par boutique et par jour)
create or replace function public.mk_ai_context(p_task text, p_ref uuid) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; p mk.products; n int; lim constant int := 40;
begin
  select * into m from mk.merchants where id = mk.my_merchant_perm('products');
  if m.id is null then raise exception 'Réservé aux commerçants.'; end if;
  if p_task not in ('product_description', 'site_texts') then raise exception 'Demande inconnue.'; end if;
  insert into mk.ai_usage (merchant_id, day, calls) values (m.id, current_date, 1)
    on conflict (merchant_id, day) do update set calls = mk.ai_usage.calls + 1 returning calls into n;
  if n > lim then raise exception 'Limite de LENA IA atteinte pour aujourd’hui (% demandes). Réessayez demain.', lim; end if;
  if p_task = 'product_description' then
    select * into p from mk.products where id = p_ref and merchant_id = m.id;
    if p.id is null then raise exception 'Produit introuvable.'; end if;
    return jsonb_build_object('shop', m.name, 'product', jsonb_build_object('name', p.name, 'price', p.price, 'old_price', p.old_price,
      'description', left(coalesce(p.description, ''), 1500), 'specs', coalesce(p.specs, '[]'), 'variants', coalesce(p.variants, '[]'),
      'condition', p.condition, 'category', (select jsonb_build_object('fr', c.name_fr, 'ar', c.name_ar) from mk.categories c where c.id = p.category_id)),
      'left', greatest(lim - n, 0));
  end if;
  return jsonb_build_object('shop', m.name, 'governorate', m.governorate, 'site', coalesce(m.site_draft, m.site, '{}') - 'sections' - 'pixel_meta' - 'pixel_tiktok' - '_slug',
    'products', (select coalesce(jsonb_agg(x.name), '[]') from (select name from mk.products where merchant_id = m.id and active order by sold desc, created_at desc limit 12) x),
    'categories', (select coalesce(jsonb_agg(distinct c.name_fr), '[]') from mk.products p2 join mk.categories c on c.id = p2.category_id where p2.merchant_id = m.id and p2.active),
    'left', greatest(lim - n, 0));
end $$;

-- Enregistre une proposition (en attente de l'accord du commerçant)
create or replace function public.mk_ai_suggest(p_task text, p_ref uuid, p_payload jsonb, p_source text) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant_perm('products'); clean jsonb := '{}'; k text; r mk.ai_suggestions;
begin
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  if p_task = 'product_description' then
    if not exists (select 1 from mk.products where id = p_ref and merchant_id = m) then raise exception 'Produit introuvable.'; end if;
    if coalesce(btrim(p_payload->>'description'), '') = '' then raise exception 'Proposition vide.'; end if;
    clean := jsonb_build_object('description', left(btrim(p_payload->>'description'), 2000));
  elsif p_task = 'site_texts' then
    foreach k in array array['title', 'subtitle', 'announce', 'about'] loop
      if coalesce(btrim(p_payload->>k), '') <> '' then clean := clean || jsonb_build_object(k, left(btrim(p_payload->>k), case when k = 'about' then 800 else 160 end)); end if;
    end loop;
    if clean = '{}' then raise exception 'Proposition vide.'; end if;
    p_ref := null;
  else
    raise exception 'Demande inconnue.';
  end if;
  insert into mk.ai_suggestions (merchant_id, task, ref, payload, source, created_by)
    values (m, p_task, p_ref, clean, case when p_source = 'gemini' then 'gemini' else 'modele' end, auth.uid()) returning * into r;
  return to_jsonb(r) - 'merchant_id';
end $$;

create or replace function public.mk_ai_suggestions(p_status text default 'pending') returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant_perm('products');
begin
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  return jsonb_build_object(
    'items', (select coalesce(jsonb_agg(to_jsonb(s) - 'merchant_id' || jsonb_build_object('product', (select jsonb_build_object('name', p.name, 'description', p.description, 'image', p.images[1]) from mk.products p where p.id = s.ref))
               order by s.created_at desc), '[]')
             from (select * from mk.ai_suggestions where merchant_id = m and (p_status = 'all' or status = p_status) order by created_at desc limit 60) s),
    'missing', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name)), '[]') from (select id, name from mk.products where merchant_id = m and active
                  and length(coalesce(btrim(description), '')) < 40 and not exists (select 1 from mk.ai_suggestions a where a.ref = mk.products.id and a.status = 'pending')
                  order by created_at desc limit 20) p),
    'used_today', coalesce((select calls from mk.ai_usage where merchant_id = m and day = current_date), 0), 'limit', 40);
end $$;

-- Appliquer (éventuellement après modification) ou refuser
create or replace function public.mk_ai_decide(p_id uuid, p_accept boolean, p_payload jsonb default null) returns void language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant_perm('products'); s mk.ai_suggestions; v jsonb; base jsonb; k text;
begin
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  select * into s from mk.ai_suggestions where id = p_id and merchant_id = m for update;
  if s.id is null then raise exception 'Proposition introuvable.'; end if;
  if s.status <> 'pending' then raise exception 'Proposition déjà traitée.'; end if;
  if not p_accept then
    update mk.ai_suggestions set status = 'rejected', decided_by = auth.uid(), decided_at = now() where id = s.id;
    return;
  end if;
  v := s.payload;
  if p_payload is not null then
    foreach k in array array['description', 'title', 'subtitle', 'announce', 'about'] loop
      if v ? k and jsonb_typeof(p_payload->k) = 'string' then v := v || jsonb_build_object(k, left(btrim(p_payload->>k), case when k in ('description') then 2000 when k = 'about' then 800 else 160 end)); end if;
    end loop;
  end if;
  perform set_config('lena.source', 'ia', true);
  if s.task = 'product_description' then
    update mk.products set description = v->>'description', updated_at = now() where id = s.ref and merchant_id = m;
    if not found then raise exception 'Produit introuvable.'; end if;
  else
    -- Les textes du site vont dans le brouillon : le commerçant publie depuis LENA Studio
    if (select owner_id from mk.merchants where id = m) <> auth.uid() then raise exception 'Réservé au propriétaire de la boutique.'; end if;
    select coalesce(site_draft, coalesce(site, '{}') || jsonb_build_object('_slug', slug)) into base from mk.merchants where id = m;
    update mk.merchants set site_draft = base || v, updated_at = now() where id = m;
  end if;
  update mk.ai_suggestions set status = 'applied', payload = v, decided_by = auth.uid(), decided_at = now() where id = s.id;
end $$;

revoke all on function public.mk_ai_context(text, uuid), public.mk_ai_suggest(text, uuid, jsonb, text), public.mk_ai_suggestions(text), public.mk_ai_decide(uuid, boolean, jsonb) from public, anon;
grant execute on function public.mk_ai_context(text, uuid), public.mk_ai_suggest(text, uuid, jsonb, text), public.mk_ai_suggestions(text), public.mk_ai_decide(uuid, boolean, jsonb) to authenticated;
