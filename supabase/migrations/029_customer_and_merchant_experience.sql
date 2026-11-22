-- Consentement, reprogrammation, support commerce, listes, recherche et confiance.
-- À exécuter après 028_admin_commerce_dashboard.sql.

-- Consentement aux conditions d'utilisation : version et date enregistrées à l'inscription.
alter table public.profiles
  add column if not exists terms_accepted_at timestamptz,
  add column if not exists terms_version text;

create or replace function public.protect_profile_columns() returns trigger
language plpgsql as $$
begin
  if auth.uid() is not null
     and (new.role is distinct from old.role
       or new.is_active is distinct from old.is_active
       or new.terms_accepted_at is distinct from old.terms_accepted_at
       or new.terms_version is distinct from old.terms_version) then
    raise exception 'protected profile columns cannot be changed by the user';
  end if;
  new.updated_at = now();
  return new;
end $$;

create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  r public.user_role := 'client';
  ph text := new.raw_user_meta_data->>'phone';
  lg text := new.raw_user_meta_data->>'language';
  accepted_version text := nullif(btrim(new.raw_user_meta_data->>'terms_version'), '');
begin
  if new.raw_user_meta_data->>'role' = 'professional' then
    r := 'professional';
  end if;
  insert into public.profiles
    (id, role, first_name, last_name, phone, language, terms_accepted_at, terms_version)
  values (
    new.id, r,
    new.raw_user_meta_data->>'first_name',
    new.raw_user_meta_data->>'last_name',
    case when ph ~ '^\+216[2-579][0-9]{7}$' then ph else null end,
    case when lg in ('ar', 'fr') then lg else 'fr' end,
    case when new.raw_user_meta_data->>'terms_accepted' = 'true'
           and accepted_version = '2026-11-v1' then now() end,
    case when new.raw_user_meta_data->>'terms_accepted' = 'true'
           and accepted_version = '2026-11-v1' then accepted_version end
  );
  return new;
end $$;

-- Reprogrammation d'un rendez-vous de service : demande client, validation du professionnel.
alter table public.bookings
  add column if not exists reminder_sent_at timestamptz;

create table if not exists public.booking_reschedule_requests (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete cascade,
  requested_by uuid not null references public.profiles(id) on delete cascade,
  requested_start timestamptz not null,
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'declined', 'withdrawn', 'expired')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  reviewed_at timestamptz
);
create unique index if not exists booking_reschedule_one_pending_idx
  on public.booking_reschedule_requests (booking_id) where status = 'pending';
create index if not exists booking_reschedule_created_idx
  on public.booking_reschedule_requests (requested_by, created_at desc);
alter table public.booking_reschedule_requests enable row level security;
drop policy if exists "reprogrammation: lecture par les parties" on public.booking_reschedule_requests;
create policy "reprogrammation: lecture par les parties" on public.booking_reschedule_requests
  for select to authenticated using (exists (
    select 1 from public.bookings b
     where b.id = booking_id and (b.client_id = auth.uid() or b.professional_id = auth.uid())
  ));

create or replace function public.booking_slot_available(
  p_professional uuid,
  p_starts_at timestamptz,
  p_exclude_booking uuid default null
) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(exists (
    select 1
      from public.availability_rules r
     where r.user_id = p_professional
       and r.weekday = extract(isodow from (p_starts_at at time zone 'Africa/Tunis'))::smallint
       and (p_starts_at at time zone 'Africa/Tunis')::time >= r.start_time
       and (p_starts_at at time zone 'Africa/Tunis')::time + interval '120 minutes' <= r.end_time
       and mod(extract(epoch from (
             (p_starts_at at time zone 'Africa/Tunis')::time - r.start_time
           ))::integer, 3600) = 0
       and (p_starts_at at time zone 'Africa/Tunis')::date between
             (now() at time zone 'Africa/Tunis')::date
             and (now() at time zone 'Africa/Tunis')::date + 60
       and p_starts_at > now() + interval '2 hours'
       and not exists (select 1 from public.availability_blocks bl
                        where bl.user_id = p_professional
                          and bl.block_date = (p_starts_at at time zone 'Africa/Tunis')::date)
       and not exists (select 1 from public.bookings b
                        where b.professional_id = p_professional
                          and b.id is distinct from p_exclude_booking
                          and b.status <> 'cancelled'
                          and tstzrange(b.starts_at, b.ends_at)
                              && tstzrange(p_starts_at, p_starts_at + interval '120 minutes'))
  ), false)
