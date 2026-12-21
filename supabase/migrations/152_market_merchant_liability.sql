-- 152 : le commerçant fautif paie (frais LENA + indemnisation du client), dettes, blocage automatique,
--       et sanction après le comité juridique (blocage direct, retour seulement après paiement des frais du comité).

update mk.settings set value = value || jsonb_build_object(
    'legal_committee_fee_merchant', coalesce((value->>'legal_committee_fee_merchant')::numeric, 150),
    'debt_days', coalesce((value->>'debt_days')::int, 15),
    'debt_limit', coalesce((value->>'debt_limit')::numeric, 200))
 where key = 'disputes';

alter table mk.merchant_charges drop constraint if exists merchant_charges_dispute_id_key;
alter table mk.merchant_charges add column if not exists kind text not null default 'lena_fee';
do $$ begin
  alter table mk.merchant_charges add constraint merchant_charges_kind_check check (kind in ('lena_fee', 'compensation', 'legal_fee'));
exception when duplicate_object then null; end $$;
create unique index if not exists mk_charges_dispute_kind on mk.merchant_charges (dispute_id, kind) where dispute_id is not null;

alter table mk.merchants add column if not exists block_kind text;
alter table mk.merchants add column if not exists block_note text;
alter table mk.merchants add column if not exists blocked_at timestamptz;
alter table mk.merchants add column if not exists debt_warned_at timestamptz;

