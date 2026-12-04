-- 081 : Argent & confiance
--  1) Relevés hebdomadaires de commission pour les livreurs (lundi matin) + paiement en ligne (Konnect)
--  2) Exports « Excel » (CSV) de la caisse : admin (toutes les courses) et boutique (ses commandes)
--  3) Litiges sur commande : photo, motif précis, remboursement proposé par la boutique,
--     arbitrage Houmti (le client fait appel → l'admin décide), historique complet.
-- Aucune donnée existante n'est supprimée.

-- ============================================================ 1) Relevés de commission
create table if not exists public.driver_statements (
  id uuid primary key default gen_random_uuid(),
  number text not null default ('R-' || to_char(now(), 'YYYY') || '-' || lpad((floor(random() * 1000000))::int::text, 6, '0')),
  driver_id uuid not null references public.profiles(id) on delete cascade,
  week_start date not null,
  jobs int not null default 0,
  gross numeric(10,3) not null default 0,
  commission numeric(10,3) not null default 0,
  status text not null default 'due' check (status in ('due', 'paid')),
  paid_at timestamptz,
  paid_method text check (paid_method in ('online', 'cash', 'transfer')),
  created_at timestamptz not null default now(),
  unique (driver_id, week_start)
);
alter table public.driver_statements enable row level security;
drop policy if exists "relevés: le livreur voit les siens" on public.driver_statements;
create policy "relevés: le livreur voit les siens" on public.driver_statements for select to authenticated
  using (driver_id = (select auth.uid()));

alter table public.delivery_jobs add column if not exists statement_id uuid references public.driver_statements(id) on delete set null;
create index if not exists delivery_jobs_statement_idx on public.delivery_jobs(statement_id);

-- Chaque lundi : les commissions non réglées de la semaine passée (et d'avant) → un relevé par livreur
create or replace function public.driver_statements_tick()
returns int language plpgsql security definer set search_path = public as $$
declare
  wk date := (date_trunc('week', now() at time zone 'Africa/Tunis'))::date;   -- lundi de cette semaine
  r record; sid uuid; n int := 0;
begin
  for r in
    select j.driver_id, count(*) jobs, sum(coalesce(j.price_offer, 0)) gross, sum(j.commission) com
      from delivery_jobs j
     where j.status = 'delivered' and j.commission is not null and j.commission > 0
       and j.commission_settled_at is null and j.statement_id is null
       and j.delivered_at < (wk::timestamp at time zone 'Africa/Tunis')
     group by j.driver_id
  loop
    insert into driver_statements (driver_id, week_start, jobs, gross, commission)
    values (r.driver_id, wk - 7, r.jobs, r.gross, r.com)
    on conflict (driver_id, week_start) do update
      set jobs = driver_statements.jobs + excluded.jobs, gross = driver_statements.gross + excluded.gross,
          commission = driver_statements.commission + excluded.commission, status = 'due'
    returning id into sid;
    update delivery_jobs j set statement_id = sid
     where j.driver_id = r.driver_id and j.status = 'delivered' and j.commission is not null and j.commission > 0
       and j.commission_settled_at is null and j.statement_id is null
       and j.delivered_at < (wk::timestamp at time zone 'Africa/Tunis');
    perform public.notify(r.driver_id, 'driver_statement', jsonb_build_object(
      'statement_id', sid, 'amount', (select commission from driver_statements where id = sid), 'jobs', r.jobs));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.driver_statements_tick() from public, anon, authenticated;

-- Un relevé est « payé » quand toutes ses courses sont réglées (en ligne, ou par l'admin en espèces)
create or replace function public.trg_statement_settled()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.statement_id is not null and new.commission_settled_at is not null and old.commission_settled_at is null then
    update driver_statements s set status = 'paid', paid_at = now(), paid_method = coalesce(s.paid_method, 'cash')
     where s.id = new.statement_id and s.status = 'due'
       and not exists (select 1 from delivery_jobs j where j.statement_id = s.id and j.commission_settled_at is null);
  end if;
  return new;
end $$;
drop trigger if exists statement_settled on public.delivery_jobs;
create trigger statement_settled after update of commission_settled_at on public.delivery_jobs
  for each row execute function public.trg_statement_settled();

create or replace function public.my_driver_statements()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', id, 'number', number, 'week_start', week_start, 'jobs', jobs,
           'gross', gross, 'commission', commission, 'status', status, 'paid_at', paid_at, 'paid_method', paid_method)
           order by week_start desc), '[]'::jsonb)
    from driver_statements where driver_id = auth.uid()
