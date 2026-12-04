-- 084 : Admin — carte en direct (livreurs en ligne, courses en cours, commerces ouverts)
--       + résumé hebdomadaire des indicateurs (tableau de bord + notification le lundi matin).

create or replace function public.admin_live_map()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare now_tn timestamp := now() at time zone 'Africa/Tunis';
begin
  perform public.admin_begin('pros_read', false);
  return jsonb_build_object(
    'at', now(),
    'drivers', coalesce((select jsonb_agg(jsonb_build_object(
        'id', d.user_id, 'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), 'phone', p.phone,
        'vehicle', d.vehicle, 'lat', d.last_lat, 'lng', d.last_lng, 'at', d.last_loc_at,
        'busy', exists (select 1 from delivery_jobs j where j.driver_id = d.user_id and j.status in ('accepted', 'picked_up'))))
      from driver_profiles d join profiles p on p.id = d.user_id
     where d.status = 'approved' and d.is_online and d.last_lat is not null
       and d.last_loc_at > now() - interval '15 minutes'), '[]'::jsonb),
    'jobs', coalesce((select jsonb_agg(jsonb_build_object(
        'id', j.id, 'status', j.status, 'price', j.price_offer, 'created_at', j.created_at,
        'pickup', j.pickup_address, 'dropoff', j.dropoff_address,
        'plat', j.pickup_lat, 'plng', j.pickup_lng, 'dlat', j.dropoff_lat, 'dlng', j.dropoff_lng,
        'driver_lat', j.driver_lat, 'driver_lng', j.driver_lng,
        'driver', (select btrim(coalesce(first_name, '') || ' ' || coalesce(last_name, '')) from profiles where id = j.driver_id)))
      from delivery_jobs j
     where j.status in ('open', 'accepted', 'picked_up') and j.created_at > now() - interval '2 days'), '[]'::jsonb),
    'shops', coalesce((select jsonb_agg(jsonb_build_object(
        'id', pp.user_id, 'name', pp.business_name, 'kind', pp.account_kind, 'lat', pp.latitude, 'lng', pp.longitude,
        'open', exists (select 1 from availability_rules r where r.user_id = pp.user_id
                          and r.weekday = extract(isodow from now_tn)::int
                          and now_tn::time >= r.start_time and now_tn::time < r.end_time)))
      from professional_profiles pp
     where pp.status = 'approved' and pp.latitude is not null and pp.longitude is not null), '[]'::jsonb));
end $$;
revoke all on function public.admin_live_map() from public, anon;
grant execute on function public.admin_live_map() to authenticated;

-- Indicateurs d'une semaine (lundi → dimanche, heure de Tunis) comparés à la semaine d'avant
create or replace function public.kpi_week(p_start date)
returns jsonb language sql stable security definer set search_path = public as $$
  with w as (select (p_start::timestamp at time zone 'Africa/Tunis') a, ((p_start + 7)::timestamp at time zone 'Africa/Tunis') b)
  select jsonb_build_object(
    'start', p_start,
    'orders', (select count(*) from commerce_orders o, w where o.created_at >= w.a and o.created_at < w.b),
    'orders_done', (select count(*) from commerce_orders o, w where o.status = 'completed' and coalesce(o.completed_at, o.created_at) >= w.a and coalesce(o.completed_at, o.created_at) < w.b),
    'orders_cancelled', (select count(*) from commerce_orders o, w where o.status in ('cancelled', 'rejected') and o.created_at >= w.a and o.created_at < w.b),
    'revenue', coalesce((select sum(o.total) from commerce_orders o, w where o.status = 'completed' and coalesce(o.completed_at, o.created_at) >= w.a and coalesce(o.completed_at, o.created_at) < w.b), 0),
    'bookings', (select count(*) from bookings bk, w where bk.created_at >= w.a and bk.created_at < w.b),
    'deliveries', (select count(*) from delivery_jobs j, w where j.status = 'delivered' and j.delivered_at >= w.a and j.delivered_at < w.b),
    'delivery_min', (select round(avg(extract(epoch from (j.delivered_at - coalesce(j.accepted_at, j.created_at))) / 60)) from delivery_jobs j, w
                      where j.status = 'delivered' and j.delivered_at >= w.a and j.delivered_at < w.b and j.delivered_at > coalesce(j.accepted_at, j.created_at)),
    'commission', coalesce((select sum(j.commission) from delivery_jobs j, w where j.status = 'delivered' and j.delivered_at >= w.a and j.delivered_at < w.b), 0),
    'new_clients', (select count(*) from profiles p, w where p.role = 'client' and p.created_at >= w.a and p.created_at < w.b),
    'new_pros', (select count(*) from profiles p, w where p.role = 'professional' and p.created_at >= w.a and p.created_at < w.b),
    'new_drivers', (select count(*) from profiles p, w where p.role = 'driver' and p.created_at >= w.a and p.created_at < w.b),
    'active_users', (select count(distinct u.user_id) from user_activity_days u where u.day >= p_start and u.day < p_start + 7),
    'disputes', (select count(*) from commerce_support_cases c, w where c.created_at >= w.a and c.created_at < w.b),
    'escalated', (select count(*) from commerce_support_cases c where c.status = 'escalated'))
$$;
revoke all on function public.kpi_week(date) from public, anon, authenticated;

create or replace function public.admin_weekly_kpi()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare wk date := (date_trunc('week', now() at time zone 'Africa/Tunis'))::date;
begin
  perform public.admin_begin('dashboard', false);
  return jsonb_build_object('this_week', public.kpi_week(wk), 'last_week', public.kpi_week(wk - 7), 'week_before', public.kpi_week(wk - 14));
end $$;
revoke all on function public.admin_weekly_kpi() from public, anon;
grant execute on function public.admin_weekly_kpi() to authenticated;

-- Lundi matin : résumé de la semaine passée envoyé aux administrateurs
create or replace function public.admin_weekly_kpi_tick()
returns void language plpgsql security definer set search_path = public as $$
declare wk date := (date_trunc('week', now() at time zone 'Africa/Tunis'))::date - 7; k jsonb; a record;
begin
  k := public.kpi_week(wk);
  for a in select id from profiles where role::text in ('admin_main', 'admin_ops', 'admin_finance') and is_active loop
    perform public.notify(a.id, 'admin_weekly_kpi', jsonb_build_object('start', wk, 'orders', k->'orders', 'revenue', k->'revenue',
      'deliveries', k->'deliveries', 'new_clients', k->'new_clients', 'escalated', k->'escalated'));
  end loop;
end $$;
revoke all on function public.admin_weekly_kpi_tick() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('houmti-weekly-kpi') where exists (select 1 from cron.job where jobname = 'houmti-weekly-kpi');
    perform cron.schedule('houmti-weekly-kpi', '20 7 * * 1', 'select public.admin_weekly_kpi_tick()');
  end if;
end $$;
