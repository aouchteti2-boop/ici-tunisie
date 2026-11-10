-- M02 : profils et rôles. À exécuter dans Supabase > SQL Editor.

create type public.user_role as enum
  ('client', 'professional', 'admin_main', 'admin_validation', 'admin_ops', 'admin_finance', 'support');

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  role public.user_role not null default 'client',
  first_name text,
  last_name text,
  phone text check (phone is null or phone ~ '^\+216[2-579][0-9]{7}$'),
  language text not null default 'fr' check (language in ('ar', 'fr')),
  avatar_path text,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.profiles enable row level security;

create policy "profil: lecture par le propriétaire" on public.profiles
  for select using (auth.uid() = id);
create policy "profil: modification par le propriétaire" on public.profiles
  for update using (auth.uid() = id) with check (auth.uid() = id);

-- Un utilisateur ne peut JAMAIS changer son rôle ni son statut depuis l'application.
create function public.protect_profile_columns() returns trigger
language plpgsql as $$
begin
  if auth.uid() is not null
     and (new.role is distinct from old.role or new.is_active is distinct from old.is_active) then
    raise exception 'role and status cannot be changed by the user';
  end if;
  new.updated_at = now();
  return new;
end $$;

create trigger profiles_protect before update on public.profiles
  for each row execute function public.protect_profile_columns();

-- Création automatique du profil à l'inscription. Seuls client et professional sont possibles.
create function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare
  r public.user_role := 'client';
  ph text := new.raw_user_meta_data->>'phone';
  lg text := new.raw_user_meta_data->>'language';
begin
  if new.raw_user_meta_data->>'role' = 'professional' then
    r := 'professional';
  end if;
  insert into public.profiles (id, role, first_name, last_name, phone, language)
  values (
    new.id, r,
    new.raw_user_meta_data->>'first_name',
    new.raw_user_meta_data->>'last_name',
    case when ph ~ '^\+216[2-579][0-9]{7}$' then ph else null end,
    case when lg in ('ar', 'fr') then lg else 'fr' end
  );
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();