$$;
revoke all on function public.my_driver_statements() from public, anon;
grant execute on function public.my_driver_statements() to authenticated;

-- Paiement en ligne : nouveau type « commission »
alter table public.online_payments drop constraint if exists online_payments_kind_check;
alter table public.online_payments add constraint online_payments_kind_check check (kind in ('order', 'subscription', 'commission'));

do $$
declare d text;
begin
  d := pg_get_functiondef('public.online_payment_prepare(text, uuid)'::regprocedure);
  if position('commission' in d) = 0 then
    d := replace(d, $r$  else
    raise exception 'Paiement inconnu.';$r$, $r$  elsif p_kind = 'commission' then
    select commission, 'Commission Houmti ' || number || ' (semaine du ' || to_char(week_start, 'DD/MM') || ')'
      into amt, descr from driver_statements where id = p_id and driver_id = uid and status = 'due';
    if not found then raise exception 'Relevé introuvable ou déjà payé.'; end if;
  else
    raise exception 'Paiement inconnu.';$r$);
    if position('commission' in d) = 0 then raise exception 'online_payment_prepare : motif introuvable'; end if;
    execute d;
  end if;
  d := pg_get_functiondef('public.online_payment_confirm(text, text, bigint)'::regprocedure);
  if position('commission' in d) = 0 then
    d := replace(d, $r$  elsif op.kind = 'subscription' then$r$, $r$  elsif op.kind = 'commission' then
    update delivery_jobs set commission_settled_at = now() where statement_id = op.target_id and commission_settled_at is null;
    update driver_statements set status = 'paid', paid_at = now(), paid_method = 'online' where id = op.target_id;
    perform public.notify(op.user_id, 'driver_statement_paid', jsonb_build_object('statement_id', op.target_id, 'amount', op.amount));
  elsif op.kind = 'subscription' then$r$);
    if position('commission' in d) = 0 then raise exception 'online_payment_confirm : motif introuvable'; end if;
    execute d;
  end if;
end $$;

-- Admin : relevés + marquer payé (espèces / virement)
create or replace function public.admin_driver_statements(p_status text default 'due')
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('finance', false);
  return query
    select jsonb_build_object('id', s.id, 'number', s.number, 'week_start', s.week_start, 'jobs', s.jobs, 'gross', s.gross,
             'commission', s.commission, 'status', s.status, 'paid_at', s.paid_at, 'paid_method', s.paid_method,
             'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), 'phone', p.phone)
      from driver_statements s join profiles p on p.id = s.driver_id
     where p_status is null or s.status = p_status
     order by s.week_start desc, s.commission desc
     limit 300;
end $$;

create or replace function public.admin_statement_mark_paid(p_id uuid, p_method text)
returns void language plpgsql security definer set search_path = public as $$
declare a uuid; s driver_statements;
begin
  a := public.admin_begin('finance');
  if p_method not in ('cash', 'transfer') then raise exception 'Mode de paiement invalide.'; end if;
  select * into s from driver_statements where id = p_id for update;
  if s.id is null then raise exception 'Relevé introuvable.'; end if;
  if s.status = 'paid' then raise exception 'Déjà payé.'; end if;
  update driver_statements set paid_method = p_method where id = p_id;
  update delivery_jobs set commission_settled_at = now() where statement_id = p_id and commission_settled_at is null;
  update driver_statements set status = 'paid', paid_at = coalesce(paid_at, now()) where id = p_id;
  perform public.notify(s.driver_id, 'driver_statement_paid', jsonb_build_object('statement_id', p_id, 'amount', s.commission));
  perform public.admin_log(a, 'statement_paid', 'driver_statement', p_id::text, jsonb_build_object('method', p_method, 'amount', s.commission));
end $$;
revoke all on function public.admin_driver_statements(text) from public, anon;
revoke all on function public.admin_statement_mark_paid(uuid, text) from public, anon;
grant execute on function public.admin_driver_statements(text) to authenticated;
grant execute on function public.admin_statement_mark_paid(uuid, text) to authenticated;

-- ============================================================ 2) Exports de la caisse
create or replace function public.admin_cash_export(p_from date, p_to date)
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('finance', false);
  if p_to < p_from or p_to - p_from > 370 then raise exception 'Période invalide (1 an maximum).'; end if;
  return query
    select jsonb_build_object(
      'date', to_char(j.delivered_at at time zone 'Africa/Tunis', 'YYYY-MM-DD HH24:MI'),
      'driver', btrim(coalesce(d.first_name, '') || ' ' || coalesce(d.last_name, '')), 'driver_phone', d.phone,
      'shop', coalesce(pp.business_name, ''), 'order', coalesce(o.number, ''), 'type', case when j.errand then 'achats' when o.id is null then 'course' else 'commande' end,
      'payment', coalesce(o.payment_method, 'cash'), 'price', coalesce(j.price_offer, 0),
      'collected', coalesce(j.cash_collected, 0), 'to_shop', coalesce(j.cash_to_shop, 0),
      'shop_settled', to_char(j.cash_settled_at at time zone 'Africa/Tunis', 'YYYY-MM-DD'),
      'commission', coalesce(j.commission, 0),
      'commission_settled', to_char(j.commission_settled_at at time zone 'Africa/Tunis', 'YYYY-MM-DD'))
      from delivery_jobs j
      join profiles d on d.id = j.driver_id
      left join commerce_orders o on o.id = j.commerce_order_id
      left join professional_profiles pp on pp.user_id = o.commerce_id
     where j.status = 'delivered'
       and j.delivered_at >= (p_from::timestamp at time zone 'Africa/Tunis')
       and j.delivered_at < ((p_to + 1)::timestamp at time zone 'Africa/Tunis')
     order by j.delivered_at;
