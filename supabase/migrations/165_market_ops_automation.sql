-- LENA (nouvelle app) : colis bloqués chez une société, remboursement avec délai, paiement des frais par le commerçant,
-- rappel des fiches produit incomplètes, surveillance du site.

-- 1. Une société qui n'a pas affecté de livreur à temps perd le colis ; il est reproposé aux autres
insert into mk.settings (key, value) values ('assign', '{"company_hours": 6}') on conflict (key) do nothing;

create or replace function mk.company_eligible(c mk.companies, o mk.orders) returns boolean
language sql stable security definer set search_path = mk, public as $$
  select c.status = 'approved'
     and c.is_demo = coalesce((select m.is_demo from mk.merchants m where m.id = o.merchant_id), false)
     and not exists (select 1 from mk.offer_declines d where d.order_id = o.id and d.company_id = c.id)
$$;

-- 2. Remboursement après retour d'un colis payé
alter table mk.orders add column if not exists refund_amount numeric;
alter table mk.orders add column if not exists refund_due timestamptz;
alter table mk.orders add column if not exists refunded_at timestamptz;
alter table mk.orders add column if not exists refund_note text;
alter table mk.orders add column if not exists refund_late_at timestamptz;
insert into mk.settings (key, value) values ('refunds', '{"days": 10}') on conflict (key) do nothing;

create or replace function mk.trg_order_refund() returns trigger language plpgsql set search_path = mk, public as $$
begin
  if new.status = 'returned' and old.status in ('return_requested', 'returning') and new.cod_collected_at is not null
     and new.refund_due is null and coalesce(new.cod_collected, new.total, 0) > 0 then
    new.refund_amount := coalesce(new.cod_collected, new.total);
    new.refund_due := now() + make_interval(days => coalesce(((select value from mk.settings where key = 'refunds')->>'days')::int, 10));
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_refund on mk.orders;
create trigger mk_orders_refund before update of status on mk.orders for each row execute function mk.trg_order_refund();

create or replace function mk.trg_order_refund_notify() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if new.refund_due is not null and old.refund_due is null then
    perform mk.notify((select owner_id from mk.merchants where id = new.merchant_id), 'refund_due',
      jsonb_build_object('order_id', new.id, 'number', new.number, 'amount', new.refund_amount, 'due', to_char(new.refund_due at time zone 'Africa/Tunis', 'DD/MM')));
    perform mk.notify(new.client_id, 'refund_due_client',
      jsonb_build_object('order_id', new.id, 'number', new.number, 'amount', new.refund_amount, 'due', to_char(new.refund_due at time zone 'Africa/Tunis', 'DD/MM')));
  end if;
  return null;
end $$;
drop trigger if exists mk_orders_refund_notify on mk.orders;
create trigger mk_orders_refund_notify after update of status on mk.orders for each row execute function mk.trg_order_refund_notify();

create or replace function public.mk_merchant_refund_done(p_id uuid, p_note text) returns void
language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_id for update;
  if o.id is null or not (o.merchant_id = mk.my_merchant() or coalesce(mk.staff_can('orders'), false)) then raise exception 'Commande introuvable.'; end if;
  if o.refund_due is null then raise exception 'Aucun remboursement à faire pour cette commande.'; end if;
  if o.refunded_at is not null then raise exception 'Remboursement déjà enregistré.'; end if;
  if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez comment vous avez remboursé (espèces, D17, virement…).'; end if;
  update mk.orders set refunded_at = now(), refund_note = left(btrim(p_note), 200), updated_at = now() where id = p_id;
  perform mk.event(p_id, 'refunded', case when o.merchant_id = mk.my_merchant() then 'merchant' else 'admin' end, left(btrim(p_note), 200));
  perform mk.notify(o.client_id, 'refund_done', jsonb_build_object('order_id', p_id, 'number', o.number, 'amount', o.refund_amount, 'note', left(btrim(p_note), 120)));
end $$;
revoke all on function public.mk_merchant_refund_done(uuid, text) from public, anon;
grant execute on function public.mk_merchant_refund_done(uuid, text) to authenticated;

-- 3. Frais LENA : le commerçant déclare son paiement, l'admin confirme (bouton « payé » existant)
alter table mk.merchant_charges add column if not exists declared_at timestamptz;
alter table mk.merchant_charges add column if not exists declared_method text;
alter table mk.merchant_charges add column if not exists declared_ref text;
alter table mk.merchants add column if not exists sheet_warned_at timestamptz;

create or replace function public.mk_merchant_charges() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'pay_info', (select value->>'pay_info' from mk.settings where key = 'disputes'),
    'lines', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'amount', amount, 'reason', reason, 'kind', kind, 'paid_at', paid_at, 'at', created_at,
                        'declared_at', declared_at, 'declared_method', declared_method, 'declared_ref', declared_ref) order by id desc)
                       from mk.merchant_charges where merchant_id = mk.my_merchant()), '[]'))
