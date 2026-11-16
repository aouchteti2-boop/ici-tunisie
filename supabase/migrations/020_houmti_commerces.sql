-- HOUMTI (حومتي) : la plateforme accueille aussi les commerces (restaurants, lavage auto, fruits et légumes, pâtisseries…).
-- Le client voit la fiche du commerce (photos, horaires, ouvert maintenant, téléphone, itinéraire).
-- Les commerçants paient l'abonnement comme les professionnels. À exécuter après 018 (ou 019). Peut être relancé.

-- 1. Type de catégorie : service (prestataire) ou commerce (boutique)
alter table public.categories add column if not exists kind text not null default 'service';
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'categories_kind_check') then
    alter table public.categories add constraint categories_kind_check check (kind in ('service', 'commerce'));
  end if;
end $$;

insert into public.categories (slug, name_fr, name_ar, icon, sort_order, kind) values
  ('restaurants', 'Restaurants', 'مطاعم', 'restaurant', 101, 'commerce'),
  ('cafes', 'Cafés et salons de thé', 'مقاهي وقاعات شاي', 'local_cafe', 102, 'commerce'),
  ('patisseries', 'Pâtisseries', 'مرطبات', 'cake', 103, 'commerce'),
  ('boulangeries', 'Boulangeries', 'مخابز', 'bakery_dining', 104, 'commerce'),
  ('fruits-legumes', 'Fruits et légumes', 'خضر وغلال', 'eco', 105, 'commerce'),
  ('epiceries', 'Épiceries', 'عطّارة', 'storefront', 106, 'commerce'),
  ('supermarches', 'Supérettes et supermarchés', 'مغازات ومساحات تجارية', 'local_grocery_store', 107, 'commerce'),
  ('boucheries', 'Boucheries', 'جزارة', 'set_meal', 108, 'commerce'),
  ('poissonneries', 'Poissonneries', 'محلات السمك', 'set_meal', 109, 'commerce'),
  ('pharmacies', 'Pharmacies et parapharmacies', 'صيدليات', 'local_pharmacy', 110, 'commerce'),
  ('lavage-auto', 'Lavage auto', 'غسيل السيارات', 'local_car_wash', 111, 'commerce'),
  ('coiffure', 'Coiffeurs et barbiers', 'حلاقة', 'content_cut', 112, 'commerce'),
  ('vetements', 'Vêtements et chaussures', 'ملابس وأحذية', 'checkroom', 113, 'commerce'),
  ('telephonie', 'Téléphonie et accessoires', 'هواتف وإكسسوارات', 'smartphone', 114, 'commerce'),
  ('quincaillerie', 'Quincaillerie et matériaux', 'عقاقير ومواد بناء', 'hardware', 115, 'commerce'),
  ('librairies', 'Librairies et papeteries', 'مكتبات', 'menu_book', 116, 'commerce'),
  ('fleuristes', 'Fleuristes', 'محلات الزهور', 'local_florist', 117, 'commerce'),
  ('autres-commerces', 'Autres commerces', 'محلات أخرى', 'store', 118, 'commerce')
on conflict (slug) do nothing;

-- Un commerce doit fournir sa patente (en plus de la CIN)
insert into public.category_document_requirements (category_id, document_code)
select id, 'business_license' from public.categories where kind = 'commerce'
on conflict do nothing;

-- 2. Type de compte : prestataire de services ou commerçant
alter table public.professional_profiles add column if not exists account_kind text not null default 'service';
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'pro_account_kind_check') then
    alter table public.professional_profiles add constraint pro_account_kind_check check (account_kind in ('service', 'commerce'));
  end if;
end $$;

-- 3. Nouveau nom dans les textes enregistrés
update public.app_settings
   set value = jsonb_build_object('fr', replace(value->>'fr', 'ICI', 'Houmti'), 'ar', replace(value->>'ar', 'ICI', 'حومتي'))
 where key = 'payment_instructions' and (value->>'fr' like '%ICI%' or value->>'ar' like '%ICI%');