end $$;
revoke all on function public.admin_cash_export(date, date) from public, anon;
grant execute on function public.admin_cash_export(date, date) to authenticated;

create or replace function public.commerce_cash_export(p_month date)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
      'date', to_char(j.delivered_at at time zone 'Africa/Tunis', 'YYYY-MM-DD HH24:MI'), 'order', o.number,
      'driver', btrim(coalesce(d.first_name, '') || ' ' || coalesce(d.last_name, '')), 'driver_phone', d.phone,
      'payment', coalesce(o.payment_method, ''), 'order_total', o.total, 'driver_price', coalesce(j.price_offer, 0),
      'collected', coalesce(j.cash_collected, 0), 'to_shop', coalesce(j.cash_to_shop, 0),
      'received', to_char(j.cash_settled_at at time zone 'Africa/Tunis', 'YYYY-MM-DD'))
      order by j.delivered_at), '[]'::jsonb)
    from delivery_jobs j
    join commerce_orders o on o.id = j.commerce_order_id
    join profiles d on d.id = j.driver_id
   where o.commerce_id = auth.uid() and j.status = 'delivered'
     and j.delivered_at >= (date_trunc('month', p_month)::timestamp at time zone 'Africa/Tunis')
     and j.delivered_at < ((date_trunc('month', p_month) + interval '1 month')::timestamp at time zone 'Africa/Tunis')
$$;
revoke all on function public.commerce_cash_export(date) from public, anon;
grant execute on function public.commerce_cash_export(date) to authenticated;

-- ============================================================ 3) Litiges sur commande
alter table public.commerce_support_cases
  add column if not exists photo_path text,
  add column if not exists refund_amount numeric(10,3) check (refund_amount is null or refund_amount >= 0),
  add column if not exists escalated_at timestamptz,
  add column if not exists escalation_note text check (escalation_note is null or length(escalation_note) <= 600),
  add column if not exists admin_outcome text check (admin_outcome is null or admin_outcome in ('client', 'shop', 'split')),
  add column if not exists admin_decision text check (admin_decision is null or length(admin_decision) <= 1000),
  add column if not exists admin_refund numeric(10,3) check (admin_refund is null or admin_refund >= 0),
  add column if not exists decided_at timestamptz,
  add column if not exists decided_by uuid;
alter table public.commerce_support_cases drop constraint if exists commerce_support_cases_status_check;
alter table public.commerce_support_cases add constraint commerce_support_cases_status_check
  check (status in ('open', 'merchant_replied', 'resolved', 'declined', 'escalated', 'decided'));

create table if not exists public.commerce_support_events (
  id bigserial primary key,
  case_id uuid not null references public.commerce_support_cases(id) on delete cascade,
  actor text not null check (actor in ('client', 'shop', 'admin', 'system')),
  action text not null,
  note text,
  amount numeric(10,3),
  at timestamptz not null default now()
);
create index if not exists commerce_support_events_idx on public.commerce_support_events(case_id, at);
alter table public.commerce_support_events enable row level security;
drop policy if exists "litige: historique pour les parties" on public.commerce_support_events;
create policy "litige: historique pour les parties" on public.commerce_support_events for select to authenticated
  using (exists (select 1 from commerce_support_cases c where c.id = case_id
                  and ((select auth.uid()) in (c.client_id, c.commerce_id))));

