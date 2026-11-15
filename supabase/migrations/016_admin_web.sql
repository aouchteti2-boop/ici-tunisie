-- M11 : interface d'administration web (back-office).
-- À exécuter dans Supabase > SQL Editor (après 001 à 015). Peut être exécuté plusieurs fois.
--
-- Principe : le site admin n'accède JAMAIS directement aux tables. Il appelle des fonctions « admin_* »
-- qui vérifient d'abord, côté serveur, que la personne connectée est un administrateur actif
-- et qu'elle a le droit de faire cette action. Chaque action est inscrite dans un journal (audit)
-- qui ne peut être ni modifié ni supprimé.
--
-- Rôles :
--   admin_main        Super admin : tout, y compris les administrateurs et les paramètres
--   admin_validation  Validation des professionnels, documents, catégories, avis
--   admin_finance     Abonnements, formules, paiements
--   admin_ops         Litiges, signalements, avis, utilisateurs
--   support           Litiges et signalements

-- ---------------------------------------------------------------------------------------------
-- 1. Droits
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_role() returns text
language sql stable security definer set search_path = public as $$
  select role::text from profiles
   where id = auth.uid() and is_active
     and role in ('admin_main', 'admin_validation', 'admin_ops', 'admin_finance', 'support')
$$;

create or replace function public.admin_can(p_area text) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(case public.admin_role()
    when 'admin_main' then true
    when 'admin_validation' then p_area in ('dashboard', 'pros', 'pros_read', 'catalog', 'reviews')
    when 'admin_finance' then p_area in ('dashboard', 'pros_read', 'finance')
    when 'admin_ops' then p_area in ('dashboard', 'pros_read', 'disputes', 'reports', 'reviews', 'users')
    when 'support' then p_area in ('dashboard', 'pros_read', 'disputes', 'reports')
    else false end, false)
$$;
revoke execute on function public.admin_role() from public, anon;
revoke execute on function public.admin_can(text) from public, anon;
grant execute on function public.admin_role() to authenticated;
grant execute on function public.admin_can(text) to authenticated;