-- 4. Recherche : type (service / commerce), téléphone public des commerces, « ouvert maintenant », catégorie principale
drop function if exists public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric);
create or replace function public.search_professionals(
  p_ids uuid[] default null, p_q text default null, p_category uuid default null, p_subcategory uuid default null,
  p_governorate smallint default null, p_delegation integer default null,
  p_min_price numeric default null, p_max_price numeric default null, p_weekday smallint default null,
  p_limit integer default 20, p_offset integer default 0, p_min_rating numeric default null,
  p_lat double precision default null, p_lng double precision default null, p_max_km numeric default null,
  p_kind text default null
) returns table (
  user_id uuid, business_name text, description text, photo_path text,
  governorate_id smallint, delegation_id integer, min_price numeric, services_count integer,
  rating_avg numeric, rating_count integer,
  latitude double precision, longitude double precision, is_exact boolean, distance_km numeric,
  account_kind text, public_phone text, open_now boolean, main_category jsonb
)
language sql stable security definer set search_path = public as $$
  select y.user_id, y.business_name, y.description, y.photo_path, y.governorate_id, y.delegation_id,
         y.min_price, y.services_count, y.rating_avg, y.rating_count, y.lat, y.lng, y.is_exact, y.distance_km,
         y.account_kind, y.public_phone, y.open_now, y.main_category
    from (
      select x.*,
             case when p_lat is null or p_lng is null or x.lat is null then null
                  else round(public.haversine_km(p_lat, p_lng, x.lat, x.lng)::numeric, 1) end as distance_km
        from (
          select p.user_id, p.business_name, p.description, p.photo_path, p.governorate_id, p.delegation_id,
                 (select min(s.price) from services s
                   where s.user_id = p.user_id and s.is_active and s.price is not null
                     and (p_category is null or s.category_id = p_category)) as min_price,
                 (select count(*)::integer from services s where s.user_id = p.user_id and s.is_active) as services_count,
                 (select round(avg(r.rating)::numeric, 1) from reviews r where r.professional_id = p.user_id and not r.is_hidden) as rating_avg,
                 (select count(*)::integer from reviews r where r.professional_id = p.user_id and not r.is_hidden) as rating_count,
                 coalesce(p.latitude, g.latitude) as lat,
                 coalesce(p.longitude, g.longitude) as lng,
                 (p.latitude is not null) as is_exact,
                 p.account_kind,
                 case when p.account_kind = 'commerce' then p.phone end as public_phone,
                 exists (select 1 from availability_rules r
                          where r.user_id = p.user_id
                            and r.weekday = extract(isodow from (now() at time zone 'Africa/Tunis'))::smallint
                            and (now() at time zone 'Africa/Tunis')::time >= r.start_time
                            and (now() at time zone 'Africa/Tunis')::time < r.end_time) as open_now,
                 (select jsonb_build_object('id', c.id, 'slug', c.slug, 'name_fr', c.name_fr, 'name_ar', c.name_ar, 'icon', c.icon, 'image_path', c.image_path)
                    from professional_categories pc join categories c on c.id = pc.category_id
                   where pc.user_id = p.user_id order by c.sort_order limit 1) as main_category
            from professional_profiles p
            left join governorates g on g.id = p.governorate_id
           where public.pro_is_public(p.user_id)
             and (p_kind is null or p.account_kind = p_kind)
             and (p_ids is null or p.user_id = any(p_ids))
             and (p_category is null or exists (select 1 from professional_categories c
                    where c.user_id = p.user_id and c.category_id = p_category))
             and (p_subcategory is null or exists (select 1 from services s
                    where s.user_id = p.user_id and s.is_active and s.subcategory_id = p_subcategory))
             and (p_governorate is null or exists (select 1 from professional_areas a
                    where a.user_id = p.user_id and a.governorate_id = p_governorate
                      and (a.delegation_id is null or p_delegation is null or a.delegation_id = p_delegation)))
             and (p_weekday is null or exists (select 1 from availability_rules r
                    where r.user_id = p.user_id and r.weekday = p_weekday))
             and ((p_min_price is null and p_max_price is null) or exists (select 1 from services s
                    where s.user_id = p.user_id and s.is_active and s.price is not null
                      and (p_category is null or s.category_id = p_category)
                      and (p_min_price is null or s.price >= p_min_price)
                      and (p_max_price is null or s.price <= p_max_price)))
             and (coalesce(p_q, '') = ''
                  or p.business_name ilike '%' || p_q || '%'
                  or coalesce(p.description, '') ilike '%' || p_q || '%'
                  or exists (select 1 from services s
                              where s.user_id = p.user_id and s.is_active and s.title ilike '%' || p_q || '%'))
        ) x
    ) y
   where (p_min_rating is null or coalesce(y.rating_avg, 0) >= p_min_rating)
     and (p_max_km is null or p_lat is null or (y.distance_km is not null and y.distance_km <= p_max_km))
   order by case when p_lat is not null and p_lng is not null then y.distance_km end nulls last, y.business_name
   limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
$$;

revoke execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric, text) from public, anon;
grant execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric, text) to authenticated;

-- 5. Administration : type de chaque catégorie (service / commerce)
create or replace function public.admin_set_category_kind(p_id uuid, p_kind text) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('catalog');
  if p_kind not in ('service', 'commerce') then raise exception 'Type invalide.'; end if;
  update categories set kind = p_kind where id = p_id;
  if not found then raise exception 'Catégorie introuvable.'; end if;
  perform public.admin_log(a, 'category_kind', 'category', p_id::text, jsonb_build_object('kind', p_kind));
  return 'ok';
end $$;
revoke execute on function public.admin_set_category_kind(uuid, text) from public, anon;
grant execute on function public.admin_set_category_kind(uuid, text) to authenticated;

create or replace function public.admin_list_categories() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('catalog', false);
  return jsonb_build_object(
    'categories', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'slug', c.slug, 'name_fr', c.name_fr, 'name_ar', c.name_ar, 'icon', c.icon, 'image_path', c.image_path,
        'sort_order', c.sort_order, 'is_active', c.is_active, 'kind', c.kind,
        'pros', (select count(*) from professional_categories pc where pc.category_id = c.id),
        'documents', coalesce((select jsonb_agg(r.document_code) from category_document_requirements r where r.category_id = c.id), '[]'::jsonb),
        'subcategories', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name_fr', s.name_fr, 'name_ar', s.name_ar,
                            'sort_order', s.sort_order, 'is_active', s.is_active) order by s.sort_order, s.name_fr)
                            from subcategories s where s.category_id = c.id), '[]'::jsonb)
      ) order by c.kind desc, c.sort_order, c.name_fr) from categories c), '[]'::jsonb),
    'document_types', coalesce((select jsonb_agg(to_jsonb(d) order by d.sort_order) from document_types d), '[]'::jsonb)
  );
end $$;