-- Historique automatique : création + chaque changement
create or replace function public.trg_support_events()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into commerce_support_events (case_id, actor, action, note) values (new.id, 'client', 'created', new.reason || ' · ' || new.description);
    return new;
  end if;
  if new.photo_path is distinct from old.photo_path and new.photo_path is not null then
    insert into commerce_support_events (case_id, actor, action) values (new.id, 'client', 'photo');
  end if;
  if new.status is distinct from old.status or new.merchant_response is distinct from old.merchant_response then
    insert into commerce_support_events (case_id, actor, action, note, amount)
    values (new.id,
            case when new.status = 'escalated' then 'client' when new.status = 'decided' then 'admin' else 'shop' end,
            new.status,
            case when new.status = 'escalated' then new.escalation_note when new.status = 'decided' then new.admin_decision else new.merchant_response end,
            case when new.status = 'decided' then new.admin_refund when new.status = 'resolved' then new.refund_amount end);
  end if;
  return new;
end $$;
drop trigger if exists support_events on public.commerce_support_cases;
create trigger support_events after insert or update on public.commerce_support_cases
  for each row execute function public.trg_support_events();

-- Photos des litiges (privé) : dossier = id du litige
insert into storage.buckets (id, name, public) values ('order-issues', 'order-issues', false) on conflict (id) do nothing;
create or replace function public.support_file_ok(p_name text, p_write boolean)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from commerce_support_cases c
                  where c.id::text = split_part(p_name, '/', 1)
                    and (c.client_id = auth.uid() or (not p_write and c.commerce_id = auth.uid())))
      or (not p_write and public.admin_can('disputes'))
$$;
drop policy if exists "litige photo: envoi" on storage.objects;
create policy "litige photo: envoi" on storage.objects for insert to authenticated
  with check (bucket_id = 'order-issues' and public.support_file_ok(name, true));
drop policy if exists "litige photo: lecture" on storage.objects;
create policy "litige photo: lecture" on storage.objects for select to authenticated
  using (bucket_id = 'order-issues' and public.support_file_ok(name, false));

