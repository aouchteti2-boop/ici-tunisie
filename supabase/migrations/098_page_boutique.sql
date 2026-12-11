-- Page publique boutique : téléphone, horaires de la semaine, ouvert maintenant, catégorie, livraison, promos, description des produits
create or replace function public.public_shop(p_slug text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare pp public.professional_profiles; res jsonb;
  tn timestamp := now() at time zone 'Africa/Tunis';
begin
  select * into pp from public.professional_profiles where slug = lower(btrim(p_slug)) and account_kind = 'commerce';
  if pp.user_id is null or not public.pro_is_public_commerce(pp.user_id) then return null; end if;
  select jsonb_build_object(
    'id', pp.user_id, 'slug', pp.slug, 'name', pp.business_name, 'description', pp.description,
    'activity', pp.activity_type, 'address', pp.address_text,
    'governorate', (select name_fr from public.governorates where id = pp.governorate_id),
    'governorate_ar', (select name_ar from public.governorates where id = pp.governorate_id),
    'photo_path', pp.photo_path, 'cover_path', pp.cover_path,
    'lat', pp.latitude, 'lng', pp.longitude,
    'phone', pp.phone,
    'accepts_bookings', coalesce(pp.accepts_bookings, false),
    'delivery', coalesce((select enabled from public.commerce_delivery_settings where commerce_id = pp.user_id), false),
    'delivery_fee', (select delivery_fee from public.commerce_delivery_settings where commerce_id = pp.user_id and enabled),
    'minimum_order', (select minimum_order from public.commerce_delivery_settings where commerce_id = pp.user_id and enabled),
    'category', (select jsonb_build_object('fr', c.name_fr, 'ar', c.name_ar, 'slug', c.slug)
                   from public.professional_categories pc join public.categories c on c.id = pc.category_id
                  where pc.user_id = pp.user_id order by c.sort_order limit 1),
    'closed_manually', coalesce(pp.closed_until > now(), false),
    'open_now', not coalesce(pp.closed_until > now(), false) and exists (
        select 1 from public.availability_rules r
         where r.user_id = pp.user_id and r.weekday = extract(isodow from tn)::smallint
           and tn::time >= r.start_time and tn::time < r.end_time),
    'closes_at', (select to_char(max(r.end_time), 'HH24:MI') from public.availability_rules r
         where r.user_id = pp.user_id and r.weekday = extract(isodow from tn)::smallint
           and tn::time >= r.start_time and tn::time < r.end_time),
    'today', extract(isodow from tn)::int,
    'hours', coalesce((select jsonb_agg(jsonb_build_object('d', r.weekday, 'from', to_char(r.start_time, 'HH24:MI'), 'to', to_char(r.end_time, 'HH24:MI'))
                                        order by r.weekday, r.start_time)
                         from public.availability_rules r where r.user_id = pp.user_id), '[]'::jsonb),
    'promos', coalesce((select jsonb_agg(jsonb_build_object('title', pr.title, 'body', pr.body, 'image_path', pr.image_path, 'ends_at', pr.ends_at) order by pr.ends_at)
                          from public.promotions pr
                         where pr.owner_id = pp.user_id and pr.status = 'approved' and pr.ends_at >= public.tn_today()), '[]'::jsonb),
    'rating', (select round(avg(rating)::numeric, 1) from public.commerce_reviews where commerce_id = pp.user_id and not coalesce(is_hidden, false)),
    'reviews_count', (select count(*) from public.commerce_reviews where commerce_id = pp.user_id and not coalesce(is_hidden, false)),
    'products', coalesce((select jsonb_agg(x order by x->>'sort') from (
        select jsonb_build_object('id', id, 'title', title, 'description', description, 'price', price, 'image_path', image_path,
                                  'in_stock', stock is null or stock > 0,
                                  'sort', to_char(9999999999 - extract(epoch from created_at), 'FM0000000000')) x
          from public.commerce_products
         where commerce_id = pp.user_id and is_active and deleted_at is null
           and coalesce(partner_status, 'accepted') <> 'pending'
         order by (stock is null or stock > 0) desc, created_at desc limit 60) t), '[]'::jsonb),
    'reviews', coalesce((select jsonb_agg(jsonb_build_object('rating', rating, 'comment', comment, 'date', created_at::date) order by created_at desc)
        from (select rating, comment, created_at from public.commerce_reviews
               where commerce_id = pp.user_id and not coalesce(is_hidden, false) and coalesce(btrim(comment), '') <> ''
               order by created_at desc limit 6) r), '[]'::jsonb)
  ) into res;
  return res;
end $function$;
