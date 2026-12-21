-- LENA (nouvelle app) :
-- 3/4. Litiges en étapes claires (ouverture → réponse du commerçant → médiation LENA → accord → indemnisation / service juridique),
--      engagements écrits, fonds d'indemnisation, frais juridiques (client à ses frais s'il continue après refus ;
--      commerçant fautif : frais LENA et toutes les dépenses à sa charge).
-- 5.   Colis refusé à la porte : le commerçant peut faire une offre au client pour éviter le retour.
-- 2.   « Mes achats » : le client voit ses achats et son utilisation.

insert into mk.settings (key, value) values ('disputes', '{"reply_hours": 48, "mediation_hours": 72, "legal_fee_client": 50, "lena_fee_merchant": 30}')
on conflict (key) do nothing;

-- ------------------------------------------------------------------ Litiges : étapes
alter table mk.disputes add column if not exists stage text not null default 'opened';
alter table mk.disputes add column if not exists deadline timestamptz;
alter table mk.disputes add column if not exists proposal text;
alter table mk.disputes add column if not exists comp_type text;
alter table mk.disputes add column if not exists comp_value numeric;
alter table mk.disputes add column if not exists client_accepted_at timestamptz;
alter table mk.disputes add column if not exists merchant_accepted_at timestamptz;
alter table mk.disputes add column if not exists at_fault text;
alter table mk.disputes add column if not exists legal_by text;
alter table mk.disputes add column if not exists legal_fee numeric;
alter table mk.disputes add column if not exists legal_note text;
alter table mk.disputes add column if not exists comp_code text;
do $$ begin
  alter table mk.disputes add constraint disputes_stage_check check (stage in ('opened', 'mediation', 'agreement', 'legal', 'closed'));
exception when duplicate_object then null; end $$;

create table if not exists mk.dispute_events (
  id bigserial primary key,
  dispute_id uuid not null references mk.disputes(id) on delete cascade,
  stage text not null,
  role text not null,
  note text,
  created_at timestamptz not null default now()
);
create index if not exists mk_dispute_events_d on mk.dispute_events (dispute_id, id);
alter table mk.dispute_events enable row level security;

create or replace function mk.dispute_log(p_id uuid, p_stage text, p_role text, p_note text) returns void language sql security definer set search_path = mk, public as $$
  insert into mk.dispute_events (dispute_id, stage, role, note) values (p_id, p_stage, p_role, left(p_note, 2000))
$$;

create or replace function mk.dispute_notify(d mk.disputes, p_kind text, p_extra jsonb default '{}') returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = d.order_id;
  perform mk.notify(o.client_id, p_kind, jsonb_build_object('order_id', o.id, 'number', o.number, 'stage', d.stage) || p_extra);
  perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), p_kind, jsonb_build_object('order_id', o.id, 'number', o.number, 'stage', d.stage) || p_extra);
end $$;

-- ouverture : délai de réponse ; réponse : médiation ; décision : clôture
create or replace function mk.trg_dispute_flow() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare s jsonb := coalesce((select value from mk.settings where key = 'disputes'), '{}');
begin
  if tg_op = 'INSERT' then
    new.stage := 'opened';
    new.deadline := now() + make_interval(hours => coalesce((s->>'reply_hours')::int, 48));
    return new;
  end if;
  if new.response is not null and old.response is null and new.stage = 'opened' then
    new.stage := 'mediation';
    new.deadline := now() + make_interval(hours => coalesce((s->>'mediation_hours')::int, 72));
  end if;
  if new.status in ('resolved', 'rejected') and old.status = 'open' then
    new.stage := 'closed';
    new.deadline := null;
  end if;
  return new;
end $$;
drop trigger if exists mk_disputes_flow on mk.disputes;
create trigger mk_disputes_flow before insert or update on mk.disputes for each row execute function mk.trg_dispute_flow();

create or replace function mk.trg_dispute_log() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if tg_op = 'INSERT' then
    perform mk.dispute_log(new.id, 'opened', new.role, new.reason || ' : ' || coalesce(new.details, ''));
  else
    if new.response is not null and old.response is null then
      perform mk.dispute_log(new.id, 'mediation', case when new.role = 'client' then 'merchant' else 'client' end, new.response);
    end if;
    if new.status <> old.status and new.status in ('resolved', 'rejected') then
      perform mk.dispute_log(new.id, 'closed', 'admin', new.resolution);
    end if;
  end if;
  return null;