create or replace function public.commerce_support_case_photo(p_case uuid, p_path text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if split_part(p_path, '/', 1) <> p_case::text
     or not exists (select 1 from storage.objects where bucket_id = 'order-issues' and name = p_path) then
    raise exception 'Photo invalide.';
  end if;
  update commerce_support_cases set photo_path = p_path, updated_at = now()
   where id = p_case and client_id = auth.uid() and status in ('open', 'merchant_replied', 'declined');
  if not found then raise exception 'Demande introuvable.'; end if;
end $$;

-- Boutique : répondre / résoudre avec remboursement / refuser
create or replace function public.commerce_support_case_respond(p_case uuid, p_action text, p_response text, p_refund numeric default null)
returns void language plpgsql security definer set search_path = public as $$
declare c commerce_support_cases; o commerce_orders;
begin
  select * into c from commerce_support_cases where id = p_case for update;
  if c.id is null or auth.uid() is distinct from c.commerce_id then raise exception 'Demande introuvable.'; end if;
  if p_refund is not null then
    select * into o from commerce_orders where id = c.order_id;
    if p_refund < 0 or p_refund > coalesce(o.total, 0) then raise exception 'Remboursement : entre 0 et le total de la commande.'; end if;
  end if;
  update commerce_support_cases set refund_amount = case when p_action = 'resolve' then p_refund else refund_amount end where id = c.id;
  perform public.commerce_support_case_action(p_case, p_action, p_response);
end $$;

-- Client : demander l'arbitrage de Houmti
create or replace function public.commerce_support_case_escalate(p_case uuid, p_note text)
returns void language plpgsql security definer set search_path = public as $$
declare c commerce_support_cases; a record;
begin
  select * into c from commerce_support_cases where id = p_case for update;
  if c.id is null or auth.uid() is distinct from c.client_id then raise exception 'Demande introuvable.'; end if;
  if not (c.status in ('declined', 'merchant_replied')
          or (c.status = 'resolved' and c.responded_at > now() - interval '7 days')
          or (c.status = 'open' and c.created_at < now() - interval '48 hours')) then
    raise exception 'L''arbitrage est possible si la boutique refuse, ne répond pas sous 48 h, ou si sa solution ne convient pas.';
  end if;
  if char_length(btrim(coalesce(p_note, ''))) not between 5 and 600 then raise exception 'Expliquez en quelques mots (5 à 600 caractères).'; end if;
  update commerce_support_cases set status = 'escalated', escalated_at = now(), escalation_note = btrim(p_note), updated_at = now() where id = c.id;
  perform public.notify(c.commerce_id, 'commerce_support_escalated', jsonb_build_object('order_id', c.order_id, 'case_id', c.id, 'case_number', c.number));
  for a in select id from profiles where role::text in ('admin_main', 'admin_ops', 'support') and is_active loop
    perform public.notify(a.id, 'admin_dispute', jsonb_build_object('case_id', c.id, 'case_number', c.number));
  end loop;
end $$;

-- Admin : litiges en appel + décision
create or replace function public.admin_support_cases(p_status text default 'escalated')
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('disputes', false);
  return query
    select jsonb_build_object('id', c.id, 'number', c.number, 'status', c.status, 'kind', c.kind, 'reason', c.reason,
             'description', c.description, 'merchant_response', c.merchant_response, 'refund_amount', c.refund_amount,
             'photo_path', c.photo_path, 'escalation_note', c.escalation_note, 'escalated_at', c.escalated_at,
             'admin_outcome', c.admin_outcome, 'admin_decision', c.admin_decision, 'admin_refund', c.admin_refund,
             'created_at', c.created_at, 'order_number', o.number, 'order_total', o.total, 'payment_method', o.payment_method,
             'shop', pp.business_name, 'client', btrim(coalesce(cl.first_name, '') || ' ' || coalesce(cl.last_name, '')),
             'client_phone', cl.phone,
             'events', coalesce((select jsonb_agg(jsonb_build_object('at', e.at, 'actor', e.actor, 'action', e.action, 'note', e.note, 'amount', e.amount) order by e.at)
                                  from commerce_support_events e where e.case_id = c.id), '[]'::jsonb))
      from commerce_support_cases c
      join commerce_orders o on o.id = c.order_id
      left join professional_profiles pp on pp.user_id = c.commerce_id
      left join profiles cl on cl.id = c.client_id
     where p_status is null or c.status = p_status
     order by coalesce(c.escalated_at, c.created_at) desc
     limit 200;
end $$;

create or replace function public.admin_support_case_decide(p_case uuid, p_outcome text, p_decision text, p_refund numeric)
returns void language plpgsql security definer set search_path = public as $$
declare a uuid; c commerce_support_cases; o commerce_orders;
begin
  a := public.admin_begin('disputes');
  select * into c from commerce_support_cases where id = p_case for update;
  if c.id is null then raise exception 'Litige introuvable.'; end if;
  if c.status = 'decided' then raise exception 'Déjà tranché.'; end if;
  if p_outcome not in ('client', 'shop', 'split') then raise exception 'Décision invalide.'; end if;
  if char_length(btrim(coalesce(p_decision, ''))) not between 5 and 1000 then raise exception 'Expliquez la décision (5 à 1000 caractères).'; end if;
  select * into o from commerce_orders where id = c.order_id;
  if p_refund is not null and (p_refund < 0 or p_refund > coalesce(o.total, 0)) then raise exception 'Remboursement : entre 0 et le total.'; end if;
  update commerce_support_cases set status = 'decided', admin_outcome = p_outcome, admin_decision = btrim(p_decision),
         admin_refund = p_refund, decided_at = now(), decided_by = a, updated_at = now() where id = c.id;
  perform public.notify(c.client_id, 'commerce_support_decided', jsonb_build_object('order_id', c.order_id, 'case_id', c.id, 'outcome', p_outcome, 'refund', p_refund, 'for', 'client'));
  perform public.notify(c.commerce_id, 'commerce_support_decided', jsonb_build_object('order_id', c.order_id, 'case_id', c.id, 'outcome', p_outcome, 'refund', p_refund, 'for', 'shop'));
  perform public.admin_log(a, 'dispute_decided', 'commerce_support_case', c.id::text, jsonb_build_object('outcome', p_outcome, 'refund', p_refund));
end $$;

do $$
declare f text;
begin
  foreach f in array array['commerce_support_case_photo(uuid, text)', 'commerce_support_case_respond(uuid, text, text, numeric)',
    'commerce_support_case_escalate(uuid, text)', 'admin_support_cases(text)', 'admin_support_case_decide(uuid, text, text, numeric)',
    'support_file_ok(text, boolean)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

do $$ begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('houmti-driver-statements') where exists (select 1 from cron.job where jobname = 'houmti-driver-statements');
    perform cron.schedule('houmti-driver-statements', '10 7 * * 1', 'select public.driver_statements_tick()');
  end if;
end $$;
