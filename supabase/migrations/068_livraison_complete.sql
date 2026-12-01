-- 068 — Livraisons complètes : discussion livreur ↔ client, signaler un problème, suspension propre,
-- suivi admin des courses, expiration du permis, plafond de prix.

-- ---------------------------------------------------------------- 1) Discussion dans l'app
create table if not exists public.delivery_messages (
  id bigint generated always as identity primary key,
  job_id uuid not null references public.delivery_jobs(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text not null check (length(btrim(body)) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists delivery_messages_job_idx on public.delivery_messages (job_id, id);
create index if not exists delivery_messages_sender_idx on public.delivery_messages (sender_id);
alter table public.delivery_messages enable row level security;

-- Peut discuter : le demandeur et le livreur (une fois la course acceptée, jusqu'à 3 jours après)
create or replace function public.delivery_can_chat(j public.delivery_jobs, me uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select j.driver_id is not null and (me = j.requester_id or me = j.driver_id)
     and j.status in ('accepted', 'picked_up', 'delivered', 'cancelled')
     and coalesce(j.delivered_at, j.cancelled_at, now()) > now() - interval '3 days'
$$;
revoke all on function public.delivery_can_chat(public.delivery_jobs, uuid) from public, anon, authenticated;

create or replace function public.delivery_chat(p_job uuid)
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs;
begin
  select * into j from delivery_jobs where id = p_job;
  if j.id is null or not (me = j.requester_id or me = j.driver_id) then return; end if;
  return query
    select jsonb_build_object('id', m.id, 'mine', m.sender_id = me, 'body', m.body, 'created_at', m.created_at)
      from delivery_messages m where m.job_id = p_job order by m.id desc limit 200;
end $$;

create or replace function public.delivery_chat_send(p_job uuid, p_body text)
returns bigint language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs; mid bigint; other uuid; txt text := btrim(coalesce(p_body, ''));
begin
  select * into j from delivery_jobs where id = p_job;
  if j.id is null or not public.delivery_can_chat(j, me) then raise exception 'Discussion indisponible pour cette course.'; end if;
  if length(txt) = 0 or length(txt) > 500 then raise exception 'Message vide ou trop long (500 caractères).'; end if;
  if (select count(*) from delivery_messages where sender_id = me and created_at > now() - interval '1 minute') >= 15 then
    raise exception 'Trop de messages, patientez un instant.';
  end if;
  insert into delivery_messages (job_id, sender_id, body) values (p_job, me, txt) returning id into mid;
  other := case when me = j.driver_id then j.requester_id else j.driver_id end;
  perform public.notify(other, 'delivery_message', jsonb_build_object('job_id', p_job, 'preview', left(txt, 80)));
  return mid;
end $$;

-- ---------------------------------------------------------------- 2) Signaler un problème
create table if not exists public.delivery_issues (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.delivery_jobs(id) on delete cascade,
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('damaged', 'missing', 'late', 'behavior', 'payment', 'no_show', 'other')),
  details text check (details is null or length(details) <= 1000),
  status text not null default 'open' check (status in ('open', 'resolved')),
  admin_note text,
  created_at timestamptz not null default now(),
  resolved_at timestamptz
);
create index if not exists delivery_issues_job_idx on public.delivery_issues (job_id);
create index if not exists delivery_issues_reporter_idx on public.delivery_issues (reporter_id);
create index if not exists delivery_issues_open_idx on public.delivery_issues (created_at desc) where status = 'open';
alter table public.delivery_issues enable row level security;

create or replace function public.delivery_report_issue(p_job uuid, p_kind text, p_details text)
returns uuid language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs; iid uuid;
begin
  select * into j from delivery_jobs where id = p_job;
  if j.id is null or not (me = j.requester_id or me = j.driver_id
       or exists (select 1 from commerce_orders o where o.id = j.commerce_order_id and o.client_id = me)) then
    raise exception 'Course introuvable.';
  end if;
  if j.driver_id is null then raise exception 'Aucun livreur sur cette course.'; end if;
  if (select count(*) from delivery_issues where job_id = p_job and reporter_id = me) >= 3 then
    raise exception 'Vous avez déjà signalé cette course.';
  end if;
  insert into delivery_issues (job_id, reporter_id, kind, details)
  values (p_job, me, p_kind, nullif(btrim(coalesce(p_details, '')), '')) returning id into iid;
  return iid;
end $$;

create or replace function public.my_delivery_issues(p_job uuid)
returns setof jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', id, 'kind', kind, 'details', details, 'status', status,
                            'admin_note', admin_note, 'created_at', created_at)
    from delivery_issues where job_id = p_job and reporter_id = auth.uid() order by created_at desc
$$;

-- ---------------------------------------------------------------- 3) Livreur suspendu / refusé : ses courses ne restent pas bloquées
create or replace function public.admin_set_driver_status(p_user uuid, p_status text, p_note text)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid; old text; note text := nullif(btrim(coalesce(p_note, '')), ''); r record;
begin
  a := public.admin_begin('pros', false);
  select status into old from driver_profiles where user_id = p_user for update;
  if old is null then raise exception 'Livreur introuvable.'; end if;
  if p_status not in ('approved', 'rejected', 'suspended') then raise exception 'Statut invalide.'; end if;
  if p_status <> 'approved' and note is null then raise exception 'Le motif est obligatoire.'; end if;
  update driver_profiles
     set status = p_status, review_note = note, updated_at = now(),
         is_online = case when p_status = 'approved' then is_online else false end
   where user_id = p_user;
  if p_status <> 'approved' then
    -- courses en cours : annulées, le demandeur est prévenu pour en redemander une
    for r in
      update delivery_jobs set status = 'cancelled', cancelled_at = now(), cancel_reason = 'Livreur indisponible (compte suspendu)'
       where driver_id = p_user and status in ('accepted', 'picked_up')
      returning id, requester_id, commerce_order_id
    loop
      perform public.notify(r.requester_id, 'delivery_cancelled',
                            jsonb_build_object('job_id', r.id, 'by', 'admin', 'reason', 'Livreur indisponible'));
      if r.commerce_order_id is not null then
        update commerce_orders set driver_name = null, driver_phone = null, updated_at = now() where id = r.commerce_order_id;
      end if;
    end loop;
    -- demandes directes encore en attente : refusées
    for r in
      update delivery_jobs set status = 'declined' where driver_id = p_user and status = 'pending'
      returning id, requester_id
    loop
      perform public.notify(r.requester_id, 'delivery_declined', jsonb_build_object('job_id', r.id));
    end loop;
  end if;
  perform public.notify(p_user, 'driver_' || p_status, jsonb_build_object('note', note));
  perform public.admin_log(a, 'driver_status', 'driver', p_user::text, jsonb_build_object('from', old, 'to', p_status, 'note', note));
  return 'ok';
end $$;

-- Compte supprimé (deleted_at) : même traitement pour un livreur
create or replace function public.driver_account_closed() returns trigger
language plpgsql security definer set search_path = public as $$
declare r record;
begin
  if new.deleted_at is not null and old.deleted_at is null and new.role = 'driver' then
    update driver_profiles set is_online = false where user_id = new.id;
    for r in
      update delivery_jobs set status = 'cancelled', cancelled_at = now(), cancel_reason = 'Livreur indisponible'
       where driver_id = new.id and status in ('accepted', 'picked_up')
      returning id, requester_id
    loop
      perform public.notify(r.requester_id, 'delivery_cancelled',
                            jsonb_build_object('job_id', r.id, 'by', 'admin', 'reason', 'Livreur indisponible'));
    end loop;
    update delivery_jobs set status = 'declined' where driver_id = new.id and status = 'pending';
  end if;
  return new;
end $$;
drop trigger if exists driver_account_closed on public.profiles;
create trigger driver_account_closed after update of deleted_at on public.profiles
  for each row execute function public.driver_account_closed();

-- ---------------------------------------------------------------- 4) Admin : courses, détail, problèmes
create or replace function public.admin_list_deliveries(p_status text, p_q text)
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
declare q text := nullif(btrim(coalesce(p_q, '')), '');
begin
  perform public.admin_begin('pros_read', false);
  return query
    select jsonb_build_object(
      'id', j.id, 'status', case when j.status = 'pending' and j.expires_at < now() then 'expired' else j.status end,
      'created_at', j.created_at, 'scheduled_at', j.scheduled_at, 'pickup', j.pickup_address, 'dropoff', j.dropoff_address,
      'price', j.price_offer, 'distance_km', j.distance_km, 'direct', j.direct,
      'requester', btrim(coalesce(rp.first_name, '') || ' ' || coalesce(rp.last_name, '')), 'requester_phone', rp.phone,
      'requester_kind', j.requester_kind, 'shop', pp.business_name,
      'driver', btrim(coalesce(dp.first_name, '') || ' ' || coalesce(dp.last_name, '')), 'driver_phone', dp.phone,
      'governorate', g.name_fr,
      'issues', (select count(*) from delivery_issues i where i.job_id = j.id and i.status = 'open'))
    from delivery_jobs j
    join profiles rp on rp.id = j.requester_id
    left join professional_profiles pp on pp.user_id = j.requester_id
    left join profiles dp on dp.id = j.driver_id
    left join governorates g on g.id = j.governorate_id
    where (p_status is null or p_status = ''
           or (p_status = 'issues' and exists (select 1 from delivery_issues i where i.job_id = j.id and i.status = 'open'))
           or (p_status = 'active' and j.status in ('accepted', 'picked_up'))
           or (p_status = 'expired' and j.status = 'pending' and j.expires_at < now())
           or (p_status = 'pending' and j.status = 'pending' and j.expires_at >= now())
           or j.status = p_status)
      and (q is null or j.pickup_address ilike '%' || q || '%' or j.dropoff_address ilike '%' || q || '%'
           or rp.first_name ilike '%' || q || '%' or rp.last_name ilike '%' || q || '%'
           or dp.first_name ilike '%' || q || '%' or dp.last_name ilike '%' || q || '%'
           or rp.phone ilike '%' || q || '%' or dp.phone ilike '%' || q || '%')
    order by j.created_at desc
    limit 300;
