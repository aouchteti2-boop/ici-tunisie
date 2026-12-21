-- 156 · Litige : chacun répond à la solution de LENA (oui / non).
--   Les deux acceptent                → accord appliqué.
--   Pas de réponse dans le délai      → vaut acceptation.
--   Au moins un refus                 → LENA rend une décision finale (appliquée tout de suite).
--   Qui n'accepte pas la décision     → comité juridique à ses frais (client 50 DT, commerçant 150 DT), délai 72 h.
--   Recours gagné                     → frais rendus ; l'autre partie (commerçant) les paie.

insert into mk.settings (key, value) values ('disputes', '{}') on conflict (key) do nothing;
update mk.settings set value = value || jsonb_build_object(
  'decision_hours', coalesce((value->>'decision_hours')::int, 48),
  'appeal_hours', coalesce((value->>'appeal_hours')::int, 72)) where key = 'disputes';

alter table mk.disputes add column if not exists client_refused_at timestamptz;
alter table mk.disputes add column if not exists merchant_refused_at timestamptz;
alter table mk.disputes add column if not exists refuse_notes jsonb not null default '{}';
alter table mk.disputes add column if not exists decided_at timestamptz;
alter table mk.disputes add column if not exists appeal_until timestamptz;
alter table mk.disputes add column if not exists appeal_by text;
alter table mk.disputes add column if not exists appeal_won boolean;
alter table mk.disputes drop constraint if exists disputes_stage_check;
alter table mk.disputes add constraint disputes_stage_check check (stage in ('opened', 'mediation', 'agreement', 'decision', 'legal', 'closed'));

-- Les deux ont répondu (ou le délai est passé) : accord ou décision de LENA
create or replace function mk.dispute_agreement_check(p_id uuid, p_timeout boolean default false) returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders;
begin
  select * into d from mk.disputes where id = p_id for update;
  if d.id is null or d.stage <> 'agreement' then return; end if;
  if p_timeout then
    if d.client_accepted_at is null and d.client_refused_at is null then
      update mk.disputes set client_accepted_at = now() where id = p_id;
      perform mk.dispute_log(p_id, 'agreement', 'client', 'Pas de réponse dans le délai : solution acceptée');
    end if;
    if d.merchant_accepted_at is null and d.merchant_refused_at is null then
      update mk.disputes set merchant_accepted_at = now() where id = p_id;
      perform mk.dispute_log(p_id, 'agreement', 'merchant', 'Pas de réponse dans le délai : solution acceptée');
    end if;
    select * into d from mk.disputes where id = p_id;
  end if;
  if (d.client_accepted_at is null and d.client_refused_at is null) or (d.merchant_accepted_at is null and d.merchant_refused_at is null) then
    perform mk.dispute_notify(d, 'dispute_step', jsonb_build_object('note', 'accord'));
    return;
  end if;
  if d.client_refused_at is null and d.merchant_refused_at is null then
    perform mk.dispute_apply(d);
    return;
  end if;
  select * into o from mk.orders where id = d.order_id;
  update mk.disputes set stage = 'decision',
         deadline = now() + make_interval(hours => mk.setting_num('disputes', 'decision_hours', 48)::int) where id = p_id;
  perform mk.dispute_log(p_id, 'decision', 'admin', 'Solution refusée : LENA rend une décision finale');
  select * into d from mk.disputes where id = p_id;
  perform mk.dispute_notify(d, 'dispute_step', jsonb_build_object('note', 'decision'));
  perform mk.notify_admins('dispute_reply', jsonb_build_object('order_id', o.id, 'number', o.number));
end $$;

