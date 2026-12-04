-- 077 : Caisse des livreurs (argent encaissé / argent à remettre).
-- À chaque course livrée, on fige :
--   cash_collected : ce que le livreur a encaissé en espèces auprès du client
--       • commande boutique payée à la livraison : total de la commande
--       • commande boutique déjà payée en ligne : 0
--       • course directe d'un client : prix de la course
--       • course « 9adhia » (achats) : prix de la course + montant du ticket
--   cash_to_shop : ce que le livreur doit remettre à la boutique
--       = encaissé − prix de sa course (il garde son prix).
--       Négatif = la boutique doit payer le livreur (commande payée en ligne).
-- La boutique confirme « argent reçu » (ou « livreur payé ») : cash_settled_at.
-- La commission Houmti reste réglée par l'admin (066).

alter table public.delivery_jobs
  add column if not exists cash_collected numeric(10,3),
  add column if not exists cash_to_shop numeric(10,3),
  add column if not exists cash_settled_at timestamptz;

create or replace function public.trg_delivery_cash()
returns trigger language plpgsql security definer set search_path = public as $$
declare o commerce_orders; price numeric := coalesce(new.price_offer, 0);
begin
  if new.status <> 'delivered' or old.status = 'delivered' then return new; end if;
  if new.commerce_order_id is not null then
    select * into o from commerce_orders where id = new.commerce_order_id;
    if o.id is not null then
      new.cash_collected := case when o.payment_method = 'online' and o.payment_status = 'paid' then 0 else coalesce(o.total, 0) end;
      new.cash_to_shop := new.cash_collected - price;
      if new.cash_to_shop = 0 then new.cash_settled_at := now(); end if;
      return new;
    end if;
  end if;
  new.cash_collected := price + case when new.errand then coalesce(new.receipt_amount, 0) else 0 end;
  new.cash_to_shop := null;
  return new;
end $$;
drop trigger if exists delivery_cash on public.delivery_jobs;
create trigger delivery_cash before update of status on public.delivery_jobs
  for each row execute function public.trg_delivery_cash();

-- Courses déjà livrées : on calcule aussi (déjà réglées, pour ne pas créer de dettes anciennes)
update public.delivery_jobs j set
  cash_collected = case when j.commerce_order_id is not null then
      (select case when o.payment_method = 'online' and o.payment_status = 'paid' then 0 else coalesce(o.total, 0) end
         from commerce_orders o where o.id = j.commerce_order_id)
    else coalesce(j.price_offer, 0) + case when j.errand then coalesce(j.receipt_amount, 0) else 0 end end,
  cash_settled_at = coalesce(j.delivered_at, now())
 where j.status = 'delivered' and j.cash_collected is null;
update public.delivery_jobs j set cash_to_shop = j.cash_collected - coalesce(j.price_offer, 0)
 where j.status = 'delivered' and j.commerce_order_id is not null and j.cash_to_shop is null;

-- ---------------------------------------------------------------- Livreur : ma caisse
create or replace function public.driver_cash()
returns jsonb language sql stable security definer set search_path = public as $$
  with mine as (select j.*, o.commerce_id, o.number from delivery_jobs j
                  left join commerce_orders o on o.id = j.commerce_order_id
                 where j.driver_id = auth.uid() and j.status = 'delivered'),
  day0 as (select (date_trunc('day', now() at time zone 'Africa/Tunis') at time zone 'Africa/Tunis') t),
  shops as (
    select m.commerce_id,
           coalesce(pp.business_name, btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, ''))) as name,
           p.phone, sum(m.cash_to_shop) amount, count(*) jobs,
           jsonb_agg(jsonb_build_object('order', m.number, 'at', m.delivered_at, 'amount', m.cash_to_shop,
                                        'collected', m.cash_collected, 'price', m.price_offer) order by m.delivered_at) list
      from mine m
      join profiles p on p.id = m.commerce_id
      left join professional_profiles pp on pp.user_id = m.commerce_id
     where m.commerce_id is not null and m.cash_settled_at is null and coalesce(m.cash_to_shop, 0) <> 0
     group by m.commerce_id, pp.business_name, p.first_name, p.last_name, p.phone)
  select jsonb_build_object(
    'collected_today', coalesce((select sum(cash_collected) from mine, day0 where delivered_at >= day0.t), 0),
    'jobs_today', (select count(*) from mine, day0 where delivered_at >= day0.t),
    'earned_today', coalesce((select sum(price_offer) from mine, day0 where delivered_at >= day0.t), 0),
    'to_shops_total', coalesce((select sum(amount) filter (where amount > 0) from shops), 0),
    'from_shops_total', coalesce((select -sum(amount) filter (where amount < 0) from shops), 0),
    'commission_due', coalesce((select sum(commission) from mine where commission is not null and commission_settled_at is null), 0),
    'shops', coalesce((select jsonb_agg(jsonb_build_object('commerce_id', commerce_id, 'name', name, 'phone', phone,
                         'amount', amount, 'jobs', jobs, 'list', list) order by amount desc) from shops), '[]'::jsonb))
