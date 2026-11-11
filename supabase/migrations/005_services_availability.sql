-- M10b : services et tarifs du professionnel, disponibilités (horaires + jours bloqués).
-- À exécuter dans Supabase > SQL Editor (après 001 à 004).

create function public.pro_is_approved(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from professional_profiles where user_id = uid and status = 'approved')
$$;

-- Services (prestations) : désactivés au lieu d'être supprimés (historique conservé)
create table public.services (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  category_id uuid not null references public.categories(id),
  subcategory_id uuid references public.subcategories(id),
  title text not null check (char_length(trim(title)) between 2 and 120),
  description text,
  price_type text not null check (price_type in ('fixed', 'from', 'hourly', 'quote')),
  price numeric(10, 3) check (price is null or price > 0),
  travel_fee numeric(10, 3) check (travel_fee is null or travel_fee >= 0),
  conditions text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check ((price_type = 'quote' and price is null) or (price_type <> 'quote' and price is not null))
);
create index on public.services (user_id);

create function public.services_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' and new.user_id <> old.user_id then
    raise exception 'propriétaire non modifiable';
  end if;
  if not exists (select 1 from professional_categories
                  where user_id = new.user_id and category_id = new.category_id) then
    raise exception 'catégorie non autorisée pour ce professionnel';
  end if;
  if new.subcategory_id is not null and not exists
     (select 1 from subcategories where id = new.subcategory_id and category_id = new.category_id) then
    raise exception 'sous-catégorie incorrecte';
  end if;
  if new.is_active and (tg_op = 'INSERT' or not old.is_active) then
    if (select count(*) from services
         where user_id = new.user_id and is_active and id <> new.id) >= 20 then
      raise exception 'maximum 20 prestations actives';
    end if;
  end if;
  new.updated_at := now();
  return new;
end $$;
create trigger services_guard_trg before insert or update on public.services
  for each row execute function public.services_guard();

-- Horaires hebdomadaires (1 = lundi ... 7 = dimanche)
create table public.availability_rules (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  weekday smallint not null check (weekday between 1 and 7),
  start_time time not null,
  end_time time not null,
  created_at timestamptz not null default now(),
  check (end_time > start_time)
);
create index on public.availability_rules (user_id);

create function public.availability_no_overlap() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from availability_rules r
              where r.user_id = new.user_id and r.weekday = new.weekday and r.id <> new.id
                and r.start_time < new.end_time and r.end_time > new.start_time) then
    raise exception 'créneau en conflit avec un autre créneau';
  end if;
  return new;
end $$;
create trigger availability_no_overlap_trg before insert or update on public.availability_rules
  for each row execute function public.availability_no_overlap();

-- Jours de repos / dates bloquées
create table public.availability_blocks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  block_date date not null,
  note text,
  unique (user_id, block_date)
);

-- Sécurité (RLS) : seul un professionnel APPROUVÉ gère ses services et ses disponibilités
alter table public.services enable row level security;
alter table public.availability_rules enable row level security;
alter table public.availability_blocks enable row level security;

create policy "services: lecture par le propriétaire" on public.services
  for select to authenticated using (auth.uid() = user_id);
create policy "services: ajout" on public.services
  for insert to authenticated with check (auth.uid() = user_id and public.pro_is_approved(user_id));
create policy "services: modification" on public.services
  for update to authenticated using (auth.uid() = user_id and public.pro_is_approved(user_id))
  with check (auth.uid() = user_id);

create policy "horaires: lecture par le propriétaire" on public.availability_rules
  for select to authenticated using (auth.uid() = user_id);
create policy "horaires: ajout" on public.availability_rules
  for insert to authenticated with check (auth.uid() = user_id and public.pro_is_approved(user_id));
create policy "horaires: suppression" on public.availability_rules
  for delete to authenticated using (auth.uid() = user_id and public.pro_is_approved(user_id));

create policy "dates bloquées: lecture par le propriétaire" on public.availability_blocks
  for select to authenticated using (auth.uid() = user_id);
create policy "dates bloquées: ajout" on public.availability_blocks
  for insert to authenticated with check (auth.uid() = user_id and public.pro_is_approved(user_id));
create policy "dates bloquées: suppression" on public.availability_blocks
  for delete to authenticated using (auth.uid() = user_id and public.pro_is_approved(user_id));