create or replace function public.mk_dispute_accept(p_id uuid, p_accept boolean, p_note text default null) returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders; me text;
begin
  select * into d from mk.disputes where id = p_id for update;
  if d.id is null or d.stage <> 'agreement' then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  me := case when o.client_id = auth.uid() then 'client' when o.merchant_id = mk.my_merchant() then 'merchant' end;
  if me is null then raise exception 'Litige introuvable.'; end if;
  if (me = 'client' and (d.client_accepted_at is not null or d.client_refused_at is not null))
     or (me = 'merchant' and (d.merchant_accepted_at is not null or d.merchant_refused_at is not null)) then
    raise exception 'Vous avez déjà répondu.';
  end if;
  if not p_accept then
    if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
    if me = 'client' then update mk.disputes set client_refused_at = now(), refuse_notes = refuse_notes || jsonb_build_object('client', left(btrim(p_note), 500)) where id = p_id;
    else update mk.disputes set merchant_refused_at = now(), refuse_notes = refuse_notes || jsonb_build_object('merchant', left(btrim(p_note), 500)) where id = p_id; end if;
    perform mk.dispute_log(p_id, 'agreement', me, 'Refuse la solution : ' || btrim(p_note));
  else
    if me = 'client' then update mk.disputes set client_accepted_at = now() where id = p_id;
    else update mk.disputes set merchant_accepted_at = now() where id = p_id; end if;
    perform mk.dispute_log(p_id, 'agreement', me, 'S''engage à respecter l''accord');
  end if;
  perform mk.dispute_agreement_check(p_id, false);
end $$;

-- Accord signé, ou décision finale de LENA : indemnisation + clôture
create or replace function mk.dispute_apply(d mk.disputes) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; code text; fee numeric; final boolean := d.decided_at is not null;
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
  update mk.disputes set status = 'resolved', resolution = coalesce(d.proposal, resolution), resolved_at = now(), stage = 'closed', comp_code = code, deadline = null,
         appeal_until = case when final then now() + make_interval(hours => mk.setting_num('disputes', 'appeal_hours', 72)::int) end
   where id = d.id;
  perform mk.dispute_log(d.id, 'closed', 'admin',
    case when final then 'Décision finale de LENA appliquée' else 'Accord signé par le client et le commerçant' end || coalesce(' · code ' || code, ''));
  perform mk.agreement_version(d.order_id, case when final then 'Décision finale de LENA : ' else 'Accord de litige : ' end || coalesce(d.proposal, ''),
    jsonb_build_object('dispute', jsonb_build_object('proposal', d.proposal, 'comp_type', d.comp_type, 'comp_value', d.comp_value, 'code', code, 'final', final, 'at', now())));
  select * into d from mk.disputes where id = d.id;
  perform mk.dispute_notify(d, 'dispute_decided', jsonb_build_object('status', 'resolved', 'final', final, 'note', left(coalesce(d.proposal, ''), 120)));
end $$;

-- Admin : médiation / proposer / décision finale / juridique / clore
create or replace function public.mk_admin_dispute_step(p_id uuid, p_action text, p_note text, p_comp_type text default null, p_comp_value numeric default null, p_at_fault text default null)
returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; s jsonb := coalesce((select value from mk.settings where key = 'disputes'), '{}'); o mk.orders;
begin
  perform mk.alog('dispute_' || p_action, 'admin', p_id::text, left(coalesce(p_note, ''), 300));
  if not mk.staff_can('support') then raise exception 'Réservé à l''équipe LENA.'; end if;
  if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  if p_at_fault is not null and p_at_fault not in ('merchant', 'client') then raise exception 'Valeur invalide.'; end if;
  select * into d from mk.disputes where id = p_id for update;
  if d.id is null then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  if p_action in ('propose', 'decide') then
    if d.status <> 'open' then raise exception 'Litige introuvable.'; end if;
    if p_comp_type is not null and p_comp_type not in ('refund', 'voucher', 'free_delivery', 'promo') then raise exception 'Valeur invalide.'; end if;
    if p_comp_type is not null and coalesce(p_comp_value, 0) <= 0 then raise exception 'Montant invalide.'; end if;
  end if;
  if p_action = 'mediation' then
    if d.status <> 'open' then raise exception 'Litige introuvable.'; end if;
    update mk.disputes set stage = 'mediation', deadline = now() + make_interval(hours => coalesce((s->>'mediation_hours')::int, 72)) where id = p_id;
    perform mk.dispute_log(p_id, 'mediation', 'admin', btrim(p_note));
  elsif p_action = 'propose' then
    if d.stage = 'decision' then raise exception 'La solution a été refusée : rendez la décision finale.'; end if;
    update mk.disputes set stage = 'agreement', proposal = left(btrim(p_note), 2000), comp_type = p_comp_type, comp_value = p_comp_value,
           client_accepted_at = null, merchant_accepted_at = null, client_refused_at = null, merchant_refused_at = null, refuse_notes = '{}',
           at_fault = coalesce(p_at_fault, at_fault), deadline = now() + interval '72 hours' where id = p_id;
    perform mk.dispute_log(p_id, 'agreement', 'admin', btrim(p_note) || coalesce(' · ' || mk.comp_label(p_comp_type, p_comp_value), ''));
  elsif p_action = 'decide' then
    update mk.disputes set proposal = left(btrim(p_note), 2000), comp_type = p_comp_type, comp_value = p_comp_value,
           at_fault = coalesce(p_at_fault, at_fault), decided_at = now() where id = p_id;
    perform mk.dispute_log(p_id, 'decision', 'admin', 'Décision finale : ' || btrim(p_note) || coalesce(' · ' || mk.comp_label(p_comp_type, p_comp_value), ''));
    select * into d from mk.disputes where id = p_id;
    perform mk.dispute_apply(d);
    return;
  elsif p_action = 'legal' then
    update mk.disputes set stage = 'legal', legal_by = coalesce(legal_by, 'lena'), legal_note = left(btrim(p_note), 2000),
           at_fault = coalesce(p_at_fault, at_fault), deadline = null where id = p_id;
    perform mk.dispute_log(p_id, 'legal', 'admin', btrim(p_note));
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

