-- 154 : comité juridique LENA (avocats : nom, e-mail, téléphone) alerté par e-mail + SMS quand un litige passe au juridique ;
--       adresse de la boutique dans les tâches du livreur (carte dans l'application).

create table if not exists mk.legal_members (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  email text,
  phone text,
  role text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table mk.legal_members enable row level security;

create table if not exists mk.legal_alerts (
  id bigserial primary key,
  dispute_id uuid not null references mk.disputes(id) on delete cascade,
  member_id uuid references mk.legal_members(id) on delete set null,
  channel text not null check (channel in ('email', 'sms')),
  target text,
  status text not null default 'pending',
  error text,
  created_at timestamptz not null default now()
);
create index if not exists mk_legal_alerts_d on mk.legal_alerts (dispute_id, id desc);
alter table mk.legal_alerts enable row level security;

-- ===== Admin : membres du comité
create or replace function public.mk_admin_legal_members() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'members', (select coalesce(jsonb_agg(to_jsonb(m) order by m.active desc, m.name), '[]') from mk.legal_members m),
    'alerts', (select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'number', o.number, 'member', lm.name, 'channel', a.channel, 'target', a.target,
                 'status', a.status, 'error', a.error, 'at', a.created_at) order by a.id desc), '[]')
               from (select * from mk.legal_alerts order by id desc limit 60) a join mk.disputes d on d.id = a.dispute_id
               join mk.orders o on o.id = d.order_id left join mk.legal_members lm on lm.id = a.member_id));
end $$;

create or replace function public.mk_admin_legal_member_save(p_id uuid, p_name text, p_email text, p_phone text, p_role text, p_active boolean)
returns uuid language plpgsql security definer set search_path = mk, public as $$
declare v uuid; e text := nullif(lower(btrim(coalesce(p_email, ''))), ''); ph text := nullif(btrim(coalesce(p_phone, '')), '');
begin
  perform mk.alog('legal_member_save', 'admin', coalesce(p_id::text, 'new'), left(coalesce(p_name, ''), 100));
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 then raise exception 'Nom obligatoire.'; end if;
  if e is null and ph is null then raise exception 'Indiquez au moins un e-mail ou un téléphone.'; end if;
  if e is not null and e !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then raise exception 'E-mail invalide.'; end if;
  if ph is not null and mk.phone8(ph) is null then raise exception 'Téléphone invalide.'; end if;
  if p_id is null then
    insert into mk.legal_members (name, email, phone, role, active) values (btrim(p_name), e, ph, nullif(btrim(coalesce(p_role, '')), ''), coalesce(p_active, true))
    returning id into v;
  else
    update mk.legal_members set name = btrim(p_name), email = e, phone = ph, role = nullif(btrim(coalesce(p_role, '')), ''),
           active = coalesce(p_active, active), updated_at = now() where id = p_id returning id into v;
    if v is null then raise exception 'Membre introuvable.'; end if;
  end if;
  return v;
end $$;

-- ===== Envoi : la base appelle la fonction mk-legal-alert (même secret que les notifications)
create or replace function mk.legal_alert_send(p_dispute uuid) returns void language plpgsql security definer set search_path = mk, public as $$
declare c record;
begin
  if not exists (select 1 from mk.legal_members where active) then return; end if;
  select * into c from public.push_config where id = 1;
  if c.function_url is null or c.secret is null then return; end if;
  perform net.http_post(
    url := replace(c.function_url, '/functions/v1/push', '/functions/v1/mk-legal-alert'),
    body := jsonb_build_object('dispute_id', p_dispute),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', c.secret)
      || case when c.auth_key like 'eyJ%' then jsonb_build_object('Authorization', 'Bearer ' || c.auth_key, 'apikey', c.auth_key) else '{}'::jsonb end,
    timeout_milliseconds := 8000);
exception when others then null;
end $$;

create or replace function mk.trg_dispute_legal_alert() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if new.stage = 'legal' and old.stage is distinct from 'legal' then
    perform mk.legal_alert_send(new.id);
  end if;
  return null;
