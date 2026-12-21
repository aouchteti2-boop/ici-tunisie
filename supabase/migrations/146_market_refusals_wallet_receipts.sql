-- LENA (nouvelle app) :
-- 1. Blocage après 3 refus : le client est prévenu avant (dernier avertissement) et quand il est bloqué, l'admin aussi ;
--    le blocage vaut aussi pour l'achat depuis un lien.
-- 2. Fiche client pour le commerçant : verdict clair (fiable / nouveau / à risque / bloqué).
-- 3. Livreur : son espace « Mon compte » (livraisons, argent encaissé, argent encore en poche, gains, reçus).
-- 4. Société : reçu numéroté pour chaque remise d'argent d'un livreur, et la liste de tout ce qui n'est pas encore remis.

-- ------------------------------------------------------------------ 1. Refus
create or replace function mk.refusal_count(p_client uuid, p_phone8 text) returns int language sql stable security definer set search_path = mk, public as $$
  select count(*)::int from mk.refusals r
   where r.status = 'counted' and r.created_at > now() - make_interval(days => mk.setting_num('protection', 'window_days', 90)::int)
     and (r.client_id = p_client or (p_phone8 is not null and r.phone8 = p_phone8))
$$;

create or replace function mk.orders_after_refusal() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare n int; lim int := mk.setting_num('protection', 'refusal_limit', 3)::int; added boolean := false;
begin
  if new.status in ('refused', 'failed') and old.status is distinct from new.status
     and (new.status = 'refused' or coalesce(new.reason, '') in ('absent', 'no_answer', 'refused_door'))
     and coalesce(new.reason, '') not in ('wrong_address', 'damaged', 'not_as_described') then
    insert into mk.refusals (order_id, client_id, phone8, reason) values (new.id, new.client_id, new.phone8, new.reason)
    on conflict (order_id) do nothing;
    added := found;
  end if;
  if added and lim > 0 then
    n := mk.refusal_count(new.client_id, new.phone8);
    if n >= lim then
      perform mk.notify(new.client_id, 'refusal_blocked', jsonb_build_object('n', n, 'limit', lim, 'order_id', new.id, 'number', new.number));
      perform mk.notify_admins('refusal_blocked', jsonb_build_object('n', n, 'number', new.number, 'customer', new.customer_name, 'phone', new.phone));
    elsif n = lim - 1 then
      perform mk.notify(new.client_id, 'refusal_warning', jsonb_build_object('n', n, 'limit', lim, 'order_id', new.id, 'number', new.number));
    end if;
  end if;
  return new;
end $$;

create or replace function mk.trg_request_refusal_check() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare n int := mk.refusal_count(new.client_id, mk.phone8(new.phone)); lim int := mk.setting_num('protection', 'refusal_limit', 3)::int;
begin
  if lim > 0 and n >= lim then
    raise exception 'Commandes suspendues : % colis refusés récemment. Vous pouvez faire un recours depuis Profil > Ma fiabilité.', n;
  end if;
  return new;
end $$;
drop trigger if exists mk_requests_refusal_check on mk.product_requests;
create trigger mk_requests_refusal_check before insert on mk.product_requests for each row execute function mk.trg_request_refusal_check();