create or replace function mk.comp_label(p_type text, p_value numeric) returns text language sql immutable as $$
  select case p_type when 'refund' then 'Remboursement ' || p_value || ' DT' when 'voucher' then 'Bon d''achat ' || p_value || ' DT'
                     when 'free_delivery' then 'Livraison offerte' when 'promo' then 'Réduction ' || p_value || ' %' end
$$;

-- Contester la décision finale : comité juridique aux frais de celui qui conteste
create or replace function public.mk_dispute_appeal(p_id uuid, p_accept_fees boolean) returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders; me text; fee numeric;
begin
  select * into d from mk.disputes where id = p_id for update;
  if d.id is null then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  me := case when o.client_id = auth.uid() then 'client' when o.merchant_id = mk.my_merchant() then 'merchant' end;
  if me is null then raise exception 'Litige introuvable.'; end if;
  if d.decided_at is null or d.legal_by is not null or d.appeal_until is null or d.appeal_until < now() then raise exception 'Le délai de recours est terminé.'; end if;
  if not coalesce(p_accept_fees, false) then raise exception 'Acceptez d''abord les frais.'; end if;
  fee := case when me = 'client' then mk.setting_num('disputes', 'legal_fee_client', 50) else mk.setting_num('disputes', 'legal_committee_fee_merchant', 150) end;
  update mk.disputes set stage = 'legal', legal_by = me, appeal_by = me, legal_fee = fee, deadline = null where id = p_id;
  if me = 'merchant' then
    perform mk.charge_merchant(p_id, 'legal_fee', fee, 'Frais du comité juridique (recours du commerçant) – litige ' || o.number);
  end if;
  perform mk.dispute_log(p_id, 'legal', me, 'Conteste la décision : comité juridique à ses frais (' || fee || ' DT)');
  select * into d from mk.disputes where id = p_id;
  perform mk.dispute_notify(d, 'dispute_step', jsonb_build_object('note', 'legal'));
  perform mk.notify_admins('dispute_reply', jsonb_build_object('order_id', o.id, 'number', o.number));
end $$;