$$;

create or replace function public.mk_merchant_charge_declare(p_method text, p_ref text) returns int
language plpgsql security definer set search_path = mk, public as $$
declare m uuid := mk.my_merchant(); n int;
begin
  if m is null then raise exception 'Boutique introuvable.'; end if;
  if char_length(btrim(coalesce(p_method, ''))) < 2 then raise exception 'Choisissez le moyen de paiement.'; end if;
  update mk.merchant_charges set declared_at = now(), declared_method = left(btrim(p_method), 40), declared_ref = left(btrim(coalesce(p_ref, '')), 120)
   where merchant_id = m and paid_at is null and declared_at is null;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'Rien à payer pour le moment.'; end if;
  perform mk.notify_admins('charge_declared', jsonb_build_object('merchant_id', m, 'name', (select name from mk.merchants where id = m),
    'amount', (select sum(amount) from mk.merchant_charges where merchant_id = m and paid_at is null), 'method', btrim(p_method)));
  return n;
end $$;
revoke all on function public.mk_merchant_charge_declare(text, text) from public, anon;
grant execute on function public.mk_merchant_charge_declare(text, text) to authenticated;

create or replace function public.mk_admin_fund() returns jsonb
language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'balance', (select coalesce(sum(case when kind = 'in' then amount else -amount end), 0) from mk.compensation_fund),
    'in', (select coalesce(sum(amount), 0) from mk.compensation_fund where kind = 'in'),
    'out', (select coalesce(sum(amount), 0) from mk.compensation_fund where kind = 'out'),
    'pay_info', (select value->>'pay_info' from mk.settings where key = 'disputes'),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('kind', kind, 'amount', amount, 'note', note, 'at', created_at) order by id desc), '[]')
              from (select * from mk.compensation_fund order by id desc limit 100) z),
    'charges', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'kind', c.kind, 'blocked', m.block_kind, 'merchant', m.name, 'amount', c.amount,
                  'reason', c.reason, 'paid_at', c.paid_at, 'at', c.created_at,
                  'declared_at', c.declared_at, 'declared_method', c.declared_method, 'declared_ref', c.declared_ref) order by c.id desc), '[]')
                from mk.merchant_charges c join mk.merchants m on m.id = c.merchant_id));
end $$;

create or replace function public.mk_admin_pay_info(p_text text) returns void
language plpgsql security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  update mk.settings set value = value || jsonb_build_object('pay_info', left(btrim(coalesce(p_text, '')), 500)) where key = 'disputes';
  perform mk.alog('pay_info', 'admin', null, null);
end $$;
revoke all on function public.mk_admin_pay_info(text) from public, anon;
grant execute on function public.mk_admin_pay_info(text) to authenticated;

-- 4. Tâche horaire : colis bloqués, remboursements en retard, fiches incomplètes
create or replace function mk.orders_tick() returns jsonb
language plpgsql security definer set search_path = mk, public as $$
declare a jsonb := coalesce((select value from mk.settings where key = 'assign'), '{}'); hrs int := coalesce((a->>'company_hours')::int, 6);
        o record; n_rel int := 0; n_late int := 0; n_sheet int := 0; m record; k int;
begin
  -- a. Société sans livreur après X heures : on reprend le colis
  if hrs > 0 then
    for o in select x.*, c.name cname, c.owner_id cowner from mk.orders x join mk.companies c on c.id = x.company_id
              where x.status = 'assigned_company' and x.driver_id is null and x.updated_at < now() - make_interval(hours => hrs)
              for update of x skip locked
    loop
      insert into mk.offer_declines (order_id, company_id, reason, at) values (o.id, o.company_id, 'timeout', now()) on conflict do nothing;
      update mk.orders set status = 'awaiting_assignment', company_id = null, updated_at = now() where id = o.id;
      perform mk.event(o.id, 'released', 'system', o.cname || ' : aucun livreur après ' || hrs || ' h');
      perform mk.notify(o.cowner, 'parcel_released', jsonb_build_object('order_id', o.id, 'number', o.number, 'hours', hrs));
      perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'parcel_released_merchant',
        jsonb_build_object('order_id', o.id, 'number', o.number, 'company', o.cname));
      n_rel := n_rel + 1;
    end loop;
  end if;

  -- b. Remboursement non fait à la date limite
  for o in select * from mk.orders where refund_due < now() and refunded_at is null and refund_late_at is null loop
    update mk.orders set refund_late_at = now() where id = o.id;
    perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'refund_late',
      jsonb_build_object('order_id', o.id, 'number', o.number, 'amount', o.refund_amount));
    perform mk.notify_admins('refund_late', jsonb_build_object('order_id', o.id, 'number', o.number, 'amount', o.refund_amount));
    n_late := n_late + 1;
  end loop;

  -- c. Fiches produit incomplètes : rappel au commerçant (au plus tous les 3 jours)
  for m in select x.id, x.owner_id from mk.merchants x
            where x.status = 'approved' and (x.sheet_warned_at is null or x.sheet_warned_at < now() - interval '3 days')
  loop
    select count(*) into k from mk.products p
     where p.merchant_id = m.id and p.active
       and coalesce(array_length(mk.product_sheet_missing(p.category_id, p.description, p.images, p.specs), 1), 0) > 0;
    if k > 0 then
      update mk.merchants set sheet_warned_at = now() where id = m.id;
      perform mk.notify(m.owner_id, 'sheet_incomplete', jsonb_build_object('count', k));
      n_sheet := n_sheet + 1;
    end if;
  end loop;
  return jsonb_build_object('released', n_rel, 'refund_late', n_late, 'sheet_reminders', n_sheet);