-- ------------------------------------------------------------------ 2. Fiche client
create or replace function public.mk_client_reliability(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders; a mk.accounts; r jsonb; n int; lim int := mk.setting_num('protection', 'refusal_limit', 3)::int; blocked boolean;
begin
  select * into o from mk.orders where id = p_order;
  if o.id is null or (o.merchant_id is distinct from mk.my_merchant() and not mk.staff_can('any')) then return null; end if;
  select * into a from mk.accounts where user_id = o.client_id;
  n := mk.refusal_count(o.client_id, o.phone8);
  blocked := a.blocked_at is not null or (lim > 0 and n >= lim);
  select jsonb_build_object('orders', count(*), 'delivered', count(*) filter (where status = 'delivered'),
     'refused', count(*) filter (where status in ('refused', 'failed')), 'cancelled', count(*) filter (where status = 'cancelled'),
     'with_you', count(*) filter (where merchant_id = o.merchant_id),
     'phone_checked', a.phone_checked_at is not null,
     'first_order', count(*) filter (where status = 'delivered') = 0)
    into r from mk.orders where phone8 = o.phone8 or client_id = o.client_id;
  return r || jsonb_build_object('refusals', n, 'limit', lim, 'blocked', blocked,
    'level', case when blocked then 'blocked'
                  when n > 0 or (r->>'refused')::int >= 2 then 'risky'
                  when (r->>'delivered')::int = 0 then 'new'
                  else 'reliable' end);
end $$;

-- ------------------------------------------------------------------ 3. Livreur : mon compte
alter table mk.company_members add column if not exists pay_per_delivery numeric;

create or replace function public.mk_company_driver_rate(p_user uuid, p_rate numeric) returns void language plpgsql security definer set search_path = mk, public as $$
declare c uuid := mk.my_company('manager');
begin
  if c is null then raise exception 'Réservé au responsable de la société.'; end if;
  if p_rate is not null and (p_rate < 0 or p_rate > 1000) then raise exception 'Montant invalide.'; end if;
  update mk.company_members set pay_per_delivery = p_rate where company_id = c and user_id = p_user and role = 'driver';
  if not found then raise exception 'Livreur introuvable.'; end if;
end $$;

create or replace function public.mk_driver_wallet(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare cm mk.company_members; uid uuid := auth.uid(); today date := (now() at time zone 'Africa/Tunis')::date;
        since date := today - greatest(1, least(coalesce(p_days, 30), 365));
begin
  select * into cm from mk.company_members where user_id = uid and role = 'driver' and active order by created_at desc limit 1;
  if cm.user_id is null then raise exception 'Réservé aux livreurs.'; end if;
  return jsonb_build_object(
    'company', (select name from mk.companies where id = cm.company_id),
    'company_phone', (select phone from mk.companies where id = cm.company_id),
    'rate', cm.pay_per_delivery,
    'today', (select jsonb_build_object('delivered', count(*), 'collected', coalesce(sum(cod_collected), 0)) from mk.orders
               where driver_id = uid and company_id = cm.company_id and status = 'delivered' and (cod_collected_at at time zone 'Africa/Tunis')::date = today),
    'in_progress', (select count(*) from mk.orders where driver_id = uid and company_id = cm.company_id
                     and status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')),
    'period', (select jsonb_build_object(
        'delivered', count(*) filter (where status = 'delivered'),
        'refused', count(*) filter (where status in ('refused', 'failed')),
        'returned', count(*) filter (where status in ('returning', 'returned')),
        'collected', coalesce(sum(cod_collected) filter (where status = 'delivered'), 0),
        'earnings', case when cm.pay_per_delivery is null then null else count(*) filter (where status = 'delivered') * cm.pay_per_delivery end)
      from mk.orders where driver_id = uid and company_id = cm.company_id and (updated_at at time zone 'Africa/Tunis')::date > since),
    'days', (select coalesce(jsonb_agg(jsonb_build_object('day', x.day, 'parcels', x.n, 'collected', x.cod, 'handed', dc.amount,
                 'confirmed_at', dc.confirmed_at, 'receipt_no', dc.receipt_no,
                 'left', greatest(x.cod - coalesce(dc.amount, 0), 0)) order by x.day desc), '[]')
             from (select (cod_collected_at at time zone 'Africa/Tunis')::date as day, count(*) n, coalesce(sum(cod_collected), 0) cod
                     from mk.orders where driver_id = uid and company_id = cm.company_id and status = 'delivered' and cod_collected_at is not null
                      and (cod_collected_at at time zone 'Africa/Tunis')::date > since group by 1) x
             left join mk.driver_cash dc on dc.company_id = cm.company_id and dc.driver_id = uid and dc.day = x.day),
    'held', (select coalesce(sum(greatest(x.cod - coalesce(dc.amount, 0), 0)), 0)
             from (select (cod_collected_at at time zone 'Africa/Tunis')::date as day, coalesce(sum(cod_collected), 0) cod
                     from mk.orders where driver_id = uid and company_id = cm.company_id and status = 'delivered' and cod_collected_at is not null
                      and cod_collected_at > now() - interval '90 days' group by 1) x
             left join mk.driver_cash dc on dc.company_id = cm.company_id and dc.driver_id = uid and dc.day = x.day),
    'recent', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'number', number, 'status', status, 'city', city, 'governorate', governorate,
                   'cod', cod_collected, 'at', updated_at) order by updated_at desc), '[]')
               from (select * from mk.orders where driver_id = uid and company_id = cm.company_id order by updated_at desc limit 30) z));
end $$;

-- ------------------------------------------------------------------ 4. Reçus de remise d'argent
create sequence if not exists mk.cash_receipt_seq start 1001;
alter table mk.driver_cash add column if not exists receipt_no bigint;
alter table mk.driver_cash add column if not exists orders jsonb;

create or replace function public.mk_company_cash_confirm(p_driver uuid, p_day date, p_amount numeric) returns void language plpgsql security definer set search_path = mk, public as $$
declare c uuid := mk.my_company('manager'); exp numeric; lst jsonb; no bigint;
begin
  if c is null then raise exception 'Réservé au responsable de la société.'; end if;
  if p_amount is null or p_amount < 0 then raise exception 'Montant invalide.'; end if;
  if not exists (select 1 from mk.company_members where company_id = c and user_id = p_driver and role = 'driver') then raise exception 'Livreur introuvable.'; end if;
  select coalesce(sum(cod_collected), 0), coalesce(jsonb_agg(jsonb_build_object('number', number, 'customer', customer_name, 'city', city, 'cod', cod_collected) order by cod_collected_at), '[]')
    into exp, lst from mk.orders
   where company_id = c and driver_id = p_driver and status = 'delivered' and (cod_collected_at at time zone 'Africa/Tunis')::date = p_day;
  select receipt_no into no from mk.driver_cash where company_id = c and driver_id = p_driver and day = p_day;
  no := coalesce(no, nextval('mk.cash_receipt_seq'));
  insert into mk.driver_cash (company_id, driver_id, day, amount, expected, confirmed_by, receipt_no, orders)
  values (c, p_driver, p_day, p_amount, exp, auth.uid(), no, lst)
  on conflict (company_id, driver_id, day) do update set amount = excluded.amount, expected = excluded.expected, confirmed_by = excluded.confirmed_by,
     confirmed_at = now(), receipt_no = excluded.receipt_no, orders = excluded.orders;
  perform mk.notify(p_driver, 'cash_confirmed', jsonb_build_object('day', p_day, 'amount', p_amount, 'expected', exp, 'receipt_no', no));