end $$;
drop trigger if exists mk_disputes_log on mk.disputes;
create trigger mk_disputes_log after insert or update on mk.disputes for each row execute function mk.trg_dispute_log();

-- Ce que voient le client et le commerçant : étape, délai, prochaine action, historique, droits
create or replace function public.mk_dispute_detail(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders; d mk.disputes; me text; s jsonb := coalesce((select value from mk.settings where key = 'disputes'), '{}');
begin
  select * into o from mk.orders where id = p_order;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  me := case when o.client_id = auth.uid() then 'client' when o.merchant_id = mk.my_merchant() then 'merchant' when mk.staff_can('support') then 'admin' end;
  if me is null then raise exception 'Commande introuvable.'; end if;
  select * into d from mk.disputes where order_id = p_order order by created_at desc limit 1;
  if d.id is null then return null; end if;
  return to_jsonb(d) || jsonb_build_object('me', me,
    'number', o.number,
    'legal_fee_client', (s->>'legal_fee_client')::numeric, 'lena_fee_merchant', (s->>'lena_fee_merchant')::numeric,
    'events', (select coalesce(jsonb_agg(jsonb_build_object('stage', e.stage, 'role', e.role, 'note', e.note, 'at', e.created_at) order by e.id), '[]')
               from mk.dispute_events e where e.dispute_id = d.id),
    'can_respond', d.status = 'open' and d.stage = 'opened' and d.response is null and me <> d.role and me <> 'admin',
    'can_accept', d.stage = 'agreement' and ((me = 'client' and d.client_accepted_at is null) or (me = 'merchant' and d.merchant_accepted_at is null)),
    'can_legal', me = 'client' and d.role = 'client' and d.status = 'rejected' and d.legal_by is null);
end $$;

-- Admin : passer en médiation / proposer un accord (avec indemnisation) / envoyer au service juridique
create or replace function public.mk_admin_dispute_step(p_id uuid, p_action text, p_note text, p_comp_type text default null, p_comp_value numeric default null, p_at_fault text default null)
returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; s jsonb := coalesce((select value from mk.settings where key = 'disputes'), '{}'); o mk.orders;
begin
  perform mk.alog('dispute_' || p_action, 'admin', p_id::text, left(coalesce(p_note, ''), 300));
  if not mk.staff_can('support') then raise exception 'Réservé à l''équipe LENA.'; end if;
  if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  select * into d from mk.disputes where id = p_id for update;
  if d.id is null then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  if p_action = 'mediation' then
    if d.status <> 'open' then raise exception 'Litige introuvable.'; end if;
    update mk.disputes set stage = 'mediation', deadline = now() + make_interval(hours => coalesce((s->>'mediation_hours')::int, 72)) where id = p_id;
    perform mk.dispute_log(p_id, 'mediation', 'admin', btrim(p_note));
  elsif p_action = 'propose' then
    if d.status <> 'open' then raise exception 'Litige introuvable.'; end if;
    if p_comp_type is not null and p_comp_type not in ('refund', 'voucher', 'free_delivery', 'promo') then raise exception 'Valeur invalide.'; end if;
    if p_comp_type is not null and coalesce(p_comp_value, 0) <= 0 then raise exception 'Montant invalide.'; end if;
    update mk.disputes set stage = 'agreement', proposal = left(btrim(p_note), 2000), comp_type = p_comp_type, comp_value = p_comp_value,
           client_accepted_at = null, merchant_accepted_at = null, at_fault = coalesce(p_at_fault, at_fault), deadline = now() + interval '72 hours' where id = p_id;
    perform mk.dispute_log(p_id, 'agreement', 'admin', btrim(p_note) || coalesce(' · ' || p_comp_type || ' ' || p_comp_value, ''));
  elsif p_action = 'legal' then
    update mk.disputes set stage = 'legal', legal_by = coalesce(legal_by, 'lena'), legal_note = left(btrim(p_note), 2000),
           at_fault = coalesce(p_at_fault, at_fault), deadline = null where id = p_id;
    perform mk.dispute_log(p_id, 'legal', 'admin', btrim(p_note));
    if coalesce(p_at_fault, d.at_fault) = 'merchant' then
      insert into mk.merchant_charges (merchant_id, dispute_id, amount, reason)
      values (o.merchant_id, p_id, coalesce((s->>'lena_fee_merchant')::numeric, 0), 'Frais LENA – litige ' || o.number)
      on conflict (dispute_id) do nothing;
    end if;
  elsif p_action = 'close' then
    if d.stage <> 'legal' then raise exception 'Étape impossible pour ce colis.'; end if;
    update mk.disputes set stage = 'closed', legal_note = coalesce(legal_note || E'\n', '') || left(btrim(p_note), 1000), deadline = null where id = p_id;
    perform mk.dispute_log(p_id, 'closed', 'admin', btrim(p_note));
  else
    raise exception 'Action inconnue.';
  end if;
  select * into d from mk.disputes where id = p_id;
  perform mk.dispute_notify(d, 'dispute_step', jsonb_build_object('note', left(btrim(p_note), 120)));
end $$;

-- Client / commerçant : accepter ou refuser l'accord proposé (engagement écrit)
create or replace function public.mk_dispute_accept(p_id uuid, p_accept boolean, p_note text default null) returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders; me text;
begin
  select * into d from mk.disputes where id = p_id for update;
  if d.id is null or d.stage <> 'agreement' then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  me := case when o.client_id = auth.uid() then 'client' when o.merchant_id = mk.my_merchant() then 'merchant' end;
  if me is null then raise exception 'Litige introuvable.'; end if;
  if not p_accept then
    perform mk.dispute_log(p_id, 'agreement', me, 'Refuse l''accord' || coalesce(' : ' || nullif(btrim(p_note), ''), ''));
    update mk.disputes set stage = 'mediation' where id = p_id;
    perform mk.notify_admins('dispute_reply', jsonb_build_object('order_id', o.id, 'number', o.number));
    return;
  end if;
  if me = 'client' then update mk.disputes set client_accepted_at = now() where id = p_id;
  else update mk.disputes set merchant_accepted_at = now() where id = p_id; end if;
  perform mk.dispute_log(p_id, 'agreement', me, 'S''engage à respecter l''accord');
  select * into d from mk.disputes where id = p_id;
  if d.client_accepted_at is not null and d.merchant_accepted_at is not null then
    perform mk.dispute_apply(d);
  else
    perform mk.dispute_notify(d, 'dispute_step', jsonb_build_object('note', 'accord'));
  end if;
end $$;

-- Accord signé des deux côtés : indemnisation + clôture
create or replace function mk.dispute_apply(d mk.disputes) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; code text; fee numeric;
begin
  select * into o from mk.orders where id = d.order_id;
  if d.comp_type in ('voucher', 'free_delivery', 'promo') then
    code := 'LENA-' || upper(substr(md5(random()::text || d.id::text), 1, 6));
    fee := coalesce(mk.setting_num('platform', 'default_delivery_fee', 7), 7);
    insert into mk.promo_codes (code, kind, value, max_uses, owner_id, ends_at)
    values (code, case when d.comp_type = 'promo' then 'percent' else 'amount' end,
            case when d.comp_type = 'free_delivery' then fee else d.comp_value end, 1, o.client_id, now() + interval '90 days');
  end if;
  if d.comp_type is not null and d.comp_type <> 'promo' then
    insert into mk.compensation_fund (kind, amount, note, dispute_id, created_by)
    values ('out', case when d.comp_type = 'free_delivery' then coalesce(mk.setting_num('platform', 'default_delivery_fee', 7), 7) else d.comp_value end,
            'Indemnisation ' || d.comp_type || ' – ' || o.number, d.id, auth.uid());
  end if;
  update mk.disputes set status = 'resolved', resolution = coalesce(d.proposal, resolution), resolved_at = now(), stage = 'closed', comp_code = code, deadline = null where id = d.id;
  perform mk.dispute_log(d.id, 'closed', 'admin', 'Accord signé par le client et le commerçant' || coalesce(' · code ' || code, ''));
  perform mk.agreement_version(d.order_id, 'Accord de litige : ' || coalesce(d.proposal, ''),
    jsonb_build_object('dispute', jsonb_build_object('proposal', d.proposal, 'comp_type', d.comp_type, 'comp_value', d.comp_value, 'code', code, 'at', now())));
  select * into d from mk.disputes where id = d.id;
  perform mk.dispute_notify(d, 'dispute_decided', jsonb_build_object('status', 'resolved', 'note', left(coalesce(d.proposal, ''), 120)));
end $$;

-- Client dont la demande est refusée : continuer avec le comité juridique à ses frais
create or replace function public.mk_dispute_client_legal(p_id uuid, p_accept_fees boolean) returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders; fee numeric := mk.setting_num('disputes', 'legal_fee_client', 50);
begin
  select * into d from mk.disputes where id = p_id for update;
  if d.id is null then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  if o.client_id <> auth.uid() or d.status <> 'rejected' or d.legal_by is not null then raise exception 'Litige introuvable.'; end if;
  if not coalesce(p_accept_fees, false) then raise exception 'Acceptez d''abord les frais.'; end if;
  update mk.disputes set stage = 'legal', legal_by = 'client', legal_fee = fee where id = p_id;
  perform mk.dispute_log(p_id, 'legal', 'client', 'Demande le comité juridique à ses frais (' || fee || ' DT)');
  perform mk.notify_admins('dispute_reply', jsonb_build_object('order_id', o.id, 'number', o.number));
end $$;

-- Tous les litiges pour l'admin, avec l'étape et le délai
create or replace function public.mk_admin_disputes(p_status text default 'open') returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.staff_can('support') then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(d) || jsonb_build_object('number', o.number, 'customer', o.customer_name, 'merchant', m.name, 'order_status', o.status, 'total', o.total,
            'late', d.deadline is not null and d.deadline < now(),
            'events', (select coalesce(jsonb_agg(jsonb_build_object('stage', e.stage, 'role', e.role, 'note', e.note, 'at', e.created_at) order by e.id), '[]') from mk.dispute_events e where e.dispute_id = d.id))
      order by (d.deadline is not null and d.deadline < now()) desc, d.created_at desc), '[]')
    from mk.disputes d join mk.orders o on o.id = d.order_id join mk.merchants m on m.id = o.merchant_id
   where p_status is null or (p_status = 'open' and (d.status = 'open' or d.stage = 'legal')) or (p_status <> 'open' and d.status = p_status));