$$;
revoke all on function public.driver_cash() from public, anon;
grant execute on function public.driver_cash() to authenticated;

-- ---------------------------------------------------------------- Boutique : argent chez les livreurs
create or replace function public.commerce_driver_cash()
returns jsonb language sql stable security definer set search_path = public as $$
  with x as (
    select j.driver_id, j.cash_to_shop, j.delivered_at, o.number
      from delivery_jobs j join commerce_orders o on o.id = j.commerce_order_id
     where o.commerce_id = auth.uid() and j.status = 'delivered'
       and j.cash_settled_at is null and coalesce(j.cash_to_shop, 0) <> 0)
  select coalesce(jsonb_agg(jsonb_build_object(
           'driver_id', d.driver_id, 'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')),
           'phone', p.phone, 'amount', d.amount, 'jobs', d.jobs, 'orders', d.orders) order by d.amount desc), '[]'::jsonb)
    from (select driver_id, sum(cash_to_shop) amount, count(*) jobs,
                 jsonb_agg(jsonb_build_object('order', number, 'at', delivered_at, 'amount', cash_to_shop) order by delivered_at) orders
            from x group by driver_id) d
    join profiles p on p.id = d.driver_id
$$;
revoke all on function public.commerce_driver_cash() from public, anon;
grant execute on function public.commerce_driver_cash() to authenticated;

-- La boutique confirme : argent reçu du livreur (ou livreur payé si le solde est négatif)
create or replace function public.commerce_driver_cash_confirm(p_driver uuid)
returns numeric language plpgsql security definer set search_path = public as $$
declare total numeric; n int;
begin
  if auth.uid() is null then raise exception 'not_authenticated'; end if;
  with u as (
    update delivery_jobs j set cash_settled_at = now()
      from commerce_orders o
     where o.id = j.commerce_order_id and o.commerce_id = auth.uid() and j.driver_id = p_driver
       and j.status = 'delivered' and j.cash_settled_at is null and coalesce(j.cash_to_shop, 0) <> 0
    returning j.cash_to_shop)
  select coalesce(sum(cash_to_shop), 0), count(*) into total, n from u;
  if n = 0 then raise exception 'Rien à régler avec ce livreur.'; end if;
  perform public.notify(p_driver, 'driver_cash_settled', jsonb_build_object(
    'amount', total, 'jobs', n, 'owner_id', auth.uid(),
    'business', (select business_name from professional_profiles where user_id = auth.uid())));
  return total;
end $$;
revoke all on function public.commerce_driver_cash_confirm(uuid) from public, anon;
grant execute on function public.commerce_driver_cash_confirm(uuid) to authenticated;