-- Vérifie le droit. Pour une modification (p_write), l'action est ensuite exécutée « comme le serveur »
-- (les règles de l'application mobile, prévues pour les clients et les pros, ne s'appliquent pas à l'admin).
-- L'identité de l'admin est gardée et inscrite dans le journal.
create or replace function public.admin_begin(p_area text, p_write boolean default true) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null or not public.admin_can(p_area) then
    raise exception 'Accès refusé.';
  end if;
  if p_write then
    perform set_config('request.jwt.claim.sub', '', true);
    perform set_config('request.jwt.claims', '', true);
  end if;
  return uid;
end $$;
revoke execute on function public.admin_begin(text, boolean) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- 2. Journal (audit) : ajout seulement
-- ---------------------------------------------------------------------------------------------
create table if not exists public.admin_audit_log (
  id bigint generated always as identity primary key,
  admin_id uuid not null,
  action text not null,
  target_type text,
  target_id text,
  details jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index if not exists admin_audit_log_created_idx on public.admin_audit_log (created_at desc);
alter table public.admin_audit_log enable row level security;  -- aucune politique : pas d'accès direct

create or replace function public.admin_audit_immutable() returns trigger
language plpgsql as $$
begin
  raise exception 'Le journal d''audit ne peut pas être modifié.';
end $$;
drop trigger if exists admin_audit_immutable_trg on public.admin_audit_log;
create trigger admin_audit_immutable_trg before update or delete on public.admin_audit_log
  for each row execute function public.admin_audit_immutable();

create or replace function public.admin_log(p_admin uuid, p_action text, p_type text, p_target text, p_details jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = public as $$
  insert into admin_audit_log (admin_id, action, target_type, target_id, details)
  values (p_admin, p_action, p_type, p_target, coalesce(p_details, '{}'::jsonb))
$$;
revoke execute on function public.admin_log(uuid, text, text, text, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------------------------------------
-- 3. Un compte désactivé n'apparaît plus aux clients
-- ---------------------------------------------------------------------------------------------
create or replace function public.pro_is_public(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select public.pro_is_approved(uid) and public.pro_has_active_subscription(uid)
     and coalesce((select is_active from profiles where id = uid), false)
$$;

-- Les admins peuvent ouvrir les documents privés des professionnels (lien temporaire)
drop policy if exists "docs pro: lecture par l'administration" on storage.objects;
create policy "docs pro: lecture par l'administration" on storage.objects
  for select to authenticated
  using (bucket_id = 'pro-documents' and public.admin_can('pros_read'));

-- ---------------------------------------------------------------------------------------------
-- 4. Session et tableau de bord
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_whoami() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'role', p.role, 'first_name', p.first_name,
                            'last_name', p.last_name, 'email', u.email)
    from profiles p join auth.users u on u.id = p.id
   where p.id = auth.uid() and public.admin_role() is not null
$$;

create or replace function public.admin_dashboard() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare m timestamptz := date_trunc('month', now() at time zone 'Africa/Tunis') at time zone 'Africa/Tunis';
begin
  perform public.admin_begin('dashboard', false);
  return jsonb_build_object(
    'pros_pending', (select count(*) from professional_profiles where status = 'pending'),
    'pros_correction', (select count(*) from professional_profiles where status = 'correction_requested'),
    'pros_approved', (select count(*) from professional_profiles where status = 'approved'),
    'pros_suspended', (select count(*) from professional_profiles where status = 'suspended'),
    'pros_visible', (select count(*) from professional_profiles p where public.pro_is_public(p.user_id)),
    'clients', (select count(*) from profiles where role = 'client'),
    'professionals', (select count(*) from profiles where role = 'professional'),
    'new_users_7d', (select count(*) from profiles where created_at > now() - interval '7 days'),
    'subs_pending', (select count(*) from subscriptions where status = 'pending_payment'),
    'subs_active', (select count(distinct professional_id) from subscriptions
                     where status = 'active' and starts_at <= now() and ends_at > now()),
    'subs_expiring_7d', (select count(*) from (select professional_id, max(ends_at) e from subscriptions
                          where status = 'active' group by professional_id) x
                          where x.e > now() and x.e < now() + interval '7 days'),
    'revenue_month', (select coalesce(sum(amount), 0) from payments
                       where kind = 'subscription' and status = 'paid' and paid_at >= m),
    'revenue_total', (select coalesce(sum(amount), 0) from payments where kind = 'subscription' and status = 'paid'),
    'requests_month', (select count(*) from requests where created_at >= m),
    'bookings_month', (select count(*) from bookings where created_at >= m),
    'disputes_open', (select count(*) from disputes where status in ('open', 'in_review')),
    'reports_open', (select count(*) from reports where status = 'open'),
    'latest_pending', coalesce((select jsonb_agg(x order by x.submitted_at) from (
        select user_id, business_name, submitted_at from professional_profiles
         where status = 'pending' order by submitted_at limit 5) x), '[]'::jsonb)
  );
end $$;

-- ---------------------------------------------------------------------------------------------
-- 5. Professionnels
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_list_pros(p_status text default null, p_q text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('pros_read', false);
  return coalesce((select jsonb_agg(x order by x.sort_date desc nulls last) from (
    select p.user_id, p.business_name, p.manager_name, p.phone, p.email, p.status, p.photo_path,
           p.submitted_at, p.created_at, coalesce(p.submitted_at, p.created_at) as sort_date,
           g.name_fr as governorate, pr.is_active as account_active,
           public.pro_is_public(p.user_id) as visible,
           (select max(s.ends_at) from subscriptions s where s.professional_id = p.user_id and s.status = 'active') as sub_end
      from professional_profiles p
      join profiles pr on pr.id = p.user_id
      left join governorates g on g.id = p.governorate_id
     where (p_status is null or p_status = '' or p.status::text = p_status)
       and (coalesce(p_q, '') = '' or p.business_name ilike '%' || p_q || '%'
            or p.manager_name ilike '%' || p_q || '%' or p.phone ilike '%' || p_q || '%'
            or p.email ilike '%' || p_q || '%')
     order by coalesce(p.submitted_at, p.created_at) desc
     limit 300) x), '[]'::jsonb);
end $$;

create or replace function public.admin_pro_detail(p_user uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare r jsonb;
begin
  perform public.admin_begin('pros_read', false);
  select jsonb_build_object(
    'pro', to_jsonb(p),
    'governorate', g.name_fr,
    'delegation', d.name_fr,
    'account', jsonb_build_object('email', u.email, 'created_at', u.created_at, 'last_sign_in_at', u.last_sign_in_at,
                                  'is_active', pr.is_active, 'first_name', pr.first_name, 'last_name', pr.last_name,
                                  'phone', pr.phone),
    'visible', public.pro_is_public(p.user_id),
    'missing', to_jsonb(public.pro_missing_items(p.user_id)),
    'categories', coalesce((select jsonb_agg(c.name_fr order by c.sort_order) from professional_categories pc
                             join categories c on c.id = pc.category_id where pc.user_id = p.user_id), '[]'::jsonb),
    'areas', coalesce((select jsonb_agg(gg.name_fr || coalesce(' / ' || dd.name_fr, ' (tout le gouvernorat)') order by gg.sort_order)
                        from professional_areas a join governorates gg on gg.id = a.governorate_id
                        left join delegations dd on dd.id = a.delegation_id where a.user_id = p.user_id), '[]'::jsonb),
    'documents', coalesce((select jsonb_agg(jsonb_build_object(
                     'id', x.id, 'type_code', x.type_code, 'type_name', dt.name_fr, 'status', x.status,
                     'review_note', x.review_note, 'storage_path', x.storage_path, 'file_name', x.file_name,
                     'mime_type', x.mime_type, 'uploaded_at', x.uploaded_at) order by dt.sort_order)
                   from professional_documents x join document_types dt on dt.code = x.type_code
                  where x.user_id = p.user_id), '[]'::jsonb),
    'history', coalesce((select jsonb_agg(jsonb_build_object('from', h.from_status, 'to', h.to_status, 'note', h.note,
                     'at', h.changed_at) order by h.changed_at desc)
                   from (select * from pro_status_history where user_id = p.user_id order by changed_at desc limit 20) h), '[]'::jsonb),
    'subscriptions', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'number', s.number, 'status', s.status,
                     'plan', coalesce(pl.name_fr, s.plan_code, 'Essai'), 'price', s.price, 'method', s.payment_method,
                     'starts_at', s.starts_at, 'ends_at', s.ends_at, 'created_at', s.created_at) order by s.created_at desc)
                   from subscriptions s left join subscription_plans pl on pl.code = s.plan_code
                  where s.professional_id = p.user_id), '[]'::jsonb),
    'stats', jsonb_build_object(
       'services', (select count(*) from services where user_id = p.user_id and is_active),
       'rating_avg', (select round(avg(rating)::numeric, 1) from reviews where professional_id = p.user_id and not is_hidden),
       'rating_count', (select count(*) from reviews where professional_id = p.user_id and not is_hidden),
       'bookings', (select count(*) from bookings where professional_id = p.user_id),
       'completed', (select count(*) from bookings where professional_id = p.user_id and status in ('completed', 'paid')),
       'disputes', (select count(*) from disputes where against = p.user_id))
  ) into r
    from professional_profiles p
    join profiles pr on pr.id = p.user_id
    join auth.users u on u.id = p.user_id
    left join governorates g on g.id = p.governorate_id
    left join delegations d on d.id = p.delegation_id
   where p.user_id = p_user;
  if r is null then raise exception 'Professionnel introuvable.'; end if;
  return r;
end $$;

create or replace function public.admin_set_pro_status(p_user uuid, p_status text, p_note text default null, p_trial_days integer default 0)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid; old_status text; note text := nullif(trim(coalesce(p_note, '')), '');
begin
  a := public.admin_begin('pros');
  select status::text into old_status from professional_profiles where user_id = p_user for update;
  if not found then raise exception 'Professionnel introuvable.'; end if;
  if p_status not in ('approved', 'correction_requested', 'rejected', 'suspended') then
    raise exception 'Statut invalide.';
  end if;
  if p_status <> 'approved' and note is null then
    raise exception 'Le motif est obligatoire.';
  end if;
  if not ((p_status = 'approved' and old_status in ('pending', 'correction_requested', 'suspended'))
       or (p_status = 'correction_requested' and old_status = 'pending')
       or (p_status = 'rejected' and old_status in ('pending', 'correction_requested'))
       or (p_status = 'suspended' and old_status = 'approved')) then
    raise exception 'Changement impossible : % -> %', old_status, p_status;
  end if;
  update professional_profiles set status = p_status::pro_status, review_note = note where user_id = p_user;
  update pro_status_history set changed_by = a
   where id = (select max(id) from pro_status_history where user_id = p_user) and changed_by is null;
  if p_status = 'approved' and coalesce(p_trial_days, 0) > 0
     and not exists (select 1 from subscriptions where professional_id = p_user and status = 'active' and ends_at > now()) then
    insert into subscriptions (professional_id, plan_code, months, price, status, payment_method, starts_at, ends_at, paid_at, notes)
    values (p_user, null, 1, 0, 'active', 'trial', now(), now() + make_interval(days => least(p_trial_days, 365)), now(), 'Essai gratuit (validation)');
  end if;
  perform public.notify(p_user, 'pro_' || p_status, jsonb_build_object('note', note));
  perform public.admin_log(a, 'pro_status', 'professional', p_user::text,
                           jsonb_build_object('from', old_status, 'to', p_status, 'note', note, 'trial_days', p_trial_days));
  return 'ok';
end $$;

create or replace function public.admin_set_document_status(p_doc uuid, p_status text, p_note text default null)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid; d professional_documents%rowtype; note text := nullif(trim(coalesce(p_note, '')), '');
begin
  a := public.admin_begin('pros');
  if p_status not in ('accepted', 'rejected', 'uploaded') then raise exception 'Statut invalide.'; end if;
  if p_status = 'rejected' and note is null then raise exception 'Le motif est obligatoire.'; end if;
  select * into d from professional_documents where id = p_doc;
  if not found then raise exception 'Document introuvable.'; end if;
  update professional_documents set status = p_status, review_note = case when p_status = 'rejected' then note else null end
   where id = p_doc;
  perform public.admin_log(a, 'document_' || p_status, 'document', p_doc::text,
                           jsonb_build_object('professional', d.user_id, 'type', d.type_code, 'note', note));
  return 'ok';
end $$;

-- ---------------------------------------------------------------------------------------------
-- 6. Abonnements et formules
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_list_subscriptions(p_status text default null, p_q text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('finance', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select s.id, s.number, s.professional_id, p.business_name, p.phone, coalesce(pl.name_fr, 'Essai') as plan,
           s.months, s.price, s.status, s.payment_method, s.starts_at, s.ends_at, s.paid_at, s.created_at, s.notes
      from subscriptions s
      join professional_profiles p on p.user_id = s.professional_id
      left join subscription_plans pl on pl.code = s.plan_code
     where (coalesce(p_status, '') = '' or s.status = p_status)
       and (coalesce(p_q, '') = '' or s.number ilike '%' || p_q || '%' or p.business_name ilike '%' || p_q || '%'
            or p.phone ilike '%' || p_q || '%')
     order by s.created_at desc limit 300) x), '[]'::jsonb);
end $$;

create or replace function public.admin_confirm_sub(p_id uuid, p_method text default 'cash') returns text
language plpgsql security definer set search_path = public as $$
declare a uuid; n text;
begin
  a := public.admin_begin('finance');
  if p_method not in ('cash', 'transfer', 'd17') then raise exception 'Méthode invalide.'; end if;
  update subscriptions set status = 'active', payment_method = p_method
   where id = p_id and status = 'pending_payment' returning number into n;
  if n is null then raise exception 'Introuvable ou déjà traité.'; end if;
  update payments set confirmed_by = a where subscription_id = p_id and confirmed_by is null;
  perform public.admin_log(a, 'subscription_confirm', 'subscription', p_id::text, jsonb_build_object('number', n, 'method', p_method));
  return n;
end $$;

create or replace function public.admin_cancel_sub(p_id uuid, p_note text default null) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid; n text;
begin
  a := public.admin_begin('finance');
  update subscriptions set status = 'cancelled', notes = coalesce(nullif(trim(coalesce(p_note, '')), ''), notes)
   where id = p_id and status = 'pending_payment' returning number into n;
  if n is null then raise exception 'Seule une demande en attente peut être annulée.'; end if;
  perform public.admin_log(a, 'subscription_cancel', 'subscription', p_id::text, jsonb_build_object('number', n, 'note', p_note));
  return n;
end $$;

create or replace function public.admin_end_sub(p_id uuid, p_note text default null) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid; n text;
begin
  a := public.admin_begin('finance');
  if coalesce(trim(p_note), '') = '' then raise exception 'Le motif est obligatoire.'; end if;
  update subscriptions set status = 'expired', starts_at = least(starts_at, now()), ends_at = least(ends_at, now()), notes = trim(p_note)
   where id = p_id and status = 'active' returning number into n;
  if n is null then raise exception 'Seul un abonnement actif peut être arrêté.'; end if;
  perform public.admin_log(a, 'subscription_end', 'subscription', p_id::text, jsonb_build_object('number', n, 'note', p_note));
  return n;
end $$;

create or replace function public.admin_give_trial(p_user uuid, p_days integer default 30) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('finance');
  if p_days is null or p_days < 1 or p_days > 365 then raise exception 'Durée invalide (1 à 365 jours).'; end if;
  if not exists (select 1 from professional_profiles where user_id = p_user) then raise exception 'Professionnel introuvable.'; end if;
  insert into subscriptions (professional_id, plan_code, months, price, status, payment_method, starts_at, ends_at, paid_at, notes)
  values (p_user, null, 1, 0, 'active', 'trial', now(), now() + make_interval(days => p_days), now(), 'Essai gratuit (admin)');
  perform public.notify(p_user, 'subscription_activated', '{}'::jsonb);
  perform public.admin_log(a, 'subscription_trial', 'professional', p_user::text, jsonb_build_object('days', p_days));
  return 'ok';
end $$;

create or replace function public.admin_list_plans() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('finance', false);
  return coalesce((select jsonb_agg(to_jsonb(p) order by p.sort_order) from subscription_plans p), '[]'::jsonb);
end $$;

create or replace function public.admin_save_plan(p_code text, p_name_fr text, p_name_ar text, p_months integer,
                                                  p_price numeric, p_sort integer, p_active boolean) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('finance');
  if coalesce(trim(p_code), '') !~ '^[a-z0-9_]{2,30}$' then raise exception 'Code invalide (lettres minuscules, chiffres, _).'; end if;
  if coalesce(trim(p_name_fr), '') = '' or coalesce(trim(p_name_ar), '') = '' then raise exception 'Les noms sont obligatoires.'; end if;
  if p_months is null or p_months < 1 or p_months > 36 then raise exception 'Durée invalide.'; end if;
  if p_price is null or p_price < 0 then raise exception 'Prix invalide.'; end if;
  insert into subscription_plans (code, months, price, name_fr, name_ar, sort_order, is_active)
  values (trim(p_code), p_months, p_price, trim(p_name_fr), trim(p_name_ar), coalesce(p_sort, 0), coalesce(p_active, true))
  on conflict (code) do update set months = excluded.months, price = excluded.price, name_fr = excluded.name_fr,
     name_ar = excluded.name_ar, sort_order = excluded.sort_order, is_active = excluded.is_active;
  perform public.admin_log(a, 'plan_save', 'plan', p_code,
                           jsonb_build_object('price', p_price, 'months', p_months, 'active', p_active));
  return 'ok';
end $$;

-- ---------------------------------------------------------------------------------------------
-- 7. Litiges
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_person(uid uuid) returns text
language sql stable security definer set search_path = public as $$
  select coalesce(nullif(pp.business_name, ''), nullif(trim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), ''), '—')
    from profiles p left join professional_profiles pp on pp.user_id = p.id where p.id = uid
