-- M06 : réservations (rendez-vous après acceptation d'un devis), créneaux disponibles, cycle de vie.
-- À exécuter dans Supabase > SQL Editor (après 001 à 009). Peut être exécuté plusieurs fois.

create sequence if not exists public.booking_number_seq;

create table if not exists public.bookings (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default ('R-' || lpad(nextval('public.booking_number_seq')::text, 6, '0')),
  request_id uuid not null references public.requests(id),
  offer_id uuid not null references public.offers(id),
  client_id uuid not null references public.profiles(id),
  professional_id uuid not null references public.professional_profiles(user_id),
  starts_at timestamptz not null,
  ends_at timestamptz not null check (ends_at > starts_at),
  price numeric(10, 3) not null,
  status text not null default 'scheduled' check (status in
    ('scheduled', 'pro_on_way', 'in_progress', 'awaiting_confirmation', 'completed',
     'payment_pending', 'paid', 'cancelled', 'disputed', 'refunded')),
  cancelled_by text check (cancelled_by is null or cancelled_by in ('client', 'professional')),
  cancel_reason text,
  cancelled_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
-- Une demande ne peut avoir qu'une seule réservation active (une réservation ne peut pas être acceptée deux fois)
create unique index if not exists bookings_one_active_per_request on public.bookings (request_id) where status <> 'cancelled';
create index if not exists bookings_client_idx on public.bookings (client_id);
create index if not exists bookings_pro_idx on public.bookings (professional_id, starts_at);

create table if not exists public.booking_status_history (
  id bigint generated always as identity primary key,
  booking_id uuid not null references public.bookings(id) on delete cascade,
  from_status text,
  to_status text not null,
  changed_by uuid,
  changed_at timestamptz not null default now()
);

create or replace function public.bookings_before_update() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists bookings_before_update_trg on public.bookings;
create trigger bookings_before_update_trg before update on public.bookings
  for each row execute function public.bookings_before_update();

create or replace function public.bookings_log() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into booking_status_history (booking_id, to_status, changed_by) values (new.id, new.status, auth.uid());
  elsif new.status is distinct from old.status then
    insert into booking_status_history (booking_id, from_status, to_status, changed_by)
    values (new.id, old.status, new.status, auth.uid());
  end if;
  return new;
end $$;
drop trigger if exists bookings_log_trg on public.bookings;
create trigger bookings_log_trg after insert or update on public.bookings
  for each row execute function public.bookings_log();

alter table public.bookings enable row level security;
alter table public.booking_status_history enable row level security;
drop policy if exists "réservations: lecture" on public.bookings;
create policy "réservations: lecture" on public.bookings
  for select to authenticated using (client_id = auth.uid() or professional_id = auth.uid());
drop policy if exists "historique réservation: lecture" on public.booking_status_history;
create policy "historique réservation: lecture" on public.booking_status_history
  for select to authenticated using (exists (select 1 from public.bookings b
    where b.id = booking_id and (b.client_id = auth.uid() or b.professional_id = auth.uid())));

-- Créneaux réellement disponibles : horaires du professionnel, hors dates bloquées, hors réservations, au moins 2 h à l'avance
create or replace function public.available_slots(
  p_professional uuid, p_from date, p_days integer default 14, p_duration integer default 120
) returns table (slot_start timestamptz)
language sql stable security definer set search_path = public as $$
  select s.slot
    from (
      select distinct ((dd.d + r.start_time + (g.n * interval '1 hour')) at time zone 'Africa/Tunis') as slot
        from generate_series(p_from::timestamp, (p_from + (least(greatest(p_days, 1), 60) - 1))::timestamp, interval '1 day') as dd(d)
        join availability_rules r
          on r.user_id = p_professional and r.weekday = extract(isodow from dd.d)::integer
        cross join generate_series(0, 23) as g(n)
       where public.pro_is_approved(p_professional)
         and (r.end_time - r.start_time) >= ((g.n * 60 + p_duration) * interval '1 minute')
         and not exists (select 1 from availability_blocks bl
                          where bl.user_id = p_professional and bl.block_date = dd.d::date)
    ) s
   where s.slot > now() + interval '2 hours'
     and not exists (select 1 from bookings b
                      where b.professional_id = p_professional and b.status <> 'cancelled'
                        and tstzrange(b.starts_at, b.ends_at) && tstzrange(s.slot, s.slot + (p_duration * interval '1 minute')))
   order by s.slot
$$;

-- Le client réserve un créneau après avoir accepté un devis
create or replace function public.create_booking(p_request_id uuid, p_starts_at timestamptz) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  r requests%rowtype;
  o offers%rowtype;
  bid uuid;
begin
  if uid is null or not public.is_client(uid) then raise exception 'Réservé aux clients.'; end if;
  select * into r from requests where id = p_request_id for update;
  if not found or r.client_id <> uid then raise exception 'Demande introuvable.'; end if;
  if r.status <> 'accepted' then raise exception 'Acceptez d''abord un devis.'; end if;
  if exists (select 1 from bookings where request_id = p_request_id and status <> 'cancelled') then
    raise exception 'Cette demande a déjà une réservation.';
  end if;
  select * into o from offers where request_id = p_request_id and status = 'accepted';
  if not found then raise exception 'Devis accepté introuvable.'; end if;
  perform 1 from professional_profiles where user_id = o.professional_id for update;  -- une seule réservation à la fois pour ce professionnel
  if not exists (select 1 from public.available_slots(o.professional_id, (p_starts_at at time zone 'Africa/Tunis')::date, 1, 120) s
                  where s.slot_start = p_starts_at) then
    raise exception 'Ce créneau n''est plus disponible.';
  end if;
  insert into bookings (request_id, offer_id, client_id, professional_id, starts_at, ends_at, price)
  values (p_request_id, o.id, uid, o.professional_id, p_starts_at, p_starts_at + interval '120 minutes', o.total_price)
  returning id into bid;
  return bid;
end $$;

-- Cycle de vie : chaque transition est contrôlée par le serveur
create or replace function public.booking_action(p_booking_id uuid, p_action text, p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  b bookings%rowtype;
  is_pro boolean;
  is_cli boolean;
begin
  select * into b from bookings where id = p_booking_id for update;
  if not found then raise exception 'Réservation introuvable.'; end if;
  is_pro := b.professional_id = uid;
  is_cli := b.client_id = uid;
  if not (is_pro or is_cli) then raise exception 'Accès refusé.'; end if;

  if p_action = 'on_way' and is_pro and b.status = 'scheduled' then
    update bookings set status = 'pro_on_way' where id = b.id;
  elsif p_action = 'start' and is_pro and b.status in ('scheduled', 'pro_on_way') then
    update bookings set status = 'in_progress' where id = b.id;
  elsif p_action = 'finish' and is_pro and b.status = 'in_progress' then
    update bookings set status = 'awaiting_confirmation' where id = b.id;
  elsif p_action = 'confirm' and is_cli and b.status = 'awaiting_confirmation' then
    update bookings set status = 'completed' where id = b.id;
  elsif p_action = 'cancel' and ((is_cli and b.status = 'scheduled') or (is_pro and b.status in ('scheduled', 'pro_on_way'))) then
    update bookings
       set status = 'cancelled',
           cancelled_by = case when is_pro then 'professional' else 'client' end,
           cancel_reason = left(nullif(trim(p_reason), ''), 500),
           cancelled_at = now()
     where id = b.id;
  else
    raise exception 'Action impossible.';
  end if;
end $$;

-- Gestion des conflits : on ne peut pas bloquer une date ou supprimer un horaire qui a une réservation
create or replace function public.block_date_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from bookings b
              where b.professional_id = new.user_id
                and b.status in ('scheduled', 'pro_on_way', 'in_progress')
                and (b.starts_at at time zone 'Africa/Tunis')::date = new.block_date) then
    raise exception 'Vous avez déjà une réservation ce jour-là.';
  end if;
  return new;
end $$;
drop trigger if exists block_date_guard_trg on public.availability_blocks;
create trigger block_date_guard_trg before insert on public.availability_blocks
  for each row execute function public.block_date_guard();

create or replace function public.rule_delete_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from bookings b
              where b.professional_id = old.user_id
                and b.status in ('scheduled', 'pro_on_way')
                and b.starts_at > now()
                and extract(isodow from (b.starts_at at time zone 'Africa/Tunis'))::integer = old.weekday
                and (b.starts_at at time zone 'Africa/Tunis')::time >= old.start_time
                and (b.starts_at at time zone 'Africa/Tunis')::time < old.end_time) then
    raise exception 'Une réservation à venir utilise ce créneau.';
  end if;
  return old;
end $$;
drop trigger if exists rule_delete_guard_trg on public.availability_rules;
create trigger rule_delete_guard_trg before delete on public.availability_rules
  for each row execute function public.rule_delete_guard();

revoke execute on function public.available_slots(uuid, date, integer, integer) from public, anon;
revoke execute on function public.create_booking(uuid, timestamptz) from public, anon;
revoke execute on function public.booking_action(uuid, text, text) from public, anon;
grant execute on function public.available_slots(uuid, date, integer, integer) to authenticated;
grant execute on function public.create_booking(uuid, timestamptz) to authenticated;
grant execute on function public.booking_action(uuid, text, text) to authenticated;