end $$;

create or replace function public.admin_delivery_detail(p_job uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare j delivery_jobs;
begin
  perform public.admin_begin('pros_read', false);
  select * into j from delivery_jobs where id = p_job;
  if j.id is null then raise exception 'Course introuvable.'; end if;
  return to_jsonb(j) - 'delivery_code' || jsonb_build_object(
    'requester', (select jsonb_build_object('name', btrim(coalesce(first_name, '') || ' ' || coalesce(last_name, '')), 'phone', phone)
                    from profiles where id = j.requester_id),
    'shop', (select business_name from professional_profiles where user_id = j.requester_id),
    'driver', case when j.driver_id is not null then public.driver_card(j.driver_id) end,
    'order_number', (select number from commerce_orders where id = j.commerce_order_id),
    'messages', coalesce((select jsonb_agg(jsonb_build_object('from', case when m.sender_id = j.driver_id then 'driver' else 'requester' end,
                                                               'body', m.body, 'at', m.created_at) order by m.id)
                            from delivery_messages m where m.job_id = j.id), '[]'::jsonb),
    'issues', coalesce((select jsonb_agg(jsonb_build_object('id', i.id, 'kind', i.kind, 'details', i.details, 'status', i.status,
                                                             'admin_note', i.admin_note, 'at', i.created_at,
                                                             'by', case when i.reporter_id = j.driver_id then 'driver' else 'requester' end)
                                         order by i.created_at)
                          from delivery_issues i where i.job_id = j.id), '[]'::jsonb),
    'driver_review', (select jsonb_build_object('rating', rating, 'comment', comment) from driver_reviews where job_id = j.id),
    'requester_review', (select jsonb_build_object('rating', rating, 'comment', comment) from requester_reviews where job_id = j.id));
end $$;

create or replace function public.admin_resolve_delivery_issue(p_issue uuid, p_note text)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid; i delivery_issues; note text := nullif(btrim(coalesce(p_note, '')), '');
begin
  a := public.admin_begin('disputes', false);
  if note is null then raise exception 'Écrivez la réponse envoyée à la personne.'; end if;
  update delivery_issues set status = 'resolved', admin_note = note, resolved_at = now()
   where id = p_issue and status = 'open' returning * into i;
  if i.id is null then raise exception 'Signalement introuvable ou déjà traité.'; end if;
  perform public.notify(i.reporter_id, 'delivery_issue_resolved', jsonb_build_object('job_id', i.job_id, 'note', note));
  perform public.admin_log(a, 'delivery_issue', 'delivery', i.job_id::text, jsonb_build_object('issue', p_issue, 'note', note));
  return 'ok';
end $$;

-- ---------------------------------------------------------------- 5) Permis : date d'expiration et rappel
alter table public.driver_profiles
  add column if not exists license_expires date,
  add column if not exists license_reminded_at timestamptz;

