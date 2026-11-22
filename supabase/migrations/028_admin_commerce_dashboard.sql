-- Vue d'administration en lecture seule pour les commandes et statistiques commerce.
-- À exécuter après 027_commerce_advanced_features.sql.

create or replace function public.admin_can(p_area text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(case public.admin_role()
    when 'admin_main' then true
    when 'admin_validation' then p_area in ('dashboard', 'pros', 'pros_read', 'catalog', 'reviews')
    when 'admin_finance' then p_area in ('dashboard', 'pros_read', 'finance')
    when 'admin_ops' then p_area in ('dashboard', 'pros_read', 'disputes', 'reports', 'reviews', 'users', 'commerce')
    when 'support' then p_area in ('dashboard', 'pros_read', 'disputes', 'reports')
    else false end, false)
$$;

create or replace function public.admin_commerce_overview() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  result jsonb;
  month_start timestamptz := date_trunc('month', now() at time zone 'Africa/Tunis') at time zone 'Africa/Tunis';
begin
  perform public.admin_begin('commerce', false);

  select jsonb_build_object(
    'stores', (select count(*)::integer from public.professional_profiles
                where account_kind = 'commerce' and status = 'approved'),
    'pending_orders', (select count(*)::integer from public.commerce_orders
                        where status in ('pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way')),
    'completed_orders', (select count(*)::integer from public.commerce_orders where status = 'completed'),
    'cancelled_orders', (select count(*)::integer from public.commerce_orders where status = 'cancelled'),
    'sales_month',
      coalesce((select sum(total) from public.commerce_orders
                 where status = 'completed' and completed_at >= month_start), 0)
      + coalesce((select sum(total) from public.commerce_invoices
                   where created_at >= month_start), 0),
    'points_redeemed', coalesce((select -sum(points_delta)::integer
                                   from public.commerce_loyalty_ledger
                                  where event = 'redeemed'), 0),
    'points_restored', coalesce((select sum(points_delta)::integer
                                   from public.commerce_loyalty_ledger
                                  where event = 'restored'), 0),
    'points_earned', coalesce((select sum(points_delta)::integer
                                 from public.commerce_loyalty_ledger
                                where event = 'earned'), 0),
    'review_count', (select count(*)::integer from public.commerce_reviews where not is_hidden),
    'average_rating', (select round(avg(rating)::numeric, 1)
                         from public.commerce_reviews where not is_hidden),
    'low_stock', coalesce((select jsonb_agg(x.row_data order by x.stock, x.product_title)
                             from (
                               select pp.business_name as store_name, p.title as product_title,
                                      null::text as variant_name, p.stock,
                                      jsonb_build_object('store_name', pp.business_name, 'product_title', p.title,
                                        'variant_name', null, 'stock', p.stock) as row_data
                                 from public.commerce_products p
                                 join public.professional_profiles pp on pp.user_id = p.commerce_id
                                where p.is_active and pp.account_kind = 'commerce' and p.stock <= 5
                                  and not exists (select 1 from public.commerce_product_variants v
                                                   where v.product_id = p.id and v.is_active)
                               union all
                               select pp.business_name, p.title, v.name, v.stock,
                                      jsonb_build_object('store_name', pp.business_name, 'product_title', p.title,
                                        'variant_name', v.name, 'stock', v.stock)
                                 from public.commerce_product_variants v
                                 join public.commerce_products p on p.id = v.product_id
                                 join public.professional_profiles pp on pp.user_id = p.commerce_id
                                where p.is_active and v.is_active and pp.account_kind = 'commerce' and v.stock <= 5
                                order by 4, 2
                                limit 20
                             ) x), '[]'::jsonb),
    'popular_products', coalesce((select jsonb_agg(x.row_data order by x.quantity desc)
                                    from (
                                      select pp.business_name as store_name, item.value->>'title' as product_title,
                                             nullif(item.value->>'variant_name', '') as variant_name,
                                             sum((item.value->>'quantity')::integer)::integer as quantity,
                                             sum((item.value->>'total')::numeric) as sales,
                                             jsonb_build_object('store_name', pp.business_name,
                                               'product_title', item.value->>'title',
                                               'variant_name', nullif(item.value->>'variant_name', ''),
                                               'quantity', sum((item.value->>'quantity')::integer)::integer,
                                               'sales', sum((item.value->>'total')::numeric)) as row_data
                                        from (
                                          select o.commerce_id, o.items from public.commerce_orders o
                                           where o.status = 'completed'
                                          union all
                                          select i.commerce_id, i.items from public.commerce_invoices i
                                        ) sold
                                        join public.professional_profiles pp on pp.user_id = sold.commerce_id
                                        cross join lateral jsonb_array_elements(sold.items) item(value)
                                       group by pp.user_id, pp.business_name, item.value->>'title',
                                                nullif(item.value->>'variant_name', '')
                                       order by sum((item.value->>'quantity')::integer) desc
                                       limit 10
                                    ) x), '[]'::jsonb),
    'latest_reviews', coalesce((select jsonb_agg(x.row_data order by x.created_at desc)
                                  from (
                                    select r.created_at,
                                           jsonb_build_object('store_name', pp.business_name,
                                             'rating', r.rating, 'comment', r.comment,
                                             'product_title', p.title, 'created_at', r.created_at) as row_data
                                      from public.commerce_reviews r
                                      join public.professional_profiles pp on pp.user_id = r.commerce_id
                                      left join public.commerce_products p on p.id = r.product_id
                                     where not r.is_hidden
                                     order by r.created_at desc
                                     limit 10
                                  ) x), '[]'::jsonb)
  ) into result;
  return result;
end $$;

create or replace function public.admin_list_commerce_orders(
  p_status text default null,
  p_q text default null,
  p_offset integer default 0
) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('commerce', false);
  if p_status is not null and p_status not in (
    'pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way',
    'completed', 'rejected', 'cancelled'
  ) then
    raise exception 'Statut de commande invalide.';
  end if;
  if p_offset is not null and p_offset < 0 then raise exception 'Position invalide.'; end if;

  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select o.id, o.number, o.seller_name, o.customer_name, o.customer_phone,
           o.fulfillment, o.delivery_zone, o.total, o.points_used, o.points_discount,
           o.points_earned, o.coupon_code, o.discount, o.status, o.cancellation_reason,
           o.driver_name, o.driver_phone, o.created_at, o.updated_at,
           jsonb_array_length(o.items) as item_count
      from public.commerce_orders o
     where (p_status is null or o.status = p_status)
       and (coalesce(btrim(p_q), '') = ''
         or o.number ilike '%' || btrim(p_q) || '%'
         or o.seller_name ilike '%' || btrim(p_q) || '%'
         or o.customer_name ilike '%' || btrim(p_q) || '%'
         or o.customer_phone ilike '%' || btrim(p_q) || '%'
         or coalesce(o.driver_name, '') ilike '%' || btrim(p_q) || '%')
     order by o.created_at desc
     limit 100 offset least(coalesce(p_offset, 0), 10000)
  ) x), '[]'::jsonb);