$$;
revoke execute on function public.admin_person(uuid) from public, anon, authenticated;

create or replace function public.admin_list_disputes(p_status text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('disputes', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select d.id, d.number, d.status, d.reason, d.description, d.response, d.resolution, d.created_at, d.resolved_at,
           public.admin_person(d.opened_by) as opened_by_name,
           (select role::text from profiles where id = d.opened_by) as opened_by_role,
           public.admin_person(d.against) as against_name,
           b.number as booking_number, b.status as booking_status, b.price, b.starts_at,
           public.admin_person(b.client_id) as client_name, (select phone from profiles where id = b.client_id) as client_phone,
           public.admin_person(b.professional_id) as pro_name,
           (select phone from professional_profiles where user_id = b.professional_id) as pro_phone
      from disputes d join bookings b on b.id = d.booking_id
     where (coalesce(p_status, '') = '' or d.status = p_status
            or (p_status = 'active' and d.status in ('open', 'in_review')))
     order by d.created_at desc limit 300) x), '[]'::jsonb);
end $$;

create or replace function public.admin_dispute_in_review(p_id uuid) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid; n text;
begin
  a := public.admin_begin('disputes');
  update disputes set status = 'in_review' where id = p_id and status = 'open' returning number into n;
  if n is null then raise exception 'Litige introuvable ou déjà pris en charge.'; end if;
  perform public.admin_log(a, 'dispute_in_review', 'dispute', p_id::text, jsonb_build_object('number', n));
  return n;