-- ---------------------------------------------------------------- Admin : vue d'ensemble
create or replace function public.admin_driver_cash()
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('finance', false);
  return query
    select jsonb_build_object('user_id', j.driver_id,
             'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), 'phone', p.phone,
             'collected_7d', coalesce(sum(j.cash_collected) filter (where j.delivered_at > now() - interval '7 days'), 0),
             'to_shops', coalesce(sum(j.cash_to_shop) filter (where j.cash_settled_at is null and j.cash_to_shop > 0), 0),
             'from_shops', coalesce(-sum(j.cash_to_shop) filter (where j.cash_settled_at is null and j.cash_to_shop < 0), 0),
             'oldest', min(j.delivered_at) filter (where j.cash_settled_at is null and coalesce(j.cash_to_shop, 0) <> 0),
             'commission_due', coalesce(sum(j.commission) filter (where j.commission is not null and j.commission_settled_at is null), 0))
      from delivery_jobs j join profiles p on p.id = j.driver_id
     where j.status = 'delivered' and j.delivered_at > now() - interval '90 days'
     group by j.driver_id, p.first_name, p.last_name, p.phone
    having coalesce(sum(j.cash_to_shop) filter (where j.cash_settled_at is null), 0) <> 0
        or coalesce(sum(j.commission) filter (where j.commission is not null and j.commission_settled_at is null), 0) > 0
        or coalesce(sum(j.cash_collected) filter (where j.delivered_at > now() - interval '7 days'), 0) > 0
     order by coalesce(sum(j.cash_to_shop) filter (where j.cash_settled_at is null), 0) desc;
end $$;
revoke all on function public.admin_driver_cash() from public, anon;
grant execute on function public.admin_driver_cash() to authenticated;

-- Rappel quotidien : argent gardé plus de 24 h → la boutique et le livreur sont prévenus
create or replace function public.driver_cash_tick()
returns void language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in
    select j.driver_id, o.commerce_id, sum(j.cash_to_shop) amount
      from delivery_jobs j join commerce_orders o on o.id = j.commerce_order_id
     where j.status = 'delivered' and j.cash_settled_at is null and j.cash_to_shop > 0
       and j.delivered_at < now() - interval '24 hours'
     group by j.driver_id, o.commerce_id
  loop
    perform public.notify(r.driver_id, 'driver_cash_due', jsonb_build_object('amount', r.amount, 'owner_id', r.commerce_id,
      'business', (select business_name from professional_profiles where user_id = r.commerce_id)));
  end loop;
end $$;
revoke all on function public.driver_cash_tick() from public, anon, authenticated;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('houmti-driver-cash') where exists (select 1 from cron.job where jobname = 'houmti-driver-cash');
    perform cron.schedule('houmti-driver-cash', '40 8 * * *', 'select public.driver_cash_tick()');
  end if;
end $$;

-- Relevé de la semaine : ajoute l'argent encaissé
create or replace function public.driver_week_report(p_from date)
returns jsonb language sql stable security definer set search_path = public as $$
  with w as (select (p_from::timestamp at time zone 'Africa/Tunis') a, ((p_from + 7)::timestamp at time zone 'Africa/Tunis') b),
  j as (
    select dj.*, coalesce((
      select sum(public.geo_m(t.plat, t.plng, t.lat, t.lng)) / 1000
        from (select lat, lng, lag(lat) over (order by id) plat, lag(lng) over (order by id) plng
                from delivery_track where job_id = dj.id) t
       where t.plat is not null), 0) as track_km
      from delivery_jobs dj, w
     where dj.driver_id = auth.uid() and dj.status = 'delivered' and dj.delivered_at >= w.a and dj.delivered_at < w.b)
  select jsonb_build_object(
    'from', p_from, 'to', p_from + 6,
    'driver', (select btrim(coalesce(first_name, '') || ' ' || coalesce(last_name, '')) from profiles where id = auth.uid()),
    'vehicle', (select vehicle from driver_profiles where user_id = auth.uid()),
    'count', (select count(*) from j),
    'amount', coalesce((select sum(price_offer) from j), 0),
    'commission', coalesce((select sum(commission) from j), 0),
    'collected', coalesce((select sum(cash_collected) from j), 0),
    'to_shops', coalesce((select sum(cash_to_shop) from j where cash_to_shop is not null), 0),
    'km', round(coalesce((select sum(case when track_km > 0.05 then track_km else coalesce(distance_km, 0) end) from j), 0)::numeric, 1),
    'jobs', coalesce((select jsonb_agg(jsonb_build_object(
               'date', delivered_at, 'from', pickup_address, 'to', dropoff_address, 'price', price_offer,
               'commission', commission, 'collected', cash_collected,
               'km', round((case when track_km > 0.05 then track_km else coalesce(distance_km, 0) end)::numeric, 1),
               'order', (select number from commerce_orders o where o.id = commerce_order_id))
             order by delivered_at) from j), '[]'::jsonb))
$$;