end $$;
revoke all on function mk.orders_tick() from public, anon, authenticated;
select cron.unschedule('lena-mk-orders-tick') where exists (select 1 from cron.job where jobname = 'lena-mk-orders-tick');
select cron.schedule('lena-mk-orders-tick', '19 * * * *', 'select mk.orders_tick()');

-- 5. Surveillance : le site répond-il ? (toutes les 10 minutes, alerte après 2 échecs de suite)
update mk.settings set value = value || '{"urls": ["https://lena.tn", "https://houmti-d71f3--market-dwb4h8g2.web.app"]}'
 where key = 'health' and not value ? 'urls';

create table if not exists mk.uptime_probes (
  request_id bigint primary key,
  url text not null,
  at timestamptz not null default now(),
  ok boolean,
  code int
);
alter table mk.uptime_probes enable row level security;
revoke all on mk.uptime_probes from anon, authenticated;

create or replace function mk.uptime_tick() returns jsonb
language plpgsql security definer set search_path = mk, public as $$
declare p record; r record; u text; down text[] := '{}'; up text[] := '{}'; last2 boolean[];
begin
  -- résultats des sondes précédentes
  for p in select * from mk.uptime_probes where ok is null and at < now() - interval '30 seconds' loop
    select * into r from net._http_response where id = p.request_id;
    if r.id is not null then
      update mk.uptime_probes set ok = (coalesce(r.status_code, 0) between 200 and 399) and not coalesce(r.timed_out, false), code = r.status_code
       where request_id = p.request_id;
    elsif p.at < now() - interval '5 minutes' then
      update mk.uptime_probes set ok = false, code = 0 where request_id = p.request_id;
    end if;
  end loop;
  delete from mk.uptime_probes where at < now() - interval '2 days';

  for u in select jsonb_array_elements_text(coalesce((select value->'urls' from mk.settings where key = 'health'), '[]')) loop
    select array_agg(ok order by at desc) into last2 from (select ok, at from mk.uptime_probes where url = u and ok is not null order by at desc limit 2) z;
    if last2 = array[false, false] then
      down := down || u;
    elsif last2[1] = true and exists (select 1 from mk.admin_log where action = 'uptime_down' and target = u and at > now() - interval '1 day')
          and not exists (select 1 from mk.admin_log where action = 'uptime_up' and target = u
                            and at > (select max(at) from mk.admin_log where action = 'uptime_down' and target = u)) then
      up := up || u;
    end if;
    -- nouvelle sonde
    insert into mk.uptime_probes (request_id, url) values (net.http_get(url := u, timeout_milliseconds := 15000), u);
  end loop;

  foreach u in array down loop
    if not exists (select 1 from mk.admin_log where action = 'uptime_down' and target = u and at > now() - interval '2 hours') then
      perform mk.notify_admins('health_alert', jsonb_build_object('text', u || ' ne répond pas'));
      insert into mk.admin_log (admin_id, action, target, note) values (null, 'uptime_down', u, 'site injoignable');
    end if;
  end loop;
  foreach u in array up loop
    perform mk.notify_admins('health_alert', jsonb_build_object('text', u || ' répond de nouveau ✅'));
    insert into mk.admin_log (admin_id, action, target, note) values (null, 'uptime_up', u, 'site de nouveau joignable');
  end loop;
  return jsonb_build_object('down', down, 'up', up);
end $$;
revoke all on function mk.uptime_tick() from public, anon, authenticated;
select cron.unschedule('lena-mk-uptime') where exists (select 1 from cron.job where jobname = 'lena-mk-uptime');
select cron.schedule('lena-mk-uptime', '*/10 * * * *', 'select mk.uptime_tick()');