end $$;

create or replace function public.admin_resolve_dispute_id(p_id uuid, p_resolution text, p_booking_status text default 'completed')
returns text language plpgsql security definer set search_path = public as $$
declare a uuid; d disputes%rowtype;
begin
  a := public.admin_begin('disputes');
  if coalesce(trim(p_resolution), '') = '' then raise exception 'La décision est obligatoire.'; end if;
  if p_booking_status not in ('completed', 'paid', 'cancelled', 'refunded') then raise exception 'Statut invalide.'; end if;
  select * into d from disputes where id = p_id and status in ('open', 'in_review') for update;
  if not found then raise exception 'Litige introuvable ou déjà résolu.'; end if;
  update disputes set status = 'resolved', resolution = trim(p_resolution), resolved_at = now() where id = d.id;
  update bookings set status = p_booking_status where id = d.booking_id and status = 'disputed';
  perform public.notify(d.opened_by, 'dispute_resolved', jsonb_build_object('booking_id', d.booking_id));
  perform public.notify(d.against, 'dispute_resolved', jsonb_build_object('booking_id', d.booking_id));
  perform public.admin_log(a, 'dispute_resolve', 'dispute', p_id::text,
                           jsonb_build_object('number', d.number, 'resolution', p_resolution, 'booking_status', p_booking_status));
  return d.number;