create or replace function public.driver_set_license_expiry(p_date date)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_date is not null and p_date < current_date - 1 then raise exception 'Le permis est déjà expiré.'; end if;
  update driver_profiles set license_expires = p_date, license_reminded_at = null, updated_at = now()
   where user_id = auth.uid();
  if not found then raise exception 'Réservé aux livreurs.'; end if;
end $$;

-- En ligne refusé si le permis (motorisé) est expiré
create or replace function public.driver_set_online(p_on boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); d record;
begin
  select * into d from driver_profiles where user_id = me;
  if d.user_id is null then raise exception 'Réservé aux livreurs.'; end if;
  if p_on and d.status <> 'approved' then raise exception 'Votre dossier doit d''abord être validé.'; end if;
  if p_on and d.vehicle in ('moto', 'voiture', 'camionnette') and d.license_expires is not null and d.license_expires < current_date then
    raise exception 'Votre permis est expiré : mettez à jour la date et la photo dans votre fiche.';
  end if;
  update driver_profiles set is_online = p_on, online_at = case when p_on then now() else online_at end, updated_at = now()
   where user_id = me;
  return p_on;
end $$;

create or replace function public.deliveries_tick()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer := 0; r record;
begin
  for r in
    update delivery_jobs set expiry_notified = true
     where status = 'pending' and expires_at < now() and not expiry_notified
    returning id, requester_id
  loop
    perform public.notify(r.requester_id, 'delivery_expired', jsonb_build_object('job_id', r.id));
    n := n + 1;
  end loop;
  for r in
    update delivery_jobs set reminded = true
     where status = 'accepted' and scheduled_at is not null and not reminded
       and scheduled_at between now() and now() + interval '35 minutes'
    returning id, requester_id, driver_id
  loop
    perform public.notify(r.driver_id, 'delivery_reminder', jsonb_build_object('job_id', r.id));
    perform public.notify(r.requester_id, 'delivery_reminder', jsonb_build_object('job_id', r.id));
    n := n + 1;
  end loop;
  -- Permis qui expire dans 30 jours : un rappel
  for r in
    update driver_profiles set license_reminded_at = now()
     where license_expires is not null and license_reminded_at is null
       and license_expires <= current_date + 30
    returning user_id, license_expires
  loop
    perform public.notify(r.user_id, 'driver_license_expiring', jsonb_build_object('date', r.license_expires));
  end loop;
  -- Permis expiré : hors ligne
  update driver_profiles set is_online = false
   where is_online and vehicle in ('moto', 'voiture', 'camionnette')
     and license_expires is not null and license_expires < current_date;
  perform public.drivers_auto_offline();
  return n;