end $$;

create or replace function public.mk_cash_receipt(p_driver uuid, p_day date) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare dc mk.driver_cash;
begin
  select * into dc from mk.driver_cash where driver_id = p_driver and day = p_day
     and (company_id = mk.my_company('manager') or driver_id = auth.uid()) order by confirmed_at desc limit 1;
  if dc.driver_id is null then raise exception 'Règlement introuvable.'; end if;
  return jsonb_build_object('receipt_no', dc.receipt_no, 'day', dc.day, 'amount', dc.amount, 'expected', dc.expected,
    'diff', dc.amount - dc.expected, 'confirmed_at', dc.confirmed_at, 'orders', coalesce(dc.orders, '[]'::jsonb),
    'company', (select jsonb_build_object('name', name, 'phone', phone, 'address', address) from mk.companies where id = dc.company_id),
    'driver', (select jsonb_build_object('name', name, 'phone', phone) from mk.company_members where company_id = dc.company_id and user_id = dc.driver_id limit 1),
    'by', coalesce((select name from mk.company_members where company_id = dc.company_id and user_id = dc.confirmed_by limit 1),
                   (select full_name from mk.accounts where user_id = dc.confirmed_by)));
end $$;

-- Tout ce qui n'est pas encore remis (30 derniers jours), pour la société
create or replace function public.mk_company_cash_pending() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare c uuid := mk.my_company('manager');
begin
  if c is null then raise exception 'Réservé au responsable de la société.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('driver_id', x.driver_id, 'name', cm.name, 'phone', cm.phone, 'day', x.day,
            'parcels', x.n, 'expected', x.cod, 'handed', dc.amount, 'left', x.cod - coalesce(dc.amount, 0)) order by x.day, cm.name), '[]')
    from (select driver_id, (cod_collected_at at time zone 'Africa/Tunis')::date as day, count(*) n, coalesce(sum(cod_collected), 0) cod
            from mk.orders where company_id = c and status = 'delivered' and driver_id is not null and cod_collected_at is not null
             and cod_collected_at > now() - interval '30 days' group by 1, 2) x
    join mk.company_members cm on cm.company_id = c and cm.user_id = x.driver_id
    left join mk.driver_cash dc on dc.company_id = c and dc.driver_id = x.driver_id and dc.day = x.day
   where x.cod - coalesce(dc.amount, 0) > 0.009);
end $$;

-- La liste du jour montre aussi le numéro de reçu ; les livreurs avec leur tarif
create or replace function mk.cash_rows(p_company uuid, p_day date) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('driver_id', cm.user_id, 'name', cm.name, 'phone', cm.phone,
      'parcels', x.n, 'expected', coalesce(x.cod, 0),
      'handed', dc.amount, 'confirmed_at', dc.confirmed_at, 'receipt_no', dc.receipt_no) order by cm.name), '[]')
    from mk.company_members cm
    left join lateral (select count(*) n, sum(o.cod_collected) cod from mk.orders o
                        where o.company_id = p_company and o.driver_id = cm.user_id and o.status = 'delivered'
                          and (o.cod_collected_at at time zone 'Africa/Tunis')::date = p_day) x on true
    left join mk.driver_cash dc on dc.company_id = p_company and dc.driver_id = cm.user_id and dc.day = p_day
   where cm.company_id = p_company and cm.role = 'driver' and (cm.active or x.n > 0)
$$;

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mk_company_dashboard()'::regprocedure);
  n := replace(d, '''phone'', cm.phone, ''vehicle'', cm.vehicle, ''active'', cm.active,', '''phone'', cm.phone, ''vehicle'', cm.vehicle, ''active'', cm.active, ''rate'', cm.pay_per_delivery,');
  if n = d then raise exception 'company_dashboard: motif introuvable'; end if;
  execute n;
end $$;

do $$ declare f text; begin
  foreach f in array array['public.mk_company_driver_rate(uuid, numeric)', 'public.mk_driver_wallet(int)', 'public.mk_cash_receipt(uuid, date)',
    'public.mk_company_cash_pending()'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke all on function mk.trg_request_refusal_check() from public, anon, authenticated;
revoke all on function mk.refusal_count(uuid, text) from public, anon, authenticated;
