-- 060 : la zone choisie par le client (gouvernorat + délégation) décide de tout ce qu'il voit :
-- promos, offres flash, recherche de produits (comme la recherche des pros et Houmti Live).
-- Avant : avec le GPS, les promos ne regardaient que 15 km autour du téléphone (et pas la zone choisie),
-- et les offres flash / produits venaient de toute la Tunisie.

-- Un pro / commerce est « dans la zone » s'il y est installé ou s'il la dessert (mêmes règles que search_professionals)
create or replace function public.pro_in_zone(p_user uuid, p_governorate smallint, p_delegation integer)
returns boolean language sql stable security definer set search_path = public as $$
  select p_governorate is null
      or exists (select 1 from professional_profiles p
                  where p.user_id = p_user and p.governorate_id = p_governorate
                    and (p_delegation is null or p.delegation_id is null or p.delegation_id = p_delegation))
      or exists (select 1 from professional_areas a
                  where a.user_id = p_user and a.governorate_id = p_governorate
                    and (a.delegation_id is null or p_delegation is null or a.delegation_id = p_delegation))
$$;
revoke execute on function public.pro_in_zone(uuid, smallint, integer) from public, anon;
grant execute on function public.pro_in_zone(uuid, smallint, integer) to authenticated;

-- Promos : la zone d'abord ; le rayon GPS ne sert que si aucune zone n'est choisie
drop function if exists public.promotions_near(double precision, double precision, numeric, smallint, uuid, integer);
create or replace function public.promotions_near(
  p_lat double precision default null, p_lng double precision default null, p_max_km numeric default 15,
  p_governorate smallint default null, p_owner uuid default null, p_limit integer default 30,
  p_delegation integer default null)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(to_jsonb(z) - 'sort_kind' order by z.sort_kind, z.distance_km nulls last, z.created_at desc), '[]'::jsonb)
    from (
      select pr.id, pr.owner_id, pr.title, pr.body, pr.image_path, pr.ends_at, pr.created_at,
             p.business_name, p.photo_path, p.cover_path, p.account_kind,
             case when p.account_kind = 'commerce' then 0 else 1 end as sort_kind,
             case when p_lat is null or p_lng is null or coalesce(p.latitude, dl.latitude, g.latitude) is null then null
                  else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, dl.latitude, g.latitude),
                                                 coalesce(p.longitude, dl.longitude, g.longitude))::numeric, 1) end as distance_km
        from promotions pr
        join professional_profiles p on p.user_id = pr.owner_id
        left join governorates g on g.id = p.governorate_id
        left join delegations dl on dl.id = p.delegation_id
       where pr.status = 'approved' and pr.ends_at >= public.tn_today()
         and public.pro_is_public(pr.owner_id)
         and (p_owner is null or pr.owner_id = p_owner)
         and (p_owner is not null or public.pro_in_zone(p.user_id, p_governorate, p_delegation))
         and (p_owner is not null or p_governorate is not null or p_lat is null or p_lng is null or p.latitude is null
              or public.haversine_km(p_lat, p_lng, p.latitude, p.longitude) <= coalesce(p_max_km, 15))
       order by sort_kind, distance_km nulls last, pr.created_at desc
       limit least(greatest(coalesce(p_limit, 30), 1), 50)
    ) z
$$;
revoke execute on function public.promotions_near(double precision, double precision, numeric, smallint, uuid, integer, integer) from public, anon;
grant execute on function public.promotions_near(double precision, double precision, numeric, smallint, uuid, integer, integer) to authenticated;

