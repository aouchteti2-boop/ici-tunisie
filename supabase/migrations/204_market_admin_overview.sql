-- 204 : LENA nouvelle app — données du nouveau tableau de bord admin (maquette validée le 1er janvier 2027).
-- Chiffres du jour, 30 derniers jours, colis en direct, part LENA due par société, alertes.
-- Date de livraison d'un colis = sa dernière mise à jour quand il est « delivered » (approximation).

create or replace function mk.admin_overview_data(p_days integer default 30)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $function$
  with d as (select greatest(7, least(coalesce(p_days, 30), 90)) n),
  days as (select generate_series(current_date - ((select n from d) - 1), current_date, interval '1 day')::date as dd),
  ord as (select created_at::date as dd, count(*) n from mk.orders where created_at >= current_date - (select n from d) group by 1),
  liv as (select updated_at::date as dd, count(*) n, coalesce(sum(lena_share), 0) lena
            from mk.orders where status = 'delivered' and updated_at >= current_date - (select n from d) group by 1),
  ref7 as (select count(*) filter (where status in ('refused', 'returning', 'returned')) r, count(*) filter (where status = 'delivered') ok
             from mk.orders where updated_at >= now() - interval '7 days')
  select jsonb_build_object(
    'kpi', jsonb_build_object(
      'orders_today', (select count(*) from mk.orders where created_at::date = current_date),
      'orders_yday', (select count(*) from mk.orders where created_at::date = current_date - 1),
      'delivered_today', coalesce((select n from liv where dd = current_date), 0),
      'delivered_yday', coalesce((select n from liv where dd = current_date - 1), 0),
      'lena_today', coalesce((select lena from liv where dd = current_date), 0),
      'refusal_rate_7d', (select case when r + ok = 0 then 0 else round(100.0 * r / (r + ok)) end from ref7),
      'merchants_new_7d', (select count(*) from mk.merchants where created_at >= now() - interval '7 days'),
      'merchants_pending', (select count(*) from mk.merchants where status in ('pending', 'under_review'))),
    'series', (select coalesce(jsonb_agg(jsonb_build_object('day', x.dd, 'orders', coalesce(o.n, 0), 'lena', coalesce(l.lena, 0)) order by x.dd), '[]')
                 from days x left join ord o on o.dd = x.dd left join liv l on l.dd = x.dd),
    'pipeline', jsonb_build_object(
      'at_merchant', (select count(*) from mk.orders where status in ('pending_merchant', 'accepted')),
      'no_company', (select count(*) from mk.orders where status = 'awaiting_assignment'),
      'in_delivery', (select count(*) from mk.orders where status in ('assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')),
      'delivered_today', coalesce((select n from liv where dd = current_date), 0),
      'refused_today', (select count(*) from mk.orders where status in ('refused', 'returning', 'returned', 'failed') and updated_at::date = current_date)),
    'companies', (select coalesce(jsonb_agg(mk.company_lena_state(c.id) || jsonb_build_object('company_id', c.id, 'name', c.name) order by c.name), '[]')
                    from mk.companies c where c.status = 'approved'),
    'alerts', jsonb_build_object(
      'merchants_refusals', (select coalesce(jsonb_agg(jsonb_build_object('id', z.merchant_id, 'name', m.name, 'n', z.n) order by z.n desc), '[]') from
                              (select o.merchant_id, count(*) n from mk.refusals r join mk.orders o on o.id = r.order_id
                                where r.created_at >= now() - interval '7 days' group by 1 having count(*) >= 3 order by 2 desc limit 5) z
                              join mk.merchants m on m.id = z.merchant_id),
      'phones_multi_blocked', (select count(*) from (select phone8 from mk.merchant_blocks where phone8 is not null group by 1 having count(distinct merchant_id) >= 2) q),
      'errors_today', (select count(*) from mk.client_errors where at::date = current_date)))
$function$;
revoke execute on function mk.admin_overview_data(integer) from public, anon, authenticated;

create or replace function public.mk_admin_overview(p_days integer default 30)
 returns jsonb language plpgsql stable security definer set search_path to 'mk', 'public'
as $function$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return mk.admin_overview_data(p_days);
end $function$;
revoke execute on function public.mk_admin_overview(integer) from public, anon;
grant execute on function public.mk_admin_overview(integer) to authenticated, service_role;
