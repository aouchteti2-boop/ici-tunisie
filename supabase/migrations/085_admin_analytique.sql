-- 085 : Tableau de bord admin avancé
--  admin_analytics(p_days) : indicateurs de la période + comparaison avec la période d'avant,
--    séries par jour, entonnoir des commandes, carte de chaleur jour × heure, modes de paiement,
--    top commerces / produits / livreurs / catégories, gouvernorats, cohortes de fidélité,
--    répartition des durées de livraison.
--  admin_alerts() : tout ce qui demande une action maintenant.

create or replace function public.analytics_kpi(p_a timestamptz, p_b timestamptz)
returns jsonb language sql stable security definer set search_path = public as $$
  with o as (select * from commerce_orders where created_at >= p_a and created_at < p_b),
  done as (select * from commerce_orders where status = 'completed' and coalesce(completed_at, created_at) >= p_a and coalesce(completed_at, created_at) < p_b),
  cl as (select client_id, count(*) n from o where client_id is not null group by client_id),
  j as (select * from delivery_jobs where status = 'delivered' and delivered_at >= p_a and delivered_at < p_b)
  select jsonb_build_object(
    'gmv', coalesce((select sum(total) from done), 0),
    'orders', (select count(*) from o),
    'completed', (select count(*) from done),
    'cancelled', (select count(*) from o where status in ('cancelled', 'rejected')),
    'aov', coalesce((select round(avg(total), 3) from done), 0),
    'completion_rate', coalesce((select round(100.0 * count(*) filter (where status = 'completed') / nullif(count(*) filter (where status in ('completed', 'cancelled', 'rejected')), 0), 1) from o), 0),
    'cancel_rate', coalesce((select round(100.0 * count(*) filter (where status in ('cancelled', 'rejected')) / nullif(count(*), 0), 1) from o), 0),
    'buyers', (select count(*) from cl),
    'repeat_rate', coalesce((select round(100.0 * count(*) filter (where n >= 2) / nullif(count(*), 0), 1) from cl), 0),
    'online_share', coalesce((select round(100.0 * count(*) filter (where payment_method = 'online' and payment_status = 'paid') / nullif(count(*), 0), 1) from done), 0),
    'new_clients', (select count(*) from profiles where role = 'client' and created_at >= p_a and created_at < p_b),
    'new_pros', (select count(*) from profiles where role = 'professional' and created_at >= p_a and created_at < p_b),
    'new_drivers', (select count(*) from profiles where role = 'driver' and created_at >= p_a and created_at < p_b),
    'active_users', (select count(distinct user_id) from user_activity_days where day >= (p_a at time zone 'Africa/Tunis')::date and day < (p_b at time zone 'Africa/Tunis')::date),
    'deliveries', (select count(*) from j),
    'delivery_min', (select round(avg(extract(epoch from (delivered_at - coalesce(accepted_at, created_at))) / 60)) from j where delivered_at > coalesce(accepted_at, created_at)),
    'commission', coalesce((select sum(commission) from j), 0),
    'bookings', (select count(*) from bookings where created_at >= p_a and created_at < p_b),
    'disputes', (select count(*) from commerce_support_cases where created_at >= p_a and created_at < p_b),
    'response_min', (select round(avg(extract(epoch from (first_responded_at - created_at)) / 60)) from o where first_responded_at is not null))
$$;
revoke all on function public.analytics_kpi(timestamptz, timestamptz) from public, anon, authenticated;

create or replace function public.admin_analytics(p_days int default 30)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  d int := least(greatest(coalesce(p_days, 30), 7), 365);
  b timestamptz := now();
  a timestamptz := now() - make_interval(days => d);
  a0 timestamptz := now() - make_interval(days => 2 * d);
  r jsonb;