end $$;

-- ------------------------------------------------------------------ Fonds d'indemnisation + frais du commerçant fautif
create table if not exists mk.compensation_fund (
  id bigserial primary key,
  kind text not null check (kind in ('in', 'out')),
  amount numeric not null check (amount > 0),
  note text,
  dispute_id uuid references mk.disputes(id) on delete set null,
  created_by uuid,
  created_at timestamptz not null default now()
);
alter table mk.compensation_fund enable row level security;

create table if not exists mk.merchant_charges (
  id bigserial primary key,
  merchant_id uuid not null references mk.merchants(id) on delete cascade,
  dispute_id uuid unique references mk.disputes(id) on delete set null,
  amount numeric not null,
  reason text,
  paid_at timestamptz,
  created_at timestamptz not null default now()
);
alter table mk.merchant_charges enable row level security;

create or replace function public.mk_admin_fund() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'balance', (select coalesce(sum(case when kind = 'in' then amount else -amount end), 0) from mk.compensation_fund),
    'in', (select coalesce(sum(amount), 0) from mk.compensation_fund where kind = 'in'),
    'out', (select coalesce(sum(amount), 0) from mk.compensation_fund where kind = 'out'),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('kind', kind, 'amount', amount, 'note', note, 'at', created_at) order by id desc), '[]')
              from (select * from mk.compensation_fund order by id desc limit 100) z),
    'charges', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'merchant', m.name, 'amount', c.amount, 'reason', c.reason, 'paid_at', c.paid_at, 'at', c.created_at) order by c.id desc), '[]')
                from mk.merchant_charges c join mk.merchants m on m.id = c.merchant_id));