-- Offres flash : seulement dans la zone choisie (s'il y en a une)
drop function if exists public.flash_offers_near(double precision, double precision, integer);
create or replace function public.flash_offers_near(
  p_lat double precision default null, p_lng double precision default null, p_limit integer default 20,
  p_governorate smallint default null, p_delegation integer default null)
returns table (id uuid, owner_id uuid, title text, details text, ends_at timestamptz, business_name text, account_kind text,
               photo_path text, cover_path text, distance_km numeric, product_id uuid, flash_price numeric,
               product_title text, product_price numeric, image_path text, quantity integer, left_count integer,
               category_id uuid)
language sql stable security definer set search_path = public as $$
  select f.id, f.owner_id, f.title, f.details, f.ends_at, p.business_name, p.account_kind, p.photo_path, p.cover_path,
         case when p_lat is null or p_lng is null or coalesce(p.latitude, dl.latitude, g.latitude) is null then null
              else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, dl.latitude, g.latitude),
                                             coalesce(p.longitude, dl.longitude, g.longitude))::numeric, 1) end,
         cp.id, f.flash_price, cp.title, cp.price, coalesce(f.image_path, cp.image_path), f.quantity,
         case when f.quantity is null then null else greatest(f.quantity - f.sold, 0) end,
         (select pc.category_id from professional_categories pc where pc.user_id = f.owner_id limit 1)
    from flash_offers f
    join professional_profiles p on p.user_id = f.owner_id
    left join governorates g on g.id = p.governorate_id
    left join delegations dl on dl.id = p.delegation_id
    left join commerce_products cp on cp.id = f.product_id and cp.is_active
   where f.ends_at > now() and public.pro_is_public(f.owner_id)
     and public.pro_in_zone(f.owner_id, p_governorate, p_delegation)
     and (f.product_id is null or cp.id is not null)
     and (f.quantity is null or f.sold < f.quantity)
   order by 10 asc nulls last, f.ends_at asc
   limit least(greatest(p_limit, 1), 80)
$$;
revoke execute on function public.flash_offers_near(double precision, double precision, integer, smallint, integer) from public, anon;
grant execute on function public.flash_offers_near(double precision, double precision, integer, smallint, integer) to authenticated;

-- « Qui a ce produit ? » / recherche de produits : seulement les commerces de la zone choisie
drop function if exists public.find_products(text, double precision, double precision, integer);
create or replace function public.find_products(
  p_q text, p_lat double precision default null, p_lng double precision default null, p_limit integer default 30,
  p_governorate smallint default null, p_delegation integer default null)
returns table (product_id uuid, title text, price numeric, image_path text, in_stock boolean, commerce_id uuid,
               business_name text, open_now boolean, distance_km numeric, availability text)
language sql stable security definer set search_path = public as $$
  with q as (select btrim(coalesce(p_q, '')) as t)
  select cp.id, cp.title,
         coalesce((select min(v.price) from commerce_product_variants v where v.product_id = cp.id and v.is_active), cp.price),
         cp.image_path,
         (cp.availability <> 'out' and (coalesce(cp.stock, 1) > 0
           or exists (select 1 from commerce_product_variants v where v.product_id = cp.id and v.is_active and coalesce(v.stock, 1) > 0))),
         p.user_id, p.business_name,
         exists (select 1 from availability_rules r
                  where r.user_id = p.user_id
                    and r.weekday = extract(isodow from (now() at time zone 'Africa/Tunis'))::smallint
                    and (now() at time zone 'Africa/Tunis')::time >= r.start_time
                    and (now() at time zone 'Africa/Tunis')::time < r.end_time),
         case when p_lat is null or p_lng is null or coalesce(p.latitude, dl.latitude, g.latitude) is null then null
              else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, dl.latitude, g.latitude), coalesce(p.longitude, dl.longitude, g.longitude))::numeric, 1) end,
         cp.availability
    from commerce_products cp
    join professional_profiles p on p.user_id = cp.commerce_id
    left join governorates g on g.id = p.governorate_id left join public.delegations dl on dl.id = p.delegation_id
    cross join q
   where char_length(q.t) >= 2 and cp.is_active and public.pro_is_public(p.user_id)
     and public.pro_in_zone(p.user_id, p_governorate, p_delegation)
     and (cp.title ilike '%' || q.t || '%' or coalesce(cp.description, '') ilike '%' || q.t || '%'
          or exists (select 1 from commerce_product_variants v where v.product_id = cp.id and v.is_active and v.name ilike '%' || q.t || '%'))
   order by 5 desc, 9 asc nulls last, 3 asc
   limit least(greatest(p_limit, 1), 50)
$$;
revoke execute on function public.find_products(text, double precision, double precision, integer, smallint, integer) from public, anon;
grant execute on function public.find_products(text, double precision, double precision, integer, smallint, integer) to authenticated;