begin
  perform public.admin_begin('dashboard', false);
  with o as (select o.*, (o.created_at at time zone 'Africa/Tunis') tn from commerce_orders o where o.created_at >= a and o.created_at < b),
  done as (select * from o where status = 'completed'),
  days as (select generate_series((a at time zone 'Africa/Tunis')::date, (b at time zone 'Africa/Tunis')::date, interval '1 day')::date as dy)
  select jsonb_build_object(
    'period', jsonb_build_object('days', d, 'from', a, 'to', b),
    'kpi', public.analytics_kpi(a, b),
    'prev', public.analytics_kpi(a0, a),
    'daily', (select jsonb_agg(jsonb_build_object(
        'day', x.dy,
        'orders', (select count(*) from o where tn::date = x.dy),
        'completed', (select count(*) from done where tn::date = x.dy),
        'gmv', coalesce((select sum(total) from done where tn::date = x.dy), 0),
        'new_users', (select count(*) from profiles p where (p.created_at at time zone 'Africa/Tunis')::date = x.dy),
        'deliveries', (select count(*) from delivery_jobs j where j.status = 'delivered' and (j.delivered_at at time zone 'Africa/Tunis')::date = x.dy),
        'active', (select count(*) from user_activity_days u where u.day = x.dy)) order by x.dy) from days x),
    'funnel', jsonb_build_object(
        'created', (select count(*) from o),
        'accepted', (select count(*) from o where status not in ('pending', 'rejected') or first_responded_at is not null and status <> 'rejected'),
        'ready', (select count(*) from o where status in ('ready', 'picked_up', 'on_the_way', 'completed')),
        'completed', (select count(*) from done),
        'rejected', (select count(*) from o where status = 'rejected'),
        'cancelled', (select count(*) from o where status = 'cancelled')),
    'heat', (select coalesce(jsonb_agg(jsonb_build_object('dow', dw, 'hour', hr, 'n', n)), '[]'::jsonb)
               from (select extract(isodow from tn)::int dw, extract(hour from tn)::int hr, count(*) n from o group by 1, 2) h),
    'payments', (select coalesce(jsonb_agg(jsonb_build_object('method', m, 'n', n, 'amount', s)), '[]'::jsonb)
               from (select coalesce(case when payment_method = 'online' and payment_status = 'paid' then 'online' else payment_method end, 'unknown') m,
                            count(*) n, coalesce(sum(total), 0) s from done group by 1) p),
    'fulfillment', (select coalesce(jsonb_agg(jsonb_build_object('kind', fulfillment, 'n', n)), '[]'::jsonb)
               from (select fulfillment, count(*) n from o group by 1) f),
    'top_shops', (select coalesce(jsonb_agg(x order by (x->>'gmv')::numeric desc), '[]'::jsonb) from (
        select jsonb_build_object('id', o.commerce_id, 'name', coalesce(pp.business_name, '—'),
          'gov', (select name_fr from governorates g where g.id = pp.governorate_id),
          'orders', count(*), 'gmv', coalesce(sum(o.total) filter (where o.status = 'completed'), 0),
          'aov', coalesce(round(avg(o.total) filter (where o.status = 'completed'), 3), 0),
          'cancel_rate', round(100.0 * count(*) filter (where o.status in ('cancelled', 'rejected')) / nullif(count(*), 0), 1),
          'response_min', round(avg(extract(epoch from (o.first_responded_at - o.created_at)) / 60)),
          'rating', (select round(avg(rv.rating), 1) from commerce_reviews rv where rv.commerce_id = o.commerce_id and not rv.is_hidden),
          'buyers', count(distinct o.client_id)) x
          from o left join professional_profiles pp on pp.user_id = o.commerce_id
         group by o.commerce_id, pp.business_name, pp.governorate_id
         order by coalesce(sum(o.total) filter (where o.status = 'completed'), 0) desc limit 15) t),
    'top_products', (select coalesce(jsonb_agg(x order by (x->>'revenue')::numeric desc), '[]'::jsonb) from (
        select jsonb_build_object('title', it->>'title', 'shop', max(pp.business_name),
          'qty', sum(coalesce((it->>'quantity')::numeric, 0)), 'revenue', sum(coalesce((it->>'total')::numeric, 0)), 'orders', count(distinct d2.id)) x
          from done d2 cross join lateral jsonb_array_elements(d2.items) it
          left join professional_profiles pp on pp.user_id = d2.commerce_id
         group by coalesce(it->>'product_id', it->>'title'), it->>'title'
         order by sum(coalesce((it->>'total')::numeric, 0)) desc limit 15) t),
    'top_drivers', (select coalesce(jsonb_agg(x order by (x->>'jobs')::int desc), '[]'::jsonb) from (
        select jsonb_build_object('id', j.driver_id, 'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')),
          'vehicle', dp.vehicle, 'jobs', count(*), 'earned', coalesce(sum(j.price_offer), 0),
          'avg_min', round(avg(extract(epoch from (j.delivered_at - coalesce(j.accepted_at, j.created_at))) / 60) filter (where j.delivered_at > coalesce(j.accepted_at, j.created_at)))),
          'rating', case when dp.rating_count > 0 then round(dp.rating_sum::numeric / dp.rating_count, 1) end,
          'cash_held', coalesce((select sum(z.cash_to_shop) from delivery_jobs z where z.driver_id = j.driver_id and z.cash_settled_at is null and z.cash_to_shop > 0), 0)) x
          from delivery_jobs j join profiles p on p.id = j.driver_id left join driver_profiles dp on dp.user_id = j.driver_id
         where j.status = 'delivered' and j.delivered_at >= a
         group by j.driver_id, p.first_name, p.last_name, dp.vehicle, dp.rating_sum, dp.rating_count
         order by count(*) desc limit 15) t),
    'governorates', (select coalesce(jsonb_agg(x order by (x->>'gmv')::numeric desc), '[]'::jsonb) from (
        select jsonb_build_object('name', g.name_fr,
          'orders', count(o.id), 'gmv', coalesce(sum(o.total) filter (where o.status = 'completed'), 0),
          'buyers', count(distinct o.client_id),
          'shops', (select count(*) from professional_profiles z where z.governorate_id = g.id and z.status = 'approved')) x
          from governorates g
          left join professional_profiles pp on pp.governorate_id = g.id
          left join o on o.commerce_id = pp.user_id
         group by g.id, g.name_fr
        having count(o.id) > 0 or (select count(*) from professional_profiles z where z.governorate_id = g.id and z.status = 'approved') > 0) t),
    'categories', (select coalesce(jsonb_agg(x order by (x->>'gmv')::numeric desc), '[]'::jsonb) from (
        select jsonb_build_object('name', c.name_fr, 'orders', count(distinct o.id), 'gmv', coalesce(sum(o.total) filter (where o.status = 'completed'), 0)) x
          from o
          join lateral (select pc.category_id from professional_categories pc where pc.user_id = o.commerce_id limit 1) pc on true
          join categories c on c.id = pc.category_id
         group by c.id, c.name_fr order by 1 desc limit 12) t),
    'delivery_dist', (select jsonb_build_object(
        'lt20', count(*) filter (where m < 20), 'b20_30', count(*) filter (where m >= 20 and m < 30),
        'b30_45', count(*) filter (where m >= 30 and m < 45), 'b45_60', count(*) filter (where m >= 45 and m < 60), 'gt60', count(*) filter (where m >= 60))
        from (select extract(epoch from (delivered_at - coalesce(accepted_at, created_at))) / 60 m from delivery_jobs
               where status = 'delivered' and delivered_at >= a and delivered_at > coalesce(accepted_at, created_at)) dd),
    'cohorts', (select coalesce(jsonb_agg(x order by x->>'month'), '[]'::jsonb) from (
        with firsts as (select client_id, date_trunc('month', min(created_at at time zone 'Africa/Tunis'))::date m0
                          from commerce_orders where client_id is not null and status <> 'rejected' group by client_id),
        acts as (select distinct client_id, date_trunc('month', created_at at time zone 'Africa/Tunis')::date m
                   from commerce_orders where client_id is not null and status <> 'rejected')
        select jsonb_build_object('month', f.m0, 'size', count(distinct f.client_id),
          'r', jsonb_build_array(
            round(100.0 * count(distinct a1.client_id) filter (where a1.m = (f.m0 + interval '1 month')::date) / count(distinct f.client_id)),
            round(100.0 * count(distinct a1.client_id) filter (where a1.m = (f.m0 + interval '2 month')::date) / count(distinct f.client_id)),
            round(100.0 * count(distinct a1.client_id) filter (where a1.m = (f.m0 + interval '3 month')::date) / count(distinct f.client_id)),
            round(100.0 * count(distinct a1.client_id) filter (where a1.m = (f.m0 + interval '4 month')::date) / count(distinct f.client_id)),
            round(100.0 * count(distinct a1.client_id) filter (where a1.m = (f.m0 + interval '5 month')::date) / count(distinct f.client_id)))) x
          from firsts f left join acts a1 on a1.client_id = f.client_id
         where f.m0 >= (date_trunc('month', now() at time zone 'Africa/Tunis') - interval '6 month')::date
         group by f.m0) t)
  ) into r
  from (select 1) one;
  return r;