end $$;

-- ---------------------------------------------------------------------------------------------
-- 8. Signalements et avis
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_list_reports(p_status text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('reports', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select r.id, r.target_type, r.target_id, r.reason, r.details, r.status, r.created_at,
           public.admin_person(r.reporter_id) as reporter_name,
           (select role::text from profiles where id = r.reporter_id) as reporter_role,
           case r.target_type
             when 'review' then (select jsonb_build_object('rating', v.rating, 'comment', v.comment, 'reply', v.reply,
                                   'is_hidden', v.is_hidden, 'pro', public.admin_person(v.professional_id),
                                   'client', public.admin_person(v.client_id))
                                   from reviews v where v.id = r.target_id)
             when 'professional' then (select jsonb_build_object('pro', p.business_name, 'status', p.status)
                                         from professional_profiles p where p.user_id = r.target_id)
             when 'conversation' then (select jsonb_build_object('client', public.admin_person(c.client_id),
                                         'pro', public.admin_person(c.professional_id),
                                         'messages', (select count(*) from messages m where m.conversation_id = c.id))
                                         from conversations c where c.id = r.target_id)
           end as target
      from reports r
     where (coalesce(p_status, '') = '' or r.status = p_status)
     order by r.created_at desc limit 300) x), '[]'::jsonb);