-- Admin : résultat du comité juridique après un recours
create or replace function public.mk_admin_appeal_result(p_id uuid, p_won boolean, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders; mid uuid;
begin
  perform mk.alog('dispute_appeal_result', 'admin', p_id::text, left(coalesce(p_note, ''), 300));
  if not mk.staff_can('support') then raise exception 'Réservé à l''équipe LENA.'; end if;
  if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  select * into d from mk.disputes where id = p_id for update;
  if d.id is null or d.stage <> 'legal' or d.appeal_by is null or p_won is null then raise exception 'Litige introuvable.'; end if;
  select * into o from mk.orders where id = d.order_id;
  mid := o.merchant_id;
  if p_won and d.appeal_by = 'merchant' then
    update mk.merchant_charges set paid_at = now(), reason = reason || ' (annulé : recours gagné)'
     where dispute_id = p_id and kind = 'legal_fee' and paid_at is null;
    perform mk.merchant_unblock_if_clear(mid);
  elsif p_won and d.appeal_by = 'client' then
    perform mk.charge_merchant(p_id, 'legal_fee', d.legal_fee, 'Frais juridiques du client à rembourser – litige ' || o.number);
  end if;
  update mk.disputes set stage = 'closed', appeal_won = p_won, deadline = null,
         legal_note = coalesce(legal_note || E'\n', '') || left(btrim(p_note), 1000) where id = p_id;
  perform mk.dispute_log(p_id, 'closed', 'admin',
    case when p_won then 'Comité : recours gagné, frais remboursés' || case when d.appeal_by = 'client' then ' (payés par le commerçant)' else '' end
         else 'Comité : recours rejeté, la décision de LENA est maintenue' end || ' · ' || btrim(p_note));
  select * into d from mk.disputes where id = p_id;
  perform mk.dispute_notify(d, 'dispute_decided', jsonb_build_object('status', 'resolved', 'note', left(btrim(p_note), 120)));
end $$;

-- Ce que voient le client et le commerçant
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
    'legal_fee_merchant', coalesce((s->>'legal_committee_fee_merchant')::numeric, 150),
    'events', (select coalesce(jsonb_agg(jsonb_build_object('stage', e.stage, 'role', e.role, 'note', e.note, 'at', e.created_at) order by e.id), '[]')
               from mk.dispute_events e where e.dispute_id = d.id),
    'can_respond', d.status = 'open' and d.stage = 'opened' and d.response is null and me <> d.role and me <> 'admin',
    'can_accept', d.stage = 'agreement' and ((me = 'client' and d.client_accepted_at is null and d.client_refused_at is null)
                                          or (me = 'merchant' and d.merchant_accepted_at is null and d.merchant_refused_at is null)),
    'can_legal', me = 'client' and d.role = 'client' and d.status = 'rejected' and d.legal_by is null,
    'can_appeal', me in ('client', 'merchant') and d.decided_at is not null and d.legal_by is null and d.appeal_until > now(),
    'appeal_fee', case when me = 'client' then (s->>'legal_fee_client')::numeric else coalesce((s->>'legal_committee_fee_merchant')::numeric, 150) end);
end $$;

-- Délais : solution sans réponse = acceptée ; décision en retard = rappel à l'équipe
create or replace function mk.disputes_deadline_tick() returns void language plpgsql security definer set search_path = mk, public as $$
declare r record;
begin
  for r in select id from mk.disputes where stage = 'agreement' and status = 'open' and deadline < now() loop
    perform mk.dispute_agreement_check(r.id, true);
  end loop;
  for r in select d.id, o.id oid, o.number from mk.disputes d join mk.orders o on o.id = d.order_id
            where d.stage = 'decision' and d.status = 'open' and d.deadline < now() loop
    update mk.disputes set deadline = now() + interval '12 hours' where id = r.id;
    perform mk.notify_admins('dispute_reply', jsonb_build_object('order_id', r.oid, 'number', r.number, 'late', true));
  end loop;
end $$;

do $$ begin
  perform cron.unschedule('lena-mk-dispute-deadlines');
exception when others then null; end $$;
select cron.schedule('lena-mk-dispute-deadlines', '7 * * * *', 'select mk.disputes_deadline_tick()');

revoke all on function mk.dispute_agreement_check(uuid, boolean) from public, anon, authenticated;
revoke all on function mk.disputes_deadline_tick() from public, anon, authenticated;
revoke all on function public.mk_dispute_appeal(uuid, boolean) from public, anon;
revoke all on function public.mk_admin_appeal_result(uuid, boolean, text) from public, anon;
grant execute on function public.mk_dispute_appeal(uuid, boolean) to authenticated;
grant execute on function public.mk_admin_appeal_result(uuid, boolean, text) to authenticated;