end $$;
revoke all on function public.admin_analytics(int) from public, anon;
grant execute on function public.admin_analytics(int) to authenticated;

create or replace function public.admin_alerts()
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('dashboard', false);
  return jsonb_build_object(
    'pros_pending', (select count(*) from professional_profiles where status = 'pending'),
    'drivers_pending', (select count(*) from driver_profiles where status = 'pending'),
    'disputes_escalated', (select count(*) from commerce_support_cases where status = 'escalated'),
    'support_open_48h', (select count(*) from commerce_support_cases where status = 'open' and created_at < now() - interval '48 hours'),
    'orders_waiting', (select count(*) from commerce_orders where status = 'pending' and created_at < now() - interval '30 minutes' and created_at > now() - interval '2 days'),
    'jobs_unassigned', (select count(*) from delivery_jobs where status = 'open' and created_at < now() - interval '15 minutes' and created_at > now() - interval '1 day'),
    'jobs_stuck', (select count(*) from delivery_jobs where status in ('accepted', 'picked_up') and coalesce(picked_at, accepted_at, created_at) < now() - interval '6 hours'),
    'cash_held_48h', (select count(distinct driver_id) from delivery_jobs where cash_settled_at is null and cash_to_shop > 0 and delivered_at < now() - interval '48 hours'),
    'cash_held_amount', coalesce((select sum(cash_to_shop) from delivery_jobs where cash_settled_at is null and cash_to_shop > 0 and delivered_at < now() - interval '48 hours'), 0),
    'statements_due', (select count(*) from driver_statements where status = 'due'),
    'statements_due_amount', coalesce((select sum(commission) from driver_statements where status = 'due'), 0),
    'drivers_online', (select count(*) from driver_profiles where is_online and status = 'approved' and last_loc_at > now() - interval '15 minutes'),
    'drivers_no_push', (select count(*) from driver_profiles d where d.status = 'approved' and not exists (select 1 from device_tokens t where t.user_id = d.user_id)),
    'docs_expiring', (select count(*) from driver_profiles where status = 'approved' and license_expires is not null and license_expires < (now() + interval '30 days')::date));
end $$;
revoke all on function public.admin_alerts() from public, anon;
grant execute on function public.admin_alerts() to authenticated;