end $$;

create or replace function public.admin_conversation_messages(p_report uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare cid uuid;
begin
  perform public.admin_begin('reports', false);
  select target_id into cid from reports where id = p_report and target_type = 'conversation';
  if cid is null then raise exception 'Signalement introuvable.'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at) from (
    select public.admin_person(m.sender_id) as sender, m.body, (m.attachment_path is not null) as has_photo, m.created_at
      from messages m where m.conversation_id = cid order by m.created_at desc limit 100) x), '[]'::jsonb);
end $$;

create or replace function public.admin_set_report_status(p_id uuid, p_status text) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('reports');
  if p_status not in ('open', 'reviewed', 'closed') then raise exception 'Statut invalide.'; end if;
  update reports set status = p_status where id = p_id;
  if not found then raise exception 'Signalement introuvable.'; end if;
  perform public.admin_log(a, 'report_' || p_status, 'report', p_id::text, '{}'::jsonb);
  return 'ok';
end $$;

create or replace function public.admin_list_reviews(p_hidden boolean default null, p_q text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('reviews', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select v.id, v.rating, v.comment, v.reply, v.is_hidden, v.created_at,
           public.admin_person(v.professional_id) as pro_name, public.admin_person(v.client_id) as client_name,
           (select count(*) from reports r where r.target_type = 'review' and r.target_id = v.id) as reports
      from reviews v
     where (p_hidden is null or v.is_hidden = p_hidden)
       and (coalesce(p_q, '') = '' or v.comment ilike '%' || p_q || '%'
            or public.admin_person(v.professional_id) ilike '%' || p_q || '%')
     order by v.created_at desc limit 300) x), '[]'::jsonb);
end $$;

create or replace function public.admin_set_review_hidden(p_id uuid, p_hidden boolean, p_note text default null) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('reviews');
  update reviews set is_hidden = p_hidden where id = p_id;
  if not found then raise exception 'Avis introuvable.'; end if;
  perform public.admin_log(a, case when p_hidden then 'review_hide' else 'review_show' end, 'review', p_id::text,
                           jsonb_build_object('note', p_note));
  return 'ok';
end $$;

-- ---------------------------------------------------------------------------------------------
-- 9. Catégories, sous-catégories, documents exigés
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_list_categories() returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('catalog', false);
  return jsonb_build_object(
    'categories', coalesce((select jsonb_agg(jsonb_build_object(
        'id', c.id, 'slug', c.slug, 'name_fr', c.name_fr, 'name_ar', c.name_ar, 'icon', c.icon,
        'sort_order', c.sort_order, 'is_active', c.is_active,
        'pros', (select count(*) from professional_categories pc where pc.category_id = c.id),
        'documents', coalesce((select jsonb_agg(r.document_code) from category_document_requirements r where r.category_id = c.id), '[]'::jsonb),
        'subcategories', coalesce((select jsonb_agg(jsonb_build_object('id', s.id, 'name_fr', s.name_fr, 'name_ar', s.name_ar,
                            'sort_order', s.sort_order, 'is_active', s.is_active) order by s.sort_order, s.name_fr)
                            from subcategories s where s.category_id = c.id), '[]'::jsonb)
      ) order by c.sort_order, c.name_fr) from categories c), '[]'::jsonb),
    'document_types', coalesce((select jsonb_agg(to_jsonb(d) order by d.sort_order) from document_types d), '[]'::jsonb)
  );
end $$;

