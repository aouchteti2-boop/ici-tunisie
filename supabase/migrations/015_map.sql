-- M04b : carte, position des professionnels, distance. Peut être exécuté plusieurs fois.

alter table public.governorates add column if not exists latitude double precision;
alter table public.governorates add column if not exists longitude double precision;

-- Centres approximatifs (chefs-lieux) : utilisés quand un professionnel n'a pas indiqué sa position exacte
update public.governorates g set latitude = v.lat, longitude = v.lng
from (values
  ('Tunis', 36.8065, 10.1815), ('Ariana', 36.8665, 10.1647), ('Ben Arous', 36.7531, 10.2189),
  ('Manouba', 36.8101, 10.0863), ('Nabeul', 36.4561, 10.7376), ('Zaghouan', 36.4029, 10.1429),
  ('Bizerte', 37.2744, 9.8739), ('Béja', 36.7256, 9.1817), ('Jendouba', 36.5012, 8.7802),
  ('Le Kef', 36.1742, 8.7049), ('Siliana', 36.0849, 9.3708), ('Sousse', 35.8256, 10.6369),
  ('Monastir', 35.7643, 10.8113), ('Mahdia', 35.5047, 11.0622), ('Sfax', 34.7406, 10.7603),
  ('Kairouan', 35.6781, 10.0963), ('Kasserine', 35.1676, 8.8365), ('Sidi Bouzid', 35.0382, 9.4849),
  ('Gabès', 33.8815, 10.0982), ('Médenine', 33.3549, 10.5055), ('Tataouine', 32.9297, 10.4518),
  ('Gafsa', 34.4250, 8.7842), ('Tozeur', 33.9197, 8.1335), ('Kébili', 33.7044, 8.9690)
) as v(name, lat, lng)
where g.name_fr = v.name;

-- Position exacte (facultative) choisie par le professionnel
alter table public.professional_profiles add column if not exists latitude double precision;
alter table public.professional_profiles add column if not exists longitude double precision;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'pro_position_bounds') then
    alter table public.professional_profiles add constraint pro_position_bounds
      check ((latitude is null and longitude is null)
             or (latitude between 30 and 38 and longitude between 7 and 12));
  end if;
end $$;

create or replace function public.haversine_km(lat1 double precision, lon1 double precision, lat2 double precision, lon2 double precision)
returns double precision language sql immutable as $$
  select 6371 * 2 * asin(sqrt(
           sin(radians(lat2 - lat1) / 2) ^ 2
           + cos(radians(lat1)) * cos(radians(lat2)) * sin(radians(lon2 - lon1) / 2) ^ 2))
$$;

-- Recherche : ajout des coordonnées, de la distance (à partir de la position du client) et du filtre distance
drop function if exists public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric);
create or replace function public.search_professionals(
  p_ids uuid[] default null, p_q text default null, p_category uuid default null, p_subcategory uuid default null,
  p_governorate smallint default null, p_delegation integer default null,
  p_min_price numeric default null, p_max_price numeric default null, p_weekday smallint default null,
  p_limit integer default 20, p_offset integer default 0, p_min_rating numeric default null,
  p_lat double precision default null, p_lng double precision default null, p_max_km numeric default null
) returns table (
  user_id uuid, business_name text, description text, photo_path text,
  governorate_id smallint, delegation_id integer, min_price numeric, services_count integer,
  rating_avg numeric, rating_count integer,
  latitude double precision, longitude double precision, is_exact boolean, distance_km numeric
)
language sql stable security definer set search_path = public as $$
  select y.user_id, y.business_name, y.description, y.photo_path, y.governorate_id, y.delegation_id,
         y.min_price, y.services_count, y.rating_avg, y.rating_count, y.lat, y.lng, y.is_exact, y.distance_km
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
                 (p.latitude is not null) as is_exact
            from professional_profiles p
            left join governorates g on g.id = p.governorate_id
           where public.pro_is_public(p.user_id)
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

revoke execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric) from public, anon;
grant execute on function public.search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric) to authenticated;
