-- Réservations chez les commerces (lavage auto, coiffeur, table au restaurant…).
-- Le commerçant active les réservations, choisit la durée d'un créneau et combien de clients en même temps.
-- Le client choisit un jour et une heure libres ; le commerçant confirme ou refuse.
-- À exécuter après 020. Peut être relancé.

-- 1. Réglages du commerce
alter table public.professional_profiles add column if not exists accepts_bookings boolean not null default false;
alter table public.professional_profiles add column if not exists booking_minutes integer not null default 30;
alter table public.professional_profiles add column if not exists booking_capacity integer not null default 1;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'pro_booking_minutes_check') then
    alter table public.professional_profiles add constraint pro_booking_minutes_check check (booking_minutes between 10 and 240);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'pro_booking_capacity_check') then
    alter table public.professional_profiles add constraint pro_booking_capacity_check check (booking_capacity between 1 and 50);
  end if;
end $$;

-- 2. Les réservations
create sequence if not exists public.commerce_booking_seq;
create table if not exists public.commerce_bookings (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default ('C-' || lpad(nextval('public.commerce_booking_seq')::text, 6, '0')),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  client_id uuid not null references public.profiles(id) on delete cascade,
  service_id uuid references public.services(id) on delete set null,
  starts_at timestamptz not null,
  ends_at timestamptz not null check (ends_at > starts_at),
  people smallint not null default 1 check (people between 1 and 50),
  note text check (note is null or char_length(note) <= 500),
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'declined', 'cancelled', 'done', 'no_show')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists commerce_bookings_commerce_idx on public.commerce_bookings (commerce_id, starts_at);
create index if not exists commerce_bookings_client_idx on public.commerce_bookings (client_id, starts_at desc);
alter table public.commerce_bookings enable row level security;
drop policy if exists "réservations commerce: lecture par les parties" on public.commerce_bookings;
create policy "réservations commerce: lecture par les parties" on public.commerce_bookings
  for select to authenticated using (client_id = auth.uid() or commerce_id = auth.uid());

-- 3. Informations publiques de réservation d'un commerce
create or replace function public.commerce_booking_info(p_commerce uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('accepts', p.accepts_bookings and public.pro_is_public(p.user_id),
                            'minutes', p.booking_minutes, 'capacity', p.booking_capacity)
    from professional_profiles p where p.user_id = p_commerce and p.account_kind = 'commerce'
$$;

-- 4. Créneaux libres d'un jour (selon les horaires, les jours fermés et les réservations déjà prises)
create or replace function public.commerce_slots(p_commerce uuid, p_date date) returns table (slot_start timestamptz, free integer)
language sql stable security definer set search_path = public as $$
  with c as (
    select p.user_id, p.booking_minutes as mins, p.booking_capacity as cap
      from professional_profiles p
     where p.user_id = p_commerce and p.account_kind = 'commerce' and p.accepts_bookings and public.pro_is_public(p.user_id)
  ),
  s as (
    select distinct ((p_date + r.start_time) at time zone 'Africa/Tunis') + (g.n * c.mins * interval '1 minute') as slot, c.mins, c.cap
      from c
      join availability_rules r on r.user_id = c.user_id and r.weekday = extract(isodow from p_date)::integer
      cross join generate_series(0, 287) as g(n)
     where (g.n + 1) * c.mins <= extract(epoch from (r.end_time - r.start_time)) / 60
       and not exists (select 1 from availability_blocks bl where bl.user_id = c.user_id and bl.block_date = p_date)
  )
  select s.slot,
         (s.cap - (select count(*) from commerce_bookings b
                    where b.commerce_id = p_commerce and b.status in ('pending', 'confirmed')
                      and tstzrange(b.starts_at, b.ends_at) && tstzrange(s.slot, s.slot + s.mins * interval '1 minute')))::integer
    from s
   where s.slot > now() + interval '15 minutes'
     and p_date between (now() at time zone 'Africa/Tunis')::date and (now() at time zone 'Africa/Tunis')::date + 60
   order by s.slot
$$;

-- 5. Le client réserve
create or replace function public.create_commerce_booking(p_commerce uuid, p_starts_at timestamptz, p_service uuid default null,
                                                          p_people integer default 1, p_note text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); c professional_profiles%rowtype; bid uuid; d date := (p_starts_at at time zone 'Africa/Tunis')::date;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if uid = p_commerce then raise exception 'Vous ne pouvez pas réserver chez vous-même.'; end if;
  select * into c from professional_profiles where user_id = p_commerce for update;  -- une réservation à la fois pour ce commerce
  if not found or c.account_kind <> 'commerce' or not c.accepts_bookings or not public.pro_is_public(p_commerce) then
    raise exception 'Ce commerce ne prend pas de réservations.';
  end if;
  if p_service is not null and not exists (select 1 from services where id = p_service and user_id = p_commerce and is_active) then
    raise exception 'Prestation introuvable.';
  end if;
  if coalesce(p_people, 1) not between 1 and 50 then raise exception 'Nombre de personnes invalide.'; end if;
  if (select count(*) from commerce_bookings where client_id = uid and commerce_id = p_commerce
        and status in ('pending', 'confirmed') and starts_at > now()) >= 3 then
    raise exception 'Vous avez déjà 3 réservations à venir chez ce commerce.';
  end if;
  if not exists (select 1 from public.commerce_slots(p_commerce, d) s where s.slot_start = p_starts_at and s.free > 0) then
    raise exception 'Ce créneau n''est plus disponible.';
  end if;
  insert into commerce_bookings (commerce_id, client_id, service_id, starts_at, ends_at, people, note)
  values (p_commerce, uid, p_service, p_starts_at, p_starts_at + c.booking_minutes * interval '1 minute',
          coalesce(p_people, 1), nullif(left(trim(coalesce(p_note, '')), 500), ''))
  returning id into bid;
  perform public.notify(p_commerce, 'cbooking_new', jsonb_build_object('booking_id', bid, 'role', 'commerce'));
  return bid;
end $$;

-- 6. Confirmer, refuser, terminer (commerçant) ou annuler (client)
create or replace function public.commerce_booking_action(p_id uuid, p_action text) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); b commerce_bookings%rowtype; new_status text; other uuid; other_role text;
begin
  select * into b from commerce_bookings where id = p_id for update;
  if not found or uid is null or not (uid = b.client_id or uid = b.commerce_id) then raise exception 'Réservation introuvable.'; end if;
  if uid = b.commerce_id then
    new_status := case
      when p_action = 'confirm' and b.status = 'pending' then 'confirmed'
      when p_action = 'decline' and b.status = 'pending' then 'declined'
      when p_action = 'done' and b.status = 'confirmed' then 'done'
      when p_action = 'no_show' and b.status = 'confirmed' and b.starts_at < now() then 'no_show'
      when p_action = 'cancel' and b.status in ('pending', 'confirmed') then 'cancelled'
    end;
    other := b.client_id; other_role := 'client';
  else
    new_status := case
      when p_action = 'cancel' and b.status in ('pending', 'confirmed') and b.starts_at > now() then 'cancelled'
    end;
    other := b.commerce_id; other_role := 'commerce';
  end if;
  if new_status is null then raise exception 'Action impossible pour cette réservation.'; end if;
  update commerce_bookings set status = new_status, updated_at = now() where id = p_id;
  perform public.notify(other, 'cbooking_status', jsonb_build_object('booking_id', p_id, 'status', new_status, 'role', other_role));