create or replace function public.admin_save_category(p_id uuid, p_slug text, p_name_fr text, p_name_ar text,
                                                      p_icon text, p_sort integer, p_active boolean) returns uuid
language plpgsql security definer set search_path = public as $$
declare a uuid; cid uuid := p_id;
begin
  a := public.admin_begin('catalog');
  if coalesce(trim(p_name_fr), '') = '' or coalesce(trim(p_name_ar), '') = '' then raise exception 'Les noms sont obligatoires.'; end if;
  if cid is null then
    if coalesce(trim(p_slug), '') !~ '^[a-z0-9-]{2,40}$' then raise exception 'Identifiant invalide (minuscules, chiffres, tirets).'; end if;
    insert into categories (slug, name_fr, name_ar, icon, sort_order, is_active)
    values (trim(p_slug), trim(p_name_fr), trim(p_name_ar), nullif(trim(coalesce(p_icon, '')), ''), coalesce(p_sort, 0), coalesce(p_active, true))
    returning id into cid;
  else
    update categories set name_fr = trim(p_name_fr), name_ar = trim(p_name_ar), icon = nullif(trim(coalesce(p_icon, '')), ''),
           sort_order = coalesce(p_sort, sort_order), is_active = coalesce(p_active, is_active)
     where id = cid;
    if not found then raise exception 'Catégorie introuvable.'; end if;
  end if;
  perform public.admin_log(a, 'category_save', 'category', cid::text,
                           jsonb_build_object('name_fr', p_name_fr, 'active', p_active));
  return cid;
end $$;

create or replace function public.admin_save_subcategory(p_id uuid, p_category uuid, p_name_fr text, p_name_ar text,
                                                         p_sort integer, p_active boolean) returns uuid
language plpgsql security definer set search_path = public as $$
declare a uuid; sid uuid := p_id;
begin
  a := public.admin_begin('catalog');
  if coalesce(trim(p_name_fr), '') = '' or coalesce(trim(p_name_ar), '') = '' then raise exception 'Les noms sont obligatoires.'; end if;
  if sid is null then
    insert into subcategories (category_id, name_fr, name_ar, sort_order, is_active)
    values (p_category, trim(p_name_fr), trim(p_name_ar), coalesce(p_sort, 0), coalesce(p_active, true))
    returning id into sid;
  else
    update subcategories set name_fr = trim(p_name_fr), name_ar = trim(p_name_ar),
           sort_order = coalesce(p_sort, sort_order), is_active = coalesce(p_active, is_active)
     where id = sid;
    if not found then raise exception 'Sous-catégorie introuvable.'; end if;
  end if;
  perform public.admin_log(a, 'subcategory_save', 'subcategory', sid::text,
                           jsonb_build_object('name_fr', p_name_fr, 'active', p_active));
  return sid;
end $$;

create or replace function public.admin_set_category_docs(p_category uuid, p_codes text[]) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('catalog');
  if not exists (select 1 from categories where id = p_category) then raise exception 'Catégorie introuvable.'; end if;
  delete from category_document_requirements where category_id = p_category;
  insert into category_document_requirements (category_id, document_code)
  select p_category, c from unnest(coalesce(p_codes, '{}')) c
   where exists (select 1 from document_types where code = c)
  on conflict do nothing;
  perform public.admin_log(a, 'category_documents', 'category', p_category::text, jsonb_build_object('codes', p_codes));
  return 'ok';
end $$;

-- ---------------------------------------------------------------------------------------------
-- 10. Utilisateurs et administrateurs
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_list_users(p_role text default null, p_q text default null, p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('users', false);
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select p.id, u.email, p.first_name, p.last_name, p.phone, p.role, p.is_active, p.created_at,
           u.last_sign_in_at, pp.business_name, pp.status as pro_status
      from profiles p join auth.users u on u.id = p.id
      left join professional_profiles pp on pp.user_id = p.id
     where (coalesce(p_role, '') = '' or p.role::text = p_role
            or (p_role = 'admins' and p.role::text in ('admin_main', 'admin_validation', 'admin_ops', 'admin_finance', 'support')))
       and (coalesce(p_q, '') = '' or u.email ilike '%' || p_q || '%' or p.phone ilike '%' || p_q || '%'
            or p.first_name ilike '%' || p_q || '%' or p.last_name ilike '%' || p_q || '%'
            or pp.business_name ilike '%' || p_q || '%')
     order by p.created_at desc
     limit 100 offset greatest(coalesce(p_offset, 0), 0)) x), '[]'::jsonb);
end $$;