end $$;

create or replace function public.admin_commerce_order_detail(p_order uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  result jsonb;
begin
  perform public.admin_begin('commerce', false);
  select jsonb_build_object(
    'id', o.id, 'number', o.number, 'seller_name', o.seller_name,
    'customer_name', o.customer_name, 'customer_phone', o.customer_phone,
    'fulfillment', o.fulfillment, 'delivery_zone', o.delivery_zone,
    'delivery_address', o.delivery_address, 'items', o.items,
    'subtotal', o.subtotal, 'coupon_code', o.coupon_code, 'discount', o.discount,
    'points_used', o.points_used, 'points_discount', o.points_discount,
    'delivery_fee', o.delivery_fee, 'total', o.total, 'points_earned', o.points_earned,
    'status', o.status, 'cancellation_reason', o.cancellation_reason,
    'driver_name', o.driver_name, 'driver_phone', o.driver_phone,
    'created_at', o.created_at, 'updated_at', o.updated_at, 'completed_at', o.completed_at
  ) into result
    from public.commerce_orders o
   where o.id = p_order;
  if result is null then raise exception 'Commande introuvable.'; end if;
  return result;
end $$;

create or replace function public.admin_list_commerce_reviews(
  p_hidden boolean default null,
  p_q text default null
) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('commerce', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select r.id, r.order_id, o.number as order_number, r.rating, r.comment, r.is_hidden,
           r.created_at, pp.business_name as store_name,
           nullif(concat_ws(' ', pr.first_name, pr.last_name), '') as client_name,
           p.title as product_title
      from public.commerce_reviews r
      join public.commerce_orders o on o.id = r.order_id
      join public.professional_profiles pp on pp.user_id = r.commerce_id
      join public.profiles pr on pr.id = r.client_id
      left join public.commerce_products p on p.id = r.product_id
     where (p_hidden is null or r.is_hidden = p_hidden)
       and (coalesce(btrim(p_q), '') = ''
         or o.number ilike '%' || btrim(p_q) || '%'
         or pp.business_name ilike '%' || btrim(p_q) || '%'
         or coalesce(pr.first_name, '') ilike '%' || btrim(p_q) || '%'
         or coalesce(pr.last_name, '') ilike '%' || btrim(p_q) || '%'
         or coalesce(p.title, '') ilike '%' || btrim(p_q) || '%'
         or coalesce(r.comment, '') ilike '%' || btrim(p_q) || '%')
     order by r.created_at desc
     limit 100
  ) x), '[]'::jsonb);
end $$;

create or replace function public.admin_set_commerce_review_hidden(
  p_id uuid,
  p_hidden boolean,
  p_note text default null
) returns text
language plpgsql security definer set search_path = public as $$
declare
  admin_id uuid;
begin
  admin_id := public.admin_begin('commerce');
  if p_hidden is null then raise exception 'État de modération invalide.'; end if;
  update public.commerce_reviews set is_hidden = p_hidden where id = p_id;
  if not found then raise exception 'Avis commerce introuvable.'; end if;
  perform public.admin_log(admin_id,
    case when p_hidden then 'commerce_review_hide' else 'commerce_review_show' end,
    'commerce_review', p_id::text,
    jsonb_build_object('note', nullif(btrim(coalesce(p_note, '')), '')));
  return 'ok';
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'admin_commerce_overview()',
    'admin_list_commerce_orders(text, text, integer)',
    'admin_commerce_order_detail(uuid)',
    'admin_list_commerce_reviews(boolean, text)',
    'admin_set_commerce_review_hidden(uuid, boolean, text)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