$$;

create or replace function public.request_booking_reschedule(
  p_booking uuid,
  p_new_start timestamptz
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  b public.bookings%rowtype;
  request_id uuid;
begin
  select * into b from public.bookings where id = p_booking for update;
  if not found or uid is null or b.client_id <> uid then raise exception 'Réservation introuvable.'; end if;
  if b.status <> 'scheduled' then raise exception 'Seule une réservation prévue peut être reprogrammée.'; end if;
  if b.starts_at <= now() + interval '24 hours' then
    raise exception 'La reprogrammation doit être demandée au moins 24 heures à l''avance.';
  end if;
  perform 1 from public.professional_profiles where user_id = b.professional_id for update;
  if p_new_start is null or p_new_start = b.starts_at
     or not public.booking_slot_available(b.professional_id, p_new_start, b.id) then
    raise exception 'Ce nouveau créneau n''est pas disponible.';
  end if;
  if exists (select 1 from public.booking_reschedule_requests
              where booking_id = b.id and status = 'pending') then
    raise exception 'Une demande de reprogrammation est déjà en attente.';
  end if;
  insert into public.booking_reschedule_requests (booking_id, requested_by, requested_start)
  values (b.id, uid, p_new_start)
  returning id into request_id;
  perform public.notify(b.professional_id, 'booking_reschedule_requested',
    jsonb_build_object('booking_id', b.id, 'request_id', request_id));
  return request_id;
end $$;

create or replace function public.booking_reschedule_action(
  p_request uuid,
  p_action text
) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  r public.booking_reschedule_requests%rowtype;
  b public.bookings%rowtype;
begin
  select * into r from public.booking_reschedule_requests where id = p_request for update;
  if not found or uid is null then raise exception 'Demande introuvable.'; end if;
  select * into b from public.bookings where id = r.booking_id for update;
  if not found then raise exception 'Réservation introuvable.'; end if;

  if p_action = 'withdraw' and uid = b.client_id and r.status = 'pending' then
    update public.booking_reschedule_requests
       set status = 'withdrawn', updated_at = now(), reviewed_at = now()
     where id = r.id;
    perform public.notify(b.professional_id, 'booking_reschedule_updated',
      jsonb_build_object('booking_id', b.id, 'status', 'withdrawn'));
    return;
  end if;
  if uid <> b.professional_id or r.status <> 'pending' then
    raise exception 'Vous ne pouvez pas traiter cette demande.';
  end if;
  if p_action = 'decline' then
    update public.booking_reschedule_requests
       set status = 'declined', updated_at = now(), reviewed_at = now()
     where id = r.id;
  elsif p_action = 'accept' then
    if b.status <> 'scheduled' or b.starts_at <= now() + interval '24 hours' then
      update public.booking_reschedule_requests
         set status = 'expired', updated_at = now(), reviewed_at = now()
       where id = r.id;
      perform public.notify(b.client_id, 'booking_reschedule_updated',
        jsonb_build_object('booking_id', b.id, 'status', 'expired'));
      return;
    end if;
    perform 1 from public.professional_profiles where user_id = b.professional_id for update;
    if not public.booking_slot_available(b.professional_id, r.requested_start, b.id) then
      raise exception 'Ce créneau vient d''être pris. Refusez la demande ou proposez-en un autre.';
    end if;
    update public.bookings
       set starts_at = r.requested_start,
           ends_at = r.requested_start + interval '120 minutes',
           reminder_sent_at = null,
           updated_at = now()
     where id = b.id;
    update public.booking_reschedule_requests
       set status = 'accepted', updated_at = now(), reviewed_at = now()
     where id = r.id;
  else
    raise exception 'Action de reprogrammation invalide.';
  end if;
  perform public.notify(b.client_id, 'booking_reschedule_updated',
    jsonb_build_object('booking_id', b.id, 'status',
      case when p_action = 'accept' then 'accepted' else 'declined' end));
end $$;

create table if not exists public.booking_reschedule_history (
  id bigint generated always as identity primary key,
  booking_id uuid not null references public.bookings(id) on delete cascade,
  from_start timestamptz not null,
  to_start timestamptz not null,
  changed_by uuid not null references public.profiles(id),
  changed_at timestamptz not null default now()
);
alter table public.booking_reschedule_history enable row level security;
drop policy if exists "historique reprogrammation: lecture par les parties" on public.booking_reschedule_history;
create policy "historique reprogrammation: lecture par les parties" on public.booking_reschedule_history
  for select to authenticated using (exists (
    select 1 from public.bookings b
     where b.id = booking_id and (b.client_id = auth.uid() or b.professional_id = auth.uid())
  ));

create or replace function public.trg_booking_reschedule_history() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.starts_at is distinct from old.starts_at then
    insert into public.booking_reschedule_history (booking_id, from_start, to_start, changed_by)
    values (new.id, old.starts_at, new.starts_at, auth.uid());
  end if;
  return new;
end $$;
drop trigger if exists booking_reschedule_history_trg on public.bookings;
create trigger booking_reschedule_history_trg after update of starts_at on public.bookings
  for each row execute function public.trg_booking_reschedule_history();

create or replace function public.send_booking_reminders() returns integer
language plpgsql security definer set search_path = public as $$
declare
  b record;
  sent integer := 0;
begin
  for b in
    select id, request_id, client_id, professional_id, starts_at
      from public.bookings
     where status = 'scheduled'
       and reminder_sent_at is null
       and starts_at >= now() + interval '24 hours'
       and starts_at < now() + interval '24 hours 30 minutes'
     order by starts_at
     for update skip locked
  loop
    perform public.notify(b.client_id, 'booking_reminder',
      jsonb_build_object('booking_id', b.id, 'starts_at', b.starts_at));
    perform public.notify(b.professional_id, 'booking_reminder',
      jsonb_build_object('booking_id', b.id, 'starts_at', b.starts_at));
    update public.bookings set reminder_sent_at = now() where id = b.id;
    sent := sent + 1;
  end loop;
  return sent;
end $$;

create extension if not exists pg_cron;
do $$
declare job_id bigint;
begin
  for job_id in select jobid from cron.job where jobname = 'houmti-booking-reminders' loop
    perform cron.unschedule(job_id);
  end loop;
  perform cron.schedule(
    'houmti-booking-reminders',
    '*/30 * * * *',
    'select public.send_booking_reminders()'
  );
end $$;

-- Demandes d'assistance et de retour : aucun remboursement n'est déclenché par la plateforme.
create sequence if not exists public.commerce_support_case_number_seq;
create table if not exists public.commerce_support_cases (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default
    ('S-' || to_char(now(), 'YYYY') || '-' || lpad(nextval('public.commerce_support_case_number_seq')::text, 6, '0')),
  order_id uuid not null references public.commerce_orders(id) on delete cascade,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('return', 'problem')),
  reason text not null check (char_length(btrim(reason)) between 3 and 80),
  description text not null check (char_length(btrim(description)) between 5 and 1000),
  merchant_response text check (merchant_response is null or char_length(merchant_response) <= 1000),
  status text not null default 'open' check (status in ('open', 'merchant_replied', 'resolved', 'declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  responded_at timestamptz
);
create unique index if not exists commerce_support_one_open_case_per_order
  on public.commerce_support_cases (order_id) where status in ('open', 'merchant_replied');
create index if not exists commerce_support_client_idx
  on public.commerce_support_cases (client_id, created_at desc);
create index if not exists commerce_support_merchant_idx
  on public.commerce_support_cases (commerce_id, created_at desc);
alter table public.commerce_support_cases enable row level security;
drop policy if exists "support commerce: lecture par les parties" on public.commerce_support_cases;
create policy "support commerce: lecture par les parties" on public.commerce_support_cases
  for select to authenticated using (client_id = auth.uid() or commerce_id = auth.uid());

create or replace function public.create_commerce_support_case(
  p_order uuid,
  p_kind text,
  p_reason text,
  p_description text
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  o public.commerce_orders%rowtype;
  case_id uuid;
begin
  select * into o from public.commerce_orders where id = p_order for update;
  if not found or uid is null or o.client_id <> uid then raise exception 'Commande introuvable.'; end if;
  if o.status in ('cancelled', 'rejected') then raise exception 'Cette commande ne peut plus faire l''objet d''une demande.'; end if;
  if p_kind not in ('return', 'problem') then raise exception 'Type de demande invalide.'; end if;
  if p_kind = 'return' and o.status <> 'completed' then
    raise exception 'Une demande de retour est possible après la réception de la commande.';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 3 and 80
     or char_length(btrim(coalesce(p_description, ''))) not between 5 and 1000 then
    raise exception 'Ajoutez un motif et une description (5 à 1000 caractères).';
  end if;
  if exists (select 1 from public.commerce_support_cases
              where order_id = o.id and status in ('open', 'merchant_replied')) then
    raise exception 'Une demande est déjà en cours pour cette commande.';
  end if;
  insert into public.commerce_support_cases
    (order_id, commerce_id, client_id, kind, reason, description)
  values
    (o.id, o.commerce_id, uid, p_kind, btrim(p_reason), btrim(p_description))
  returning id into case_id;
  perform public.notify(o.commerce_id, 'commerce_support_new',
    jsonb_build_object('order_id', o.id, 'case_id', case_id, 'case_number',
      (select number from public.commerce_support_cases where id = case_id)));
  return case_id;
end $$;

create or replace function public.commerce_support_case_action(
  p_case uuid,
  p_action text,
  p_response text
) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  c public.commerce_support_cases%rowtype;
begin
  select * into c from public.commerce_support_cases where id = p_case for update;
  if not found or uid is null or uid <> c.commerce_id then raise exception 'Demande introuvable.'; end if;
  if c.status not in ('open', 'merchant_replied') then raise exception 'Cette demande est déjà clôturée.'; end if;
  if p_action not in ('reply', 'resolve', 'decline') then raise exception 'Action invalide.'; end if;
  if char_length(btrim(coalesce(p_response, ''))) not between 5 and 1000 then
    raise exception 'La réponse doit contenir entre 5 et 1000 caractères.';
  end if;
  update public.commerce_support_cases
     set merchant_response = btrim(p_response),
         status = case when p_action = 'reply' then 'merchant_replied'
                       when p_action = 'resolve' then 'resolved' else 'declined' end,
         responded_at = now(),
         updated_at = now()
   where id = c.id;
  perform public.notify(c.client_id, 'commerce_support_updated',
    jsonb_build_object('order_id', c.order_id, 'case_id', c.id, 'status',
      case when p_action = 'reply' then 'merchant_replied'
           when p_action = 'resolve' then 'resolved' else 'declined' end));
end $$;

-- Listes d'achat enregistrées par le client pour une boutique.
create table if not exists public.commerce_saved_lists (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.profiles(id) on delete cascade,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 1 and 60),
  items jsonb not null check (jsonb_typeof(items) = 'array' and jsonb_array_length(items) between 1 and 50),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (client_id, commerce_id, name)
);
create index if not exists commerce_saved_lists_client_idx
  on public.commerce_saved_lists (client_id, commerce_id, updated_at desc);
alter table public.commerce_saved_lists enable row level security;
drop policy if exists "listes commerce: lecture client" on public.commerce_saved_lists;
create policy "listes commerce: lecture client" on public.commerce_saved_lists
  for select to authenticated using (client_id = auth.uid());

create or replace function public.save_commerce_shopping_list(
  p_commerce uuid,
  p_name text,
  p_items jsonb
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  list_id uuid;
begin
  if uid is null or not exists (select 1 from public.profiles where id = uid and role = 'client') then
    raise exception 'Réservé aux clients.';
  end if;
  if not public.pro_is_public_commerce(p_commerce) then raise exception 'Boutique indisponible.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) not between 1 and 60
     or p_items is null or jsonb_typeof(p_items) <> 'array'
     or jsonb_array_length(p_items) not between 1 and 50 then
    raise exception 'Nom ou liste de produits invalide.';
  end if;
  if exists (
    select 1 from jsonb_to_recordset(p_items) as x(product_id text, variant_id text, quantity integer)
     where x.product_id is null
        or x.product_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        or (nullif(trim(x.variant_id), '') is not null
            and x.variant_id !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$')
        or x.quantity is null or x.quantity not between 1 and 1000000
        or not exists (select 1 from public.commerce_products p
                        where p.id = case when x.product_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                                           then x.product_id::uuid end
                          and p.commerce_id = p_commerce)
        or (nullif(trim(x.variant_id), '') is not null and not exists (
              select 1 from public.commerce_product_variants v
               join public.commerce_products p on p.id = v.product_id
              where v.id = case when nullif(trim(x.variant_id), '') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                                then nullif(trim(x.variant_id), '')::uuid end
                and p.id = case when x.product_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
                                then x.product_id::uuid end
                and p.commerce_id = p_commerce))
  ) then raise exception 'La liste contient un produit ou une variante invalide.'; end if;

  insert into public.commerce_saved_lists (client_id, commerce_id, name, items)
  values (uid, p_commerce, btrim(p_name), p_items)
  on conflict (client_id, commerce_id, name) do update
    set items = excluded.items, updated_at = now()
  returning id into list_id;
  return list_id;
end $$;

create or replace function public.my_commerce_saved_lists(p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', l.id, 'name', l.name, 'items', l.items, 'created_at', l.created_at, 'updated_at', l.updated_at
  ) order by l.updated_at desc), '[]'::jsonb)
    from public.commerce_saved_lists l
   where l.client_id = auth.uid() and l.commerce_id = p_commerce
$$;

create or replace function public.delete_commerce_saved_list(p_list uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.commerce_saved_lists
   where id = p_list and client_id = auth.uid();
  if not found then raise exception 'Liste introuvable.'; end if;
end $$;

-- Politiques du commerçant et métrique de réponse calculée sur les commandes récentes.
alter table public.commerce_orders
  add column if not exists first_responded_at timestamptz;

create or replace function public.trg_commerce_order_first_response() returns trigger
language plpgsql as $$
begin
  if old.status = 'pending' and new.status in ('accepted', 'rejected')
     and new.first_responded_at is null then
    new.first_responded_at := now();
  end if;
  return new;
end $$;
drop trigger if exists commerce_order_first_response_trg on public.commerce_orders;
create trigger commerce_order_first_response_trg before update of status on public.commerce_orders
  for each row execute function public.trg_commerce_order_first_response();

create table if not exists public.commerce_shop_policies (
  commerce_id uuid primary key references public.professional_profiles(user_id) on delete cascade,
  returns_policy text check (returns_policy is null or char_length(returns_policy) <= 1000),
  delivery_policy text check (delivery_policy is null or char_length(delivery_policy) <= 1000),
  cancellation_policy text check (cancellation_policy is null or char_length(cancellation_policy) <= 1000),
  updated_at timestamptz not null default now()
);
alter table public.commerce_shop_policies enable row level security;
drop policy if exists "politiques commerce: lecture publique" on public.commerce_shop_policies;
create policy "politiques commerce: lecture publique" on public.commerce_shop_policies
  for select to anon, authenticated using (public.pro_is_public_commerce(commerce_id));
drop policy if exists "politiques commerce: lecture propriétaire" on public.commerce_shop_policies;
create policy "politiques commerce: lecture propriétaire" on public.commerce_shop_policies
  for select to authenticated using (commerce_id = auth.uid());

create or replace function public.save_commerce_shop_policies(
  p_returns text,
  p_delivery text,
  p_cancellation text
) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null or not exists (
    select 1 from public.professional_profiles
     where user_id = uid and account_kind = 'commerce' and status = 'approved'
  ) then raise exception 'Réservé aux commerçants approuvés.'; end if;
  if char_length(coalesce(p_returns, '')) > 1000
     or char_length(coalesce(p_delivery, '')) > 1000
     or char_length(coalesce(p_cancellation, '')) > 1000 then
    raise exception 'Chaque politique est limitée à 1000 caractères.';
  end if;
  insert into public.commerce_shop_policies
    (commerce_id, returns_policy, delivery_policy, cancellation_policy, updated_at)
  values (uid, nullif(btrim(coalesce(p_returns, '')), ''),
          nullif(btrim(coalesce(p_delivery, '')), ''),
          nullif(btrim(coalesce(p_cancellation, '')), ''), now())
  on conflict (commerce_id) do update
    set returns_policy = excluded.returns_policy,
        delivery_policy = excluded.delivery_policy,
        cancellation_policy = excluded.cancellation_policy,
        updated_at = now();
end $$;

create or replace function public.commerce_public_trust(p_commerce uuid) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  result jsonb;
begin
  if not public.pro_is_public_commerce(p_commerce) then raise exception 'Boutique indisponible.'; end if;
  select jsonb_build_object(
    'verified', true,
    'delivery_enabled', coalesce(d.enabled, false),
    'response_count', coalesce(r.response_count, 0),
    'response_hours', case when r.response_count >= 3 then round(r.response_hours::numeric, 1) end,
    'returns_policy', p.returns_policy,
    'delivery_policy', p.delivery_policy,
    'cancellation_policy', p.cancellation_policy
  ) into result
    from public.professional_profiles pp
    left join public.commerce_delivery_settings d on d.commerce_id = pp.user_id
    left join public.commerce_shop_policies p on p.commerce_id = pp.user_id
    left join lateral (
      select count(*)::integer as response_count,
             avg(extract(epoch from (o.first_responded_at - o.created_at)) / 3600.0) as response_hours
        from (select first_responded_at, created_at
                from public.commerce_orders
               where commerce_id = pp.user_id and first_responded_at is not null
               order by first_responded_at desc limit 50) o
    ) r on true
   where pp.user_id = p_commerce and pp.account_kind = 'commerce';
  return result;
end $$;

-- Recherche : ajoute le tri et le filtre livraison, et utilise notes/prix commerce pour les boutiques.
drop function if exists public.search_professionals(
  uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint,
  integer, integer, numeric, double precision, double precision, numeric, text
);

create function public.search_professionals(
  p_ids uuid[] default null, p_q text default null,
  p_category uuid default null, p_subcategory uuid default null,
  p_governorate smallint default null, p_delegation integer default null,
  p_min_price numeric default null, p_max_price numeric default null,
  p_weekday smallint default null, p_limit integer default 20, p_offset integer default 0,
  p_min_rating numeric default null, p_lat double precision default null,
  p_lng double precision default null, p_max_km numeric default null, p_kind text default null,
  p_delivery_only boolean default false, p_sort text default 'recommended'
) returns table (
  user_id uuid, business_name text, description text, photo_path text,
  governorate_id smallint, delegation_id integer, min_price numeric, services_count integer,
  rating_avg numeric, rating_count integer,
  latitude double precision, longitude double precision, is_exact boolean, distance_km numeric,
  account_kind text, public_phone text, open_now boolean, main_category jsonb,
  cover_path text, promo_count integer
)
language sql stable security definer set search_path = public as $$
  select y.user_id, y.business_name, y.description, y.photo_path, y.governorate_id, y.delegation_id,
         y.min_price, y.services_count, y.rating_avg, y.rating_count, y.lat, y.lng,
         y.is_exact, y.distance_km, y.account_kind, y.public_phone, y.open_now,
         y.main_category, y.cover_path, y.promo_count
    from (
      select x.*,
             case when p_lat is null or p_lng is null or x.lat is null then null
                  else round(public.haversine_km(p_lat, p_lng, x.lat, x.lng)::numeric, 1) end as distance_km
        from (
          select p.user_id, p.business_name, p.description, p.photo_path, p.governorate_id, p.delegation_id,
                 case when p.account_kind = 'commerce' then (
                   select min(prices.price) from (
                     select cp.price from public.commerce_products cp
                      where cp.commerce_id = p.user_id and cp.is_active
                        and not exists (select 1 from public.commerce_product_variants v
                                         where v.product_id = cp.id and v.is_active)
                     union all
                     select v.price from public.commerce_product_variants v
                       join public.commerce_products cp on cp.id = v.product_id
                      where cp.commerce_id = p.user_id and cp.is_active and v.is_active
                   ) prices
                 ) else (
                   select min(s.price) from public.services s
                    where s.user_id = p.user_id and s.is_active and s.price is not null
                      and (p_category is null or s.category_id = p_category)
                 ) end as min_price,
                 (select count(*)::integer from public.services s where s.user_id = p.user_id and s.is_active) as services_count,
                 case when p.account_kind = 'commerce' then
                   (select round(avg(r.rating)::numeric, 1) from public.commerce_reviews r
                     where r.commerce_id = p.user_id and r.product_id is null and not r.is_hidden)
                 else
                   (select round(avg(r.rating)::numeric, 1) from public.reviews r
                     where r.professional_id = p.user_id and not r.is_hidden)
                 end as rating_avg,
                 case when p.account_kind = 'commerce' then
                   (select count(*)::integer from public.commerce_reviews r
                     where r.commerce_id = p.user_id and r.product_id is null and not r.is_hidden)
                 else
                   (select count(*)::integer from public.reviews r
                     where r.professional_id = p.user_id and not r.is_hidden)
                 end as rating_count,
                 coalesce(p.latitude, g.latitude) as lat,
                 coalesce(p.longitude, g.longitude) as lng,
                 (p.latitude is not null) as is_exact,
                 p.account_kind,
                 case when p.account_kind = 'commerce' then p.phone end as public_phone,
                 exists (select 1 from public.availability_rules r
                          where r.user_id = p.user_id
                            and r.weekday = extract(isodow from (now() at time zone 'Africa/Tunis'))::smallint
                            and (now() at time zone 'Africa/Tunis')::time >= r.start_time
                            and (now() at time zone 'Africa/Tunis')::time < r.end_time) as open_now,
                 (select jsonb_build_object('id', c.id, 'slug', c.slug, 'name_fr', c.name_fr,
                          'name_ar', c.name_ar, 'icon', c.icon, 'image_path', c.image_path)
                    from public.professional_categories pc
                    join public.categories c on c.id = pc.category_id
                   where pc.user_id = p.user_id order by c.sort_order limit 1) as main_category,
                 p.cover_path,
                 (select count(*)::integer from public.promotions pr
                   where pr.owner_id = p.user_id and pr.status = 'approved'
                     and pr.ends_at >= public.tn_today()) as promo_count
            from public.professional_profiles p
            left join public.governorates g on g.id = p.governorate_id
           where public.pro_is_public(p.user_id)
             and (p_kind is null or p.account_kind = p_kind)
             and (p_ids is null or p.user_id = any(p_ids))
             and (p_category is null or exists (select 1 from public.professional_categories c
                    where c.user_id = p.user_id and c.category_id = p_category))
             and (p_subcategory is null or exists (select 1 from public.services s
                    where s.user_id = p.user_id and s.is_active and s.subcategory_id = p_subcategory))
             and (p_governorate is null or exists (select 1 from public.professional_areas a
                    where a.user_id = p.user_id and a.governorate_id = p_governorate
                      and (a.delegation_id is null or p_delegation is null or a.delegation_id = p_delegation)))
             and (p_weekday is null or exists (select 1 from public.availability_rules r
                    where r.user_id = p.user_id and r.weekday = p_weekday))
             and ((p_min_price is null and p_max_price is null) or (
               case when p.account_kind = 'commerce' then exists (
                 select 1 from (
                   select cp.price from public.commerce_products cp
                    where cp.commerce_id = p.user_id and cp.is_active
                      and not exists (select 1 from public.commerce_product_variants v
                                       where v.product_id = cp.id and v.is_active)
                   union all
                   select v.price from public.commerce_product_variants v
                     join public.commerce_products cp on cp.id = v.product_id
                    where cp.commerce_id = p.user_id and cp.is_active and v.is_active
                 ) prices
                  where (p_min_price is null or prices.price >= p_min_price)
                    and (p_max_price is null or prices.price <= p_max_price)
               ) else exists (select 1 from public.services s
                               where s.user_id = p.user_id and s.is_active and s.price is not null
                                 and (p_category is null or s.category_id = p_category)
                                 and (p_min_price is null or s.price >= p_min_price)
                                 and (p_max_price is null or s.price <= p_max_price))
               end
             ))
             and (not coalesce(p_delivery_only, false) or
                  (p.account_kind = 'commerce' and exists (
                    select 1 from public.commerce_delivery_settings d
                     where d.commerce_id = p.user_id and d.enabled and cardinality(d.zones) > 0
                  )))
             and (coalesce(p_q, '') = ''
                  or p.business_name ilike '%' || p_q || '%'
                  or coalesce(p.description, '') ilike '%' || p_q || '%'
                  or exists (select 1 from public.services s
                              where s.user_id = p.user_id and s.is_active and s.title ilike '%' || p_q || '%')
                  or exists (select 1 from public.commerce_products cp
                              where cp.commerce_id = p.user_id and cp.is_active and cp.title ilike '%' || p_q || '%'))
        ) x
    ) y
   where (p_min_rating is null or coalesce(y.rating_avg, 0) >= p_min_rating)
     and (p_max_km is null or p_lat is null or (y.distance_km is not null and y.distance_km <= p_max_km))
   order by
     case when p_sort = 'rating' then y.rating_avg end desc nulls last,
     case when p_sort = 'price_low' then y.min_price end asc nulls last,
     case when p_sort = 'price_high' then y.min_price end desc nulls last,
     case when p_sort = 'distance' and p_lat is not null and p_lng is not null then y.distance_km end asc nulls last,
     case when p_sort = 'open_now' then y.open_now end desc nulls last,
     case when p_sort not in ('rating', 'price_low', 'price_high', 'distance', 'open_now')
            and y.account_kind = 'commerce' then 0 else 1 end,
     case when p_sort = 'recommended' and p_lat is not null and p_lng is not null then y.distance_km end nulls last,
     y.business_name
   limit least(greatest(p_limit, 1), 50) offset greatest(p_offset, 0)
$$;

do $$
declare f text;
begin
  foreach f in array array[
    'booking_slot_available(uuid, timestamptz, uuid)',
    'request_booking_reschedule(uuid, timestamptz)',
    'booking_reschedule_action(uuid, text)',
    'create_commerce_support_case(uuid, text, text, text)',
    'commerce_support_case_action(uuid, text, text)',
    'save_commerce_shopping_list(uuid, text, jsonb)',
    'my_commerce_saved_lists(uuid)',
    'delete_commerce_saved_list(uuid)',
    'save_commerce_shop_policies(text, text, text)',
    'commerce_public_trust(uuid)',
    'search_professionals(uuid[], text, uuid, uuid, smallint, integer, numeric, numeric, smallint, integer, integer, numeric, double precision, double precision, numeric, text, boolean, text)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  revoke execute on function public.send_booking_reminders() from public, anon, authenticated;
  revoke execute on function public.booking_slot_available(uuid, timestamptz, uuid) from public, anon, authenticated;
  revoke execute on function public.trg_booking_reschedule_history() from public, anon, authenticated;
  revoke execute on function public.trg_commerce_order_first_response() from public, anon, authenticated;
end $$;