create or replace function public.admin_set_user_active(p_user uuid, p_active boolean, p_note text default null) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid; my_role text := public.admin_role(); target_role text;
begin
  a := public.admin_begin('users');
  if p_user = a then raise exception 'Vous ne pouvez pas désactiver votre propre compte.'; end if;
  select role::text into target_role from profiles where id = p_user;
  if target_role is null then raise exception 'Utilisateur introuvable.'; end if;
  if target_role not in ('client', 'professional') and my_role <> 'admin_main' then
    raise exception 'Seul le super admin peut modifier un administrateur.';
  end if;
  if not p_active and coalesce(trim(p_note), '') = '' then raise exception 'Le motif est obligatoire.'; end if;
  update profiles set is_active = p_active where id = p_user;
  perform public.admin_log(a, case when p_active then 'user_activate' else 'user_deactivate' end, 'user', p_user::text,
                           jsonb_build_object('note', p_note));
  return 'ok';
end $$;

create or replace function public.admin_set_user_role(p_user uuid, p_role text) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid; old_role text;
begin
  a := public.admin_begin('admins');
  if p_user = a then raise exception 'Vous ne pouvez pas changer votre propre rôle.'; end if;
  if p_role not in ('client', 'admin_main', 'admin_validation', 'admin_ops', 'admin_finance', 'support') then
    raise exception 'Rôle invalide.';
  end if;
  select role::text into old_role from profiles where id = p_user;
  if old_role is null then raise exception 'Utilisateur introuvable.'; end if;
  if old_role = 'professional' then raise exception 'Un compte professionnel ne peut pas devenir administrateur. Créez un compte séparé.'; end if;
  update profiles set role = p_role::user_role where id = p_user;
  perform public.admin_log(a, 'user_role', 'user', p_user::text, jsonb_build_object('from', old_role, 'to', p_role));
  return 'ok';
end $$;

-- ---------------------------------------------------------------------------------------------
-- 11. Paramètres et journal
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_save_setting(p_key text, p_value jsonb) returns text
language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('settings');
  if p_key not in ('require_subscription', 'payment_instructions', 'support_contact') then raise exception 'Paramètre inconnu.'; end if;
  insert into app_settings (key, value, updated_at) values (p_key, p_value, now())
  on conflict (key) do update set value = excluded.value, updated_at = now();
  perform public.admin_log(a, 'setting', 'setting', p_key, jsonb_build_object('value', p_value));
  return 'ok';
end $$;

create or replace function public.admin_list_audit(p_limit integer default 200) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare a uuid := auth.uid(); is_main boolean := public.admin_role() = 'admin_main';
begin
  if public.admin_role() is null then raise exception 'Accès refusé.'; end if;
  return coalesce((select jsonb_agg(x order by x.created_at desc) from (
    select l.id, l.action, l.target_type, l.target_id, l.details, l.created_at,
           coalesce(u.email, l.admin_id::text) as admin
      from admin_audit_log l left join auth.users u on u.id = l.admin_id
     where is_main or l.admin_id = a
     order by l.created_at desc limit least(greatest(coalesce(p_limit, 200), 1), 1000)) x), '[]'::jsonb);
end $$;

-- ---------------------------------------------------------------------------------------------
-- 12. Accès : seules les fonctions ci-dessous sont appelables par le site (elles vérifient le rôle)
-- ---------------------------------------------------------------------------------------------
do $$
declare f text;
begin
  foreach f in array array[
    'admin_whoami()', 'admin_dashboard()',
    'admin_list_pros(text, text)', 'admin_pro_detail(uuid)', 'admin_set_pro_status(uuid, text, text, integer)',
    'admin_set_document_status(uuid, text, text)',
    'admin_list_subscriptions(text, text)', 'admin_confirm_sub(uuid, text)', 'admin_cancel_sub(uuid, text)',
    'admin_end_sub(uuid, text)', 'admin_give_trial(uuid, integer)', 'admin_list_plans()',
    'admin_save_plan(text, text, text, integer, numeric, integer, boolean)',
    'admin_list_disputes(text)', 'admin_dispute_in_review(uuid)', 'admin_resolve_dispute_id(uuid, text, text)',
    'admin_list_reports(text)', 'admin_conversation_messages(uuid)', 'admin_set_report_status(uuid, text)',
    'admin_list_reviews(boolean, text)', 'admin_set_review_hidden(uuid, boolean, text)',
    'admin_list_categories()', 'admin_save_category(uuid, text, text, text, text, integer, boolean)',
    'admin_save_subcategory(uuid, uuid, text, text, integer, boolean)', 'admin_set_category_docs(uuid, text[])',
    'admin_list_users(text, text, integer)', 'admin_set_user_active(uuid, boolean, text)', 'admin_set_user_role(uuid, text)',
    'admin_save_setting(text, jsonb)', 'admin_list_audit(integer)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