end $$;
drop trigger if exists mk_disputes_legal_alert on mk.disputes;
create trigger mk_disputes_legal_alert after update on mk.disputes for each row execute function mk.trg_dispute_legal_alert();

create or replace function public.mk_admin_legal_notify(p_dispute uuid) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  perform mk.alog('legal_notify', 'admin', p_dispute::text, null);
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if not exists (select 1 from mk.disputes where id = p_dispute and stage = 'legal') then raise exception 'Le litige doit être au stade juridique.'; end if;
  if not exists (select 1 from mk.legal_members where active) then raise exception 'Ajoutez d''abord les membres du comité juridique.'; end if;
  perform mk.legal_alert_send(p_dispute);
end $$;

-- Réservé au serveur (fonction mk-legal-alert) : dossier + destinataires, puis journal des envois
create or replace function public.mk_legal_alert_payload(p_dispute uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'dispute', jsonb_build_object('id', d.id, 'number', o.number, 'reason', d.reason, 'details', d.details, 'response', d.response,
       'at_fault', d.at_fault, 'legal_by', d.legal_by, 'legal_note', d.legal_note, 'total', o.total, 'opened_at', d.created_at,
       'client', o.customer_name, 'client_phone', o.phone, 'merchant', m.name, 'merchant_phone', m.phone, 'merchant_kind', m.kind,
       'events', (select coalesce(jsonb_agg(jsonb_build_object('stage', e.stage, 'role', e.role, 'note', e.note, 'at', e.created_at) order by e.id), '[]')
                  from mk.dispute_events e where e.dispute_id = d.id)),
    'members', (select coalesce(jsonb_agg(jsonb_build_object('id', lm.id, 'name', lm.name, 'email', lm.email, 'phone', lm.phone)), '[]')
                from mk.legal_members lm where lm.active))
  from mk.disputes d join mk.orders o on o.id = d.order_id join mk.merchants m on m.id = o.merchant_id where d.id = p_dispute
$$;

create or replace function public.mk_legal_alert_log(p_dispute uuid, p_member uuid, p_channel text, p_target text, p_status text, p_error text)
returns void language sql security definer set search_path = mk, public as $$
  insert into mk.legal_alerts (dispute_id, member_id, channel, target, status, error)
  values (p_dispute, p_member, p_channel, left(p_target, 120), left(p_status, 30), left(p_error, 300));
$$;

-- ===== Livreur : adresse de la boutique (aller récupérer le colis / retour)
do $$ declare d text; begin
  d := pg_get_functiondef('public.mk_driver_tasks(text)'::regprocedure);
  if position('''merchant_address''' in d) = 0 then
    if position('''merchant_phone'', m.phone,' in d) = 0 then raise exception 'mk_driver_tasks : motif introuvable'; end if;
    execute replace(d, '''merchant_phone'', m.phone,', '''merchant_phone'', m.phone, ''merchant_address'', m.address, ''merchant_governorate'', m.governorate,');
  end if;
end $$;

revoke all on function public.mk_admin_legal_members() from public, anon;
revoke all on function public.mk_admin_legal_member_save(uuid, text, text, text, text, boolean) from public, anon;
revoke all on function public.mk_admin_legal_notify(uuid) from public, anon;
grant execute on function public.mk_admin_legal_members() to authenticated;
grant execute on function public.mk_admin_legal_member_save(uuid, text, text, text, text, boolean) to authenticated;
grant execute on function public.mk_admin_legal_notify(uuid) to authenticated;
revoke all on function public.mk_legal_alert_payload(uuid) from public, anon, authenticated;
revoke all on function public.mk_legal_alert_log(uuid, uuid, text, text, text, text) from public, anon, authenticated;
grant execute on function public.mk_legal_alert_payload(uuid) to service_role;
grant execute on function public.mk_legal_alert_log(uuid, uuid, text, text, text, text) to service_role;
revoke all on function mk.legal_alert_send(uuid) from public, anon, authenticated;
