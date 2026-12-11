-- 095 : recherche client qui trouve vraiment (mots séparés, sans accents, catégories et mots-clés compris)
create extension if not exists unaccent with schema extensions;
create or replace function public.search_norm(p text)
returns text language sql immutable parallel safe set search_path = public, extensions as $$
  select lower(extensions.unaccent('extensions.unaccent'::regdictionary, coalesce(p, '')))
$$;
grant execute on function public.search_norm(text) to anon, authenticated;

CREATE OR REPLACE FUNCTION public.search_professionals(p_ids uuid[] DEFAULT NULL::uuid[], p_q text DEFAULT NULL::text, p_category uuid DEFAULT NULL::uuid, p_subcategory uuid DEFAULT NULL::uuid, p_governorate smallint DEFAULT NULL::smallint, p_delegation integer DEFAULT NULL::integer, p_min_price numeric DEFAULT NULL::numeric, p_max_price numeric DEFAULT NULL::numeric, p_weekday smallint DEFAULT NULL::smallint, p_limit integer DEFAULT 20, p_offset integer DEFAULT 0, p_min_rating numeric DEFAULT NULL::numeric, p_lat double precision DEFAULT NULL::double precision, p_lng double precision DEFAULT NULL::double precision, p_max_km numeric DEFAULT NULL::numeric, p_kind text DEFAULT NULL::text, p_delivery_only boolean DEFAULT false, p_sort text DEFAULT 'recommended'::text)
 RETURNS TABLE(user_id uuid, business_name text, description text, photo_path text, governorate_id smallint, delegation_id integer, min_price numeric, services_count integer, rating_avg numeric, rating_count integer, latitude double precision, longitude double precision, is_exact boolean, distance_km numeric, account_kind text, public_phone text, open_now boolean, main_category jsonb, cover_path text, promo_count integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select y.user_id, y.business_name, y.description, y.photo_path, y.governorate_id, y.delegation_id,
         y.min_price, y.services_count, y.rating_avg, y.rating_count, y.lat, y.lng,
         y.is_exact, y.distance_km, y.account_kind, y.public_phone, y.open_now,
         y.main_category, y.cover_path, y.promo_count
    from (
      select x.*,
             case when p_lat is null or p_lng is null or x.lat is null then null
                  else round(public.haversine_km(p_lat, p_lng, x.lat, x.lng)::numeric, 1) end as distance_km
        from (
          select p.user_id, p.business_name, p.description, p.photo_path, p.governorate_id, p.delegation_id,
                 case when p.account_kind = 'commerce' then (
                   select min(prices.price) from (
                     select cp.price from public.commerce_products cp
                      where cp.commerce_id = p.user_id and cp.is_active
                        and not exists (select 1 from public.commerce_product_variants v
                                         where v.product_id = cp.id and v.is_active)
                     union all
                     select v.price from public.commerce_product_variants v
                       join public.commerce_products cp on cp.id = v.product_id
                      where cp.commerce_id = p.user_id and cp.is_active and v.is_active
                   ) prices
                 ) else (
                   select min(s.price) from public.services s
                    where s.user_id = p.user_id and s.is_active and s.price is not null
                      and (p_category is null or s.category_id = p_category)
                 ) end as min_price,
                 (select count(*)::integer from public.services s where s.user_id = p.user_id and s.is_active) as services_count,
                 case when p.account_kind = 'commerce' then
                   (select round(avg(r.rating)::numeric, 1) from public.commerce_reviews r
                     where r.commerce_id = p.user_id and r.product_id is null and not r.is_hidden)
                 else
                   (select round(avg(r.rating)::numeric, 1) from public.reviews r
                     where r.professional_id = p.user_id and not r.is_hidden)
                 end as rating_avg,
                 case when p.account_kind = 'commerce' then
                   (select count(*)::integer from public.commerce_reviews r
                     where r.commerce_id = p.user_id and r.product_id is null and not r.is_hidden)
                 else
                   (select count(*)::integer from public.reviews r
                     where r.professional_id = p.user_id and not r.is_hidden)
                 end as rating_count,
                 coalesce(p.latitude, dl.latitude, g.latitude) as lat,
                 coalesce(p.longitude, dl.longitude, g.longitude) as lng,
                 (p.latitude is not null) as is_exact,
                 p.account_kind,
                 case when p.account_kind = 'commerce' then p.phone end as public_phone,
                 exists (select 1 from public.availability_rules r
                          where r.user_id = p.user_id
                            and r.weekday = extract(isodow from (now() at time zone 'Africa/Tunis'))::smallint
                            and (now() at time zone 'Africa/Tunis')::time >= r.start_time
                            and (now() at time zone 'Africa/Tunis')::time < r.end_time) as open_now,
                 (select jsonb_build_object('id', c.id, 'slug', c.slug, 'name_fr', c.name_fr,
                          'name_ar', c.name_ar, 'icon', c.icon, 'image_path', c.image_path)
                    from public.professional_categories pc
                    join public.categories c on c.id = pc.category_id
                   where pc.user_id = p.user_id order by c.sort_order limit 1) as main_category,
                 p.cover_path,
                 (select count(*)::integer from public.promotions pr
                   where pr.owner_id = p.user_id and pr.status = 'approved'
                     and pr.ends_at >= public.tn_today()) as promo_count
            from public.professional_profiles p
            left join public.governorates g on g.id = p.governorate_id left join public.delegations dl on dl.id = p.delegation_id
           where public.pro_is_public(p.user_id)
             and (p_kind is null or p.account_kind = p_kind)
             and (p_ids is null or p.user_id = any(p_ids))
             and (p_category is null or exists (select 1 from public.professional_categories c
                    where c.user_id = p.user_id and c.category_id = p_category))
             and (p_subcategory is null or exists (select 1 from public.services s
                    where s.user_id = p.user_id and s.is_active and s.subcategory_id = p_subcategory))
             and (p_governorate is null or exists (select 1 from public.professional_areas a
                    where a.user_id = p.user_id and a.governorate_id = p_governorate
                      and (a.delegation_id is null or p_delegation is null or a.delegation_id = p_delegation)))
             and (p_weekday is null or exists (select 1 from public.availability_rules r
                    where r.user_id = p.user_id and r.weekday = p_weekday))
             and ((p_min_price is null and p_max_price is null) or (
               case when p.account_kind = 'commerce' then exists (
                 select 1 from (
                   select cp.price from public.commerce_products cp
                    where cp.commerce_id = p.user_id and cp.is_active
                      and not exists (select 1 from public.commerce_product_variants v
                                       where v.product_id = cp.id and v.is_active)
                   union all
                   select v.price from public.commerce_product_variants v
                     join public.commerce_products cp on cp.id = v.product_id
                    where cp.commerce_id = p.user_id and cp.is_active and v.is_active
                 ) prices
                  where (p_min_price is null or prices.price >= p_min_price)
                    and (p_max_price is null or prices.price <= p_max_price)
               ) else exists (select 1 from public.services s
                               where s.user_id = p.user_id and s.is_active and s.price is not null
                                 and (p_category is null or s.category_id = p_category)
                                 and (p_min_price is null or s.price >= p_min_price)
                                 and (p_max_price is null or s.price <= p_max_price))
               end
             ))
             and (not coalesce(p_delivery_only, false) or
                  (p.account_kind = 'commerce' and exists (
                    select 1 from public.commerce_delivery_settings d
                     where d.commerce_id = p.user_id and d.enabled
                  )))
             -- Chaque mot doit se retrouver quelque part : nom, description, services, produits,
             -- catégories (FR/AR) ou mots-clés de la catégorie ; sans accents ni majuscules
             and (coalesce(btrim(p_q), '') = '' or not exists (
                    select 1 from regexp_split_to_table(public.search_norm(p_q), '\s+') w(word)
                     where length(w.word) >= 2
                       and not (
                         public.search_norm(p.business_name) like '%' || w.word || '%'
                         or public.search_norm(coalesce(p.description, '')) like '%' || w.word || '%'
                         or exists (select 1 from public.services s
                                     where s.user_id = p.user_id and s.is_active and public.search_norm(s.title) like '%' || w.word || '%')
                         or exists (select 1 from public.commerce_products cp
                                     where cp.commerce_id = p.user_id and cp.is_active and cp.deleted_at is null
                                       and public.search_norm(cp.title || ' ' || coalesce(cp.description, '')) like '%' || w.word || '%')
                         or exists (select 1 from public.professional_categories pc join public.categories c on c.id = pc.category_id
                                     where pc.user_id = p.user_id
                                       and (public.search_norm(c.name_fr || ' ' || coalesce(c.name_ar, '')) like '%' || w.word || '%'
                                            or exists (select 1 from public.category_keywords k
                                                        where k.category_slug = c.slug and public.search_norm(k.word) like w.word || '%')))
                       )))
        ) x
    ) y
   where (p_min_rating is null or coalesce(y.rating_avg, 0) >= p_min_rating)
     and (p_max_km is null or p_lat is null or (y.distance_km is not null and y.distance_km <= p_max_km))
   order by
     case when p_sort = 'rating' then y.rating_avg end desc nulls last,
     case when p_sort = 'price_low' then y.min_price end asc nulls last,
     case when p_sort = 'price_high' then y.min_price end desc nulls last,
     case when p_sort = 'distance' and p_lat is not null and p_lng is not null then y.distance_km end asc nulls last,
     case when p_sort = 'open_now' then y.open_now end desc nulls last,
     case when p_sort not in ('rating', 'price_low', 'price_high', 'distance', 'open_now')
            and y.account_kind = 'commerce' then 0 else 1 end,
     case when p_sort = 'recommended' and p_lat is not null and p_lng is not null then y.distance_km end nulls last,
     y.business_name
   limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
$function$;