end $$;

create or replace function public.mk_admin_fund_add(p_amount numeric, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  perform mk.alog('fund_add', 'admin', null, coalesce(p_amount::text, '') || ' ' || coalesce(p_note, ''));
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if coalesce(p_amount, 0) <= 0 then raise exception 'Montant invalide.'; end if;
  insert into mk.compensation_fund (kind, amount, note, created_by) values ('in', p_amount, left(btrim(coalesce(p_note, '')), 300), auth.uid());
end $$;

create or replace function public.mk_admin_charge_paid(p_id bigint) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  perform mk.alog('charge_paid', 'admin', p_id::text, null);
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  update mk.merchant_charges set paid_at = now() where id = p_id and paid_at is null;
end $$;

create or replace function public.mk_merchant_charges() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('amount', amount, 'reason', reason, 'paid_at', paid_at, 'at', created_at) order by id desc), '[]')
    from mk.merchant_charges where merchant_id = mk.my_merchant()
$$;

-- ------------------------------------------------------------------ Colis refusé : offre du commerçant pour éviter le retour
create table if not exists mk.rescue_offers (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references mk.orders(id) on delete cascade,
  old_total numeric not null,
  new_total numeric not null,
  message text,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'expired')),
  created_at timestamptz not null default now(),
  answered_at timestamptz
);
create unique index if not exists mk_rescue_one_pending on mk.rescue_offers (order_id) where status = 'pending';
alter table mk.rescue_offers enable row level security;