end $$;
revoke all on function public.deliveries_tick() from public, anon, authenticated;

-- my_driver_profile : avec la date du permis
create or replace function public.my_driver_profile()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  return (select public.driver_card(me) || jsonb_build_object(
            'status', d.status, 'review_note', d.review_note,
            'cin_path', d.cin_path, 'license_path', d.license_path, 'license_expires', d.license_expires)
            from driver_profiles d where d.user_id = me);
end $$;

-- ---------------------------------------------------------------- 6) Plafond de prix + délégation cohérente
create or replace function public.delivery_zone_guard() returns trigger
language plpgsql set search_path = public as $$
declare pr jsonb; cap numeric;
begin
  if new.delegation_id is not null and new.governorate_id is not null
     and not exists (select 1 from delegations where id = new.delegation_id and governorate_id = new.governorate_id) then
    new.delegation_id := null;
  end if;
  -- Prix proposé : au plus 3 fois le prix conseillé (+ 10 DT) quand la distance est connue
  if new.price_offer is not null and new.distance_km is not null then
    pr := public.delivery_pricing();
    cap := (coalesce((pr->>'base')::numeric, 3) + coalesce((pr->>'per_km')::numeric, 0.8) * new.distance_km) * 3 + 10;
    if new.price_offer > cap then
      raise exception 'Prix trop élevé pour cette distance (maximum % DT).', round(cap, 1);
    end if;
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------- Droits
do $$
declare f text;
begin
  foreach f in array array[
    'delivery_chat(uuid)', 'delivery_chat_send(uuid, text)', 'delivery_report_issue(uuid, text, text)',
    'my_delivery_issues(uuid)', 'admin_set_driver_status(uuid, text, text)', 'admin_list_deliveries(text, text)',
    'admin_delivery_detail(uuid)', 'admin_resolve_delivery_issue(uuid, text)', 'driver_set_license_expiry(date)',
    'driver_set_online(boolean)', 'my_driver_profile()']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.driver_account_closed() from public, anon, authenticated;