end $$;

-- 7. Mes réservations (client) ou les réservations de mon commerce
create or replace function public.my_commerce_bookings(p_as text default 'client') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.sort_key), '[]'::jsonb) from (
    select b.id, b.number, b.status, b.starts_at, b.ends_at, b.people, b.note, b.created_at, b.commerce_id,
           p.business_name, p.photo_path,
           case when p_as = 'client' then p.phone end as commerce_phone,
           s.title as service_title, s.price as service_price,
           case when p_as = 'commerce' then trim(coalesce(cl.first_name, '') || ' ' || coalesce(cl.last_name, '')) end as client_name,
           case when p_as = 'commerce' and b.status in ('confirmed', 'done', 'no_show') then cl.phone end as client_phone,
           -- à venir d'abord (par date), puis le passé (le plus récent d'abord)
           case when b.starts_at >= now() and b.status in ('pending', 'confirmed')
                then extract(epoch from b.starts_at) else 1e12 - extract(epoch from b.starts_at) end as sort_key
      from commerce_bookings b
      join professional_profiles p on p.user_id = b.commerce_id
      join profiles cl on cl.id = b.client_id
      left join services s on s.id = b.service_id
     where (p_as = 'client' and b.client_id = auth.uid()) or (p_as = 'commerce' and b.commerce_id = auth.uid())
     limit 200
  ) x
$$;

-- 8. Réglages (par le commerçant lui-même)
create or replace function public.set_booking_settings(p_accepts boolean, p_minutes integer, p_capacity integer) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_minutes not between 10 and 240 or p_capacity not between 1 and 50 then raise exception 'Valeurs invalides.'; end if;
  update professional_profiles
     set accepts_bookings = coalesce(p_accepts, false), booking_minutes = p_minutes, booking_capacity = p_capacity
   where user_id = auth.uid() and account_kind = 'commerce';
  if not found then raise exception 'Réservé aux commerçants.'; end if;
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'commerce_booking_info(uuid)', 'commerce_slots(uuid, date)',
    'create_commerce_booking(uuid, timestamptz, uuid, integer, text)', 'commerce_booking_action(uuid, text)',
    'my_commerce_bookings(text)', 'set_booking_settings(boolean, integer, integer)'
  ] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