create or replace function public.mk_merchant_rescue_offer(p_order uuid, p_new_total numeric, p_message text) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_order and merchant_id = mk.my_merchant() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  if o.status not in ('refused', 'failed') then raise exception 'Étape impossible pour ce colis.'; end if;
  if p_new_total is null or p_new_total < 0 or p_new_total >= coalesce(o.cod_expected, o.total) then raise exception 'Le nouveau prix doit être plus bas.'; end if;
  update mk.rescue_offers set status = 'expired' where order_id = p_order and status = 'pending';
  insert into mk.rescue_offers (order_id, old_total, new_total, message) values (p_order, coalesce(o.cod_expected, o.total), p_new_total, left(btrim(coalesce(p_message, '')), 300));
  perform mk.event(p_order, 'rescue_offer', 'merchant', coalesce(o.cod_expected, o.total) || ' → ' || p_new_total || ' DT');
  perform mk.notify(o.client_id, 'rescue_offer', jsonb_build_object('order_id', o.id, 'number', o.number, 'old', coalesce(o.cod_expected, o.total), 'new', p_new_total, 'note', left(btrim(coalesce(p_message, '')), 120)));
  if o.driver_id is not null then
    perform mk.notify(o.driver_id, 'rescue_offer_driver', jsonb_build_object('order_id', o.id, 'number', o.number, 'new', p_new_total));
  end if;
  perform mk.notify((select owner_id from mk.companies where id = o.company_id), 'rescue_offer_driver', jsonb_build_object('order_id', o.id, 'number', o.number, 'new', p_new_total));
end $$;

create or replace function public.mk_rescue_answer(p_order uuid, p_accept boolean) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; r mk.rescue_offers;
begin
  select * into o from mk.orders where id = p_order and client_id = auth.uid() for update;
  if o.id is null then raise exception 'Commande introuvable.'; end if;
  select * into r from mk.rescue_offers where order_id = p_order and status = 'pending' for update;
  if r.id is null then raise exception 'Cette offre n''est plus valable.'; end if;
  if o.status not in ('refused', 'failed') then
    update mk.rescue_offers set status = 'expired', answered_at = now() where id = r.id;
    raise exception 'Cette offre n''est plus valable.';
  end if;
  if p_accept then
    update mk.rescue_offers set status = 'accepted', answered_at = now() where id = r.id;
    update mk.refusals set status = 'cancelled', decision_note = 'Offre du commerçant acceptée', decided_at = now() where order_id = p_order;
    update mk.orders set status = 'out_for_delivery', cod_expected = r.new_total, total = r.new_total,
           discount = coalesce(discount, 0) + greatest(r.old_total - r.new_total, 0), reason = null, updated_at = now() where id = p_order;
    perform mk.event(p_order, 'rescue_accepted', 'client', r.new_total || ' DT');
    perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'rescue_accepted', jsonb_build_object('order_id', o.id, 'number', o.number, 'new', r.new_total));
    if o.driver_id is not null then perform mk.notify(o.driver_id, 'rescue_accepted', jsonb_build_object('order_id', o.id, 'number', o.number, 'new', r.new_total)); end if;
    perform mk.notify((select owner_id from mk.companies where id = o.company_id), 'rescue_accepted', jsonb_build_object('order_id', o.id, 'number', o.number, 'new', r.new_total));
  else
    update mk.rescue_offers set status = 'declined', answered_at = now() where id = r.id;
    perform mk.event(p_order, 'rescue_declined', 'client', null);
    perform mk.notify((select owner_id from mk.merchants where id = o.merchant_id), 'rescue_declined', jsonb_build_object('order_id', o.id, 'number', o.number));
    if o.driver_id is not null then perform mk.notify(o.driver_id, 'rescue_declined', jsonb_build_object('order_id', o.id, 'number', o.number)); end if;
  end if;
end $$;