-- ===== Dettes et blocage
create or replace function mk.merchant_unblock_if_clear(p_merchant uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants;
begin
  select * into m from mk.merchants where id = p_merchant for update;
  if m.block_kind is null then return; end if;
  if exists (select 1 from mk.merchant_charges where merchant_id = p_merchant and paid_at is null) then return; end if;
  update mk.merchants set status = 'approved', block_kind = null, block_note = null, blocked_at = null, debt_warned_at = null, updated_at = now() where id = p_merchant;
  insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', p_merchant, 'unblocked', 'Frais payés', auth.uid());
  perform mk.notify(m.owner_id, 'merchant_unblocked', jsonb_build_object('name', m.name));
end $$;

create or replace function mk.merchant_debt_check(p_merchant uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare m mk.merchants; s jsonb := coalesce((select value from mk.settings where key = 'disputes'), '{}');
        due numeric; oldest timestamptz; days int := coalesce((s->>'debt_days')::int, 15); lim numeric := coalesce((s->>'debt_limit')::numeric, 200);
begin
  select * into m from mk.merchants where id = p_merchant;
  if m.id is null or m.status <> 'approved' then return; end if;
  select coalesce(sum(amount), 0), min(created_at) into due, oldest from mk.merchant_charges where merchant_id = p_merchant and paid_at is null;
  if due <= 0 then return; end if;
  if due >= lim or oldest < now() - make_interval(days => days) then
    update mk.merchants set status = 'suspended', block_kind = 'debt', blocked_at = now(),
           block_note = 'Frais LENA impayés : ' || due || ' DT', updated_at = now() where id = p_merchant;
    insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', p_merchant, 'blocked', 'Dette ' || due || ' DT', null);
    perform mk.notify(m.owner_id, 'merchant_blocked', jsonb_build_object('reason', 'debt', 'due', due));
    perform mk.notify_admins('merchant_blocked', jsonb_build_object('merchant_id', m.id, 'name', m.name, 'reason', 'debt', 'due', due));
  elsif oldest < now() - make_interval(days => greatest(days - 3, 0)) and (m.debt_warned_at is null or m.debt_warned_at < now() - interval '1 day') then
    update mk.merchants set debt_warned_at = now() where id = p_merchant;
    perform mk.notify(m.owner_id, 'debt_warning', jsonb_build_object('due', due, 'days', 3));
  end if;
end $$;

create or replace function mk.merchants_debt_check() returns void language plpgsql security definer set search_path = mk, public as $$
declare x uuid;
begin
  for x in select distinct merchant_id from mk.merchant_charges where paid_at is null loop
    perform mk.merchant_debt_check(x);
  end loop;
end $$;

create or replace function mk.charge_merchant(p_dispute uuid, p_kind text, p_amount numeric, p_reason text) returns void language plpgsql security definer set search_path = mk, public as $$
declare o mk.orders; mo uuid;
begin
  if coalesce(p_amount, 0) <= 0 then return; end if;
  select o2.* into o from mk.disputes d join mk.orders o2 on o2.id = d.order_id where d.id = p_dispute;
  insert into mk.merchant_charges (merchant_id, dispute_id, amount, reason, kind)
  values (o.merchant_id, p_dispute, p_amount, p_reason, p_kind)
  on conflict (dispute_id, kind) where dispute_id is not null do nothing;
  if found then
    select owner_id into mo from mk.merchants where id = o.merchant_id;
    perform mk.notify(mo, 'charge_new', jsonb_build_object('order_id', o.id, 'number', o.number, 'amount', p_amount, 'kind', p_kind));
    perform mk.merchant_debt_check(o.merchant_id);
  end if;
end $$;

-- Commerçant reconnu fautif, à n'importe quelle étape → frais LENA ; accord appliqué → il rembourse l'indemnisation
create or replace function mk.trg_dispute_charges() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare s jsonb := coalesce((select value from mk.settings where key = 'disputes'), '{}'); num text;
begin
  select o.number into num from mk.orders o where o.id = new.order_id;
  if new.at_fault = 'merchant' and old.at_fault is distinct from 'merchant' then
    perform mk.charge_merchant(new.id, 'lena_fee', coalesce((s->>'lena_fee_merchant')::numeric, 30), 'Frais LENA – litige ' || num);
  end if;
  if new.at_fault = 'merchant' and new.status = 'resolved' and old.status is distinct from 'resolved' and new.comp_type in ('refund', 'voucher', 'free_delivery') then
    perform mk.charge_merchant(new.id, 'compensation',
      case when new.comp_type = 'free_delivery' then coalesce(mk.setting_num('platform', 'default_delivery_fee', 7), 7) else new.comp_value end,
      'Indemnisation du client – litige ' || num);
  end if;
  return null;
end $$;
drop trigger if exists mk_disputes_charges on mk.disputes;
create trigger mk_disputes_charges after update on mk.disputes for each row execute function mk.trg_dispute_charges();

-- L'étape « juridique » n'insère plus elle-même les frais (le déclencheur s'en charge)
do $$ declare d text; old text := '      insert into mk.merchant_charges (merchant_id, dispute_id, amount, reason)
      values (o.merchant_id, p_id, coalesce((s->>''lena_fee_merchant'')::numeric, 0), ''Frais LENA – litige '' || o.number)
      on conflict (dispute_id) do nothing;'; begin
  d := pg_get_functiondef('public.mk_admin_dispute_step(uuid, text, text, text, numeric, text)'::regprocedure);
  if position(old in d) > 0 then
    execute replace(d, old, '      null;');
  elsif position('merchant_charges' in d) > 0 then
    raise exception 'mk_admin_dispute_step : motif introuvable';
  end if;
end $$;

-- Sanction : le commerçant fautif refuse le comité juridique → blocage direct + frais du comité
create or replace function public.mk_admin_merchant_sanction(p_dispute uuid, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare d mk.disputes; o mk.orders; m mk.merchants; s jsonb := coalesce((select value from mk.settings where key = 'disputes'), '{}');
        fee numeric := coalesce((s->>'legal_committee_fee_merchant')::numeric, 150);
begin
  perform mk.alog('merchant_sanction', 'admin', p_dispute::text, left(coalesce(p_note, ''), 300));
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if char_length(btrim(coalesce(p_note, ''))) < 3 then raise exception 'Écrivez la raison.'; end if;
  select * into d from mk.disputes where id = p_dispute for update;
  if d.id is null or d.stage <> 'legal' or d.at_fault is distinct from 'merchant' then raise exception 'Le commerçant doit être reconnu fautif au stade juridique.'; end if;
  select * into o from mk.orders where id = d.order_id;
  select * into m from mk.merchants where id = o.merchant_id for update;
  perform mk.charge_merchant(d.id, 'legal_fee', fee, 'Frais du comité juridique LENA – litige ' || o.number);
  update mk.merchants set status = 'suspended', block_kind = 'legal', blocked_at = now(),
         block_note = left(btrim(p_note), 300), updated_at = now() where id = m.id;
  update mk.disputes set legal_note = coalesce(legal_note || E'\n', '') || 'Sanction : ' || left(btrim(p_note), 1000) where id = d.id;
  perform mk.dispute_log(d.id, 'legal', 'admin', 'Commerçant bloqué : ' || btrim(p_note));
  insert into mk.review_events (target, target_id, status, note, by_user) values ('merchant', m.id, 'blocked', left(btrim(p_note), 300), auth.uid());
  perform mk.notify(m.owner_id, 'merchant_blocked', jsonb_build_object('reason', 'legal', 'note', left(btrim(p_note), 120), 'number', o.number,
    'due', (select coalesce(sum(amount), 0) from mk.merchant_charges where merchant_id = m.id and paid_at is null)));
end $$;

-- Paiement d'un frais : l'indemnisation retourne au fonds ; plus de dette → déblocage automatique
create or replace function public.mk_admin_charge_paid(p_id bigint) returns void language plpgsql security definer set search_path = mk, public as $$
declare c mk.merchant_charges;
begin
  perform mk.alog('charge_paid', 'admin', p_id::text, null);
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  update mk.merchant_charges set paid_at = now() where id = p_id and paid_at is null returning * into c;
  if c.id is null then return; end if;
  if c.kind = 'compensation' then
    insert into mk.compensation_fund (kind, amount, note, dispute_id, created_by) values ('in', c.amount, 'Remboursement commerçant – ' || coalesce(c.reason, ''), c.dispute_id, auth.uid());
  end if;
  perform mk.merchant_unblock_if_clear(c.merchant_id);
end $$;

create or replace function public.mk_merchant_charges() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('amount', amount, 'reason', reason, 'kind', kind, 'paid_at', paid_at, 'at', created_at) order by id desc), '[]')
    from mk.merchant_charges where merchant_id = mk.my_merchant()
$$;

do $$ declare d text; begin
  d := pg_get_functiondef('public.mk_admin_fund()'::regprocedure);
  if position('''kind'', c.kind' in d) = 0 then
    if position('jsonb_build_object(''id'', c.id,' in d) = 0 then raise exception 'mk_admin_fund : motif introuvable'; end if;
    execute replace(d, 'jsonb_build_object(''id'', c.id,', 'jsonb_build_object(''id'', c.id, ''kind'', c.kind, ''blocked'', m.block_kind,');
  end if;
  d := pg_get_functiondef('public.mk_me()'::regprocedure);
  if position('''block_kind'', m.block_kind' in d) = 0 then
    if position('''kind'', m.kind' in d) = 0 then raise exception 'mk_me : motif introuvable'; end if;
    execute replace(d, '''kind'', m.kind', '''kind'', m.kind, ''block_kind'', m.block_kind, ''block_note'', m.block_note');
  end if;
end $$;

do $$ begin
  perform cron.unschedule('lena-mk-debt');
exception when others then null; end $$;
select cron.schedule('lena-mk-debt', '23 6 * * *', 'select mk.merchants_debt_check()');

revoke all on function public.mk_admin_merchant_sanction(uuid, text) from public, anon;
grant execute on function public.mk_admin_merchant_sanction(uuid, text) to authenticated;
revoke all on function mk.charge_merchant(uuid, text, numeric, text) from public, anon, authenticated;
revoke all on function mk.merchant_debt_check(uuid) from public, anon, authenticated;
revoke all on function mk.merchants_debt_check() from public, anon, authenticated;
revoke all on function mk.merchant_unblock_if_clear(uuid) from public, anon, authenticated;
