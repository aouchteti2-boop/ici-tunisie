-- Tableau de bord de la société de livraison (maquette approuvée le 1er janvier 2027).
-- Lecture seule : ne change aucune donnée.
create or replace function mk.company_overview_data(p_company uuid, p_days int default 30)
returns jsonb language sql stable security definer set search_path = mk, public as $$
  with o as (select * from mk.orders where company_id = p_company),
  liv as (select coalesce(cod_collected_at, updated_at)::date dd, count(*) n, coalesce(sum(delivery_fee - coalesce(lena_share, 0)), 0) gain
            from o where status = 'delivered' group by 1),
  ref7 as (select count(*) filter (where status in ('refused', 'failed', 'returning', 'returned')) r,
                  count(*) filter (where status in ('delivered', 'refused', 'failed', 'returning', 'returned')) t
             from o where updated_at > now() - interval '7 days')
  select jsonb_build_object(
    'kpi', jsonb_build_object(
      'offers', (select count(*) from mk.orders x, mk.companies c where c.id = p_company and x.status = 'awaiting_assignment'
                   and mk.company_eligible(c, x) and not exists (select 1 from mk.offer_declines d where d.order_id = x.id and d.company_id = c.id)),
      'transit', (select count(*) from o where status in ('picked_up', 'in_transit', 'out_for_delivery')),
      'drivers_on_road', (select count(distinct driver_id) from o where status in ('picked_up', 'in_transit', 'out_for_delivery')),
      'delivered_today', coalesce((select n from liv where dd = current_date), 0),
      'delivered_yday', coalesce((select n from liv where dd = current_date - 1), 0),
      'gains_today', coalesce((select gain from liv where dd = current_date), 0),
      'refused_today', (select count(*) from o where status in ('refused', 'failed', 'returning', 'returned') and updated_at::date = current_date),
      'refusal_rate_7d', (select case when t = 0 then 0 else round(r * 100.0 / t) end from ref7)),
    'todo', jsonb_build_object(
      'not_picked', (select count(*) from o where status in ('assigned_company', 'assigned_driver') and updated_at < now() - interval '3 hours'),
      'no_driver', (select count(*) from o where status = 'assigned_company'),
      'returning', (select count(*) from o where status = 'returning')),
    'pipeline', jsonb_build_object(
      'to_pickup', (select count(*) from o where status = 'assigned_driver'),
      'no_driver', (select count(*) from o where status = 'assigned_company'),
      'in_delivery', (select count(*) from o where status in ('picked_up', 'in_transit', 'out_for_delivery')),
      'delivered_today', coalesce((select n from liv where dd = current_date), 0),
      'refused_today', (select count(*) from o where status in ('refused', 'failed', 'returning', 'returned') and updated_at::date = current_date)),
    'money', jsonb_build_object(
      'lena', mk.company_lena_state(p_company),
      'cod_today', (select coalesce(sum(cod_collected), 0) from o where cod_collected_at::date = current_date)),
    'drivers', (select coalesce(jsonb_agg(jsonb_build_object('name', cm.name, 'active', cm.active,
        'current', (select count(*) from o where o.driver_id = cm.user_id and o.status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')),
        'today', (select count(*) from o where o.driver_id = cm.user_id and o.status = 'delivered' and coalesce(o.cod_collected_at, o.updated_at)::date = current_date))
        order by cm.active desc, cm.name), '[]')
        from mk.company_members cm where cm.company_id = p_company and cm.role = 'driver'),
    'series', (select coalesce(jsonb_agg(jsonb_build_object('day', g::date, 'n', coalesce(l.n, 0), 'gain', coalesce(l.gain, 0)) order by g), '[]')
                 from generate_series(current_date - (p_days - 1), current_date, interval '1 day') g
                 left join liv l on l.dd = g::date))
$$;
revoke all on function mk.company_overview_data(uuid, int) from public, anon, authenticated;

create or replace function public.mk_company_overview()
returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare c uuid := mk.my_company('manager');
begin
  if c is null then raise exception 'Réservé aux sociétés de livraison.'; end if;
  return mk.company_overview_data(c, 30);
end $$;
revoke all on function public.mk_company_overview() from public, anon;
grant execute on function public.mk_company_overview() to authenticated;