create or replace function public.mk_order_rescue(p_order uuid) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare o mk.orders;
begin
  select * into o from mk.orders where id = p_order;
  if o.id is null or not (o.client_id = auth.uid() or o.merchant_id = mk.my_merchant() or o.driver_id = auth.uid()
                          or o.company_id = mk.my_company('manager') or mk.staff_can('any')) then return null; end if;
  return (select to_jsonb(r) from mk.rescue_offers r where r.order_id = p_order order by created_at desc limit 1);
end $$;

-- Le retour au commerçant fait expirer une offre restée sans réponse
create or replace function mk.trg_rescue_expire() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if new.status in ('returning', 'returned') and old.status is distinct from new.status then
    update mk.rescue_offers set status = 'expired', answered_at = now() where order_id = new.id and status = 'pending';
  end if;
  return null;
end $$;
drop trigger if exists mk_orders_rescue_expire on mk.orders;
create trigger mk_orders_rescue_expire after update of status on mk.orders for each row execute function mk.trg_rescue_expire();

-- ------------------------------------------------------------------ Mes achats (client)
create or replace function public.mk_my_purchases() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare uid uuid := auth.uid(); a mk.accounts; lim int := mk.setting_num('protection', 'refusal_limit', 3)::int;
begin
  if uid is null then raise exception 'Connectez-vous.'; end if;
  select * into a from mk.accounts where user_id = uid;
  return jsonb_build_object(
    'orders', (select count(*) from mk.orders where client_id = uid),
    'delivered', (select count(*) from mk.orders where client_id = uid and status = 'delivered'),
    'in_progress', (select count(*) from mk.orders where client_id = uid and status in ('pending_merchant', 'accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')),
    'refused', (select count(*) from mk.orders where client_id = uid and status in ('refused', 'failed')),
    'cancelled', (select count(*) from mk.orders where client_id = uid and status in ('cancelled', 'rejected')),
    'spent', (select coalesce(sum(total), 0) from mk.orders where client_id = uid and status = 'delivered'),
    'saved', (select coalesce(sum(discount), 0) from mk.orders where client_id = uid and status = 'delivered'),
    'post_orders', (select count(*) from mk.product_requests where client_id = uid),
    'refusals', mk.refusal_count(uid, a.phone8), 'limit', lim,
    'since', (select min(created_at) from mk.orders where client_id = uid),
    'shops', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'n', z.n, 'spent', z.spent) order by z.n desc), '[]')
              from (select merchant_id, count(*) n, coalesce(sum(total) filter (where status = 'delivered'), 0) spent from mk.orders where client_id = uid group by 1 order by 2 desc limit 5) z
              join mk.merchants m on m.id = z.merchant_id),
    'months', (select coalesce(jsonb_agg(jsonb_build_object('month', mo, 'n', n, 'spent', spent) order by mo), '[]')
               from (select to_char(created_at, 'YYYY-MM') mo, count(*) n, coalesce(sum(total) filter (where status = 'delivered'), 0) spent
                       from mk.orders where client_id = uid and created_at > now() - interval '6 months' group by 1) z),
    'codes', (select coalesce(jsonb_agg(jsonb_build_object('code', code, 'kind', kind, 'value', value, 'ends_at', ends_at) order by created_at desc), '[]')
              from mk.promo_codes where owner_id = uid and active and used < coalesce(max_uses, 1) and (ends_at is null or ends_at > now())));
end $$;

-- ------------------------------------------------------------------ Droits
do $$ declare f text; begin
  foreach f in array array['public.mk_dispute_detail(uuid)', 'public.mk_admin_dispute_step(uuid, text, text, text, numeric, text)', 'public.mk_dispute_accept(uuid, boolean, text)',
    'public.mk_dispute_client_legal(uuid, boolean)', 'public.mk_admin_fund()', 'public.mk_admin_fund_add(numeric, text)', 'public.mk_admin_charge_paid(bigint)',
    'public.mk_merchant_charges()', 'public.mk_merchant_rescue_offer(uuid, numeric, text)', 'public.mk_rescue_answer(uuid, boolean)', 'public.mk_order_rescue(uuid)',
    'public.mk_my_purchases()'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke all on function mk.dispute_apply(mk.disputes) from public, anon, authenticated;
revoke all on function mk.dispute_notify(mk.disputes, text, jsonb) from public, anon, authenticated;
revoke all on function mk.dispute_log(uuid, text, text, text) from public, anon, authenticated;
