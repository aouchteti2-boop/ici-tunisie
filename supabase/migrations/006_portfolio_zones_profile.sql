-- M10c : portfolio (photos publiques), zones modifiables après approbation, profil public.
-- À exécuter dans Supabase > SQL Editor (après 001 à 005). Ce script peut être exécuté plusieurs fois sans erreur.

alter table public.professional_profiles add column if not exists photo_path text;

-- Règles de modification : un profil approuvé ne peut modifier directement que sa description et sa photo.
create or replace function public.pro_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare missing text[];
begin
  if auth.uid() is not null then  -- appel depuis l'application (pas depuis le tableau de bord Supabase)
    if old.status = 'approved' and new.status = 'approved' then
      if (new.activity_type, new.business_name, new.manager_name, new.phone, new.email,
          new.governorate_id, new.delegation_id, new.address_text)
         is distinct from
         (old.activity_type, old.business_name, old.manager_name, old.phone, old.email,
          old.governorate_id, old.delegation_id, old.address_text) then
        raise exception 'modification sensible : nouvelle validation requise';
      end if;
      if coalesce(trim(new.description), '') = '' then
        raise exception 'description obligatoire';
      end if;
    elsif old.status not in ('draft', 'correction_requested') then
      raise exception 'dossier verrouillé';
    elsif new.status not in (old.status, 'pending') then
      raise exception 'changement de statut interdit';
    end if;
    new.review_note := old.review_note;
    new.reviewed_at := old.reviewed_at;
    new.submitted_at := old.submitted_at;
  end if;
  if new.status in ('pending', 'approved') and new.status is distinct from old.status then
    missing := public.pro_missing_items(new.user_id);
    if coalesce(array_length(missing, 1), 0) > 0 then
      raise exception 'dossier incomplet: %', array_to_string(missing, ',');
    end if;
  end if;
  if new.status = 'pending' and old.status is distinct from 'pending' then
    new.submitted_at := now();
  end if;
  if new.status in ('approved', 'rejected', 'correction_requested', 'suspended')
     and new.status is distinct from old.status then
    new.reviewed_at := now();
  end if;
  new.updated_at := now();
  return new;
end $$;

-- Zones : modifiables aussi après approbation, mais il en faut toujours au moins une
drop policy if exists "pro zones: ajout" on public.professional_areas;
drop policy if exists "pro zones: suppression" on public.professional_areas;
drop policy if exists "pro zones: ajout" on public.professional_areas;
create policy "pro zones: ajout" on public.professional_areas
  for insert to authenticated
  with check (auth.uid() = user_id and (public.pro_is_editable(user_id) or public.pro_is_approved(user_id)));
drop policy if exists "pro zones: suppression" on public.professional_areas;
create policy "pro zones: suppression" on public.professional_areas
  for delete to authenticated
  using (auth.uid() = user_id and (public.pro_is_editable(user_id) or public.pro_is_approved(user_id)));

create or replace function public.areas_keep_one() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and public.pro_is_approved(old.user_id)
     and not exists (select 1 from professional_areas where user_id = old.user_id and id <> old.id) then
    raise exception 'au moins une zone d''intervention est requise';
  end if;
  return old;
end $$;
drop trigger if exists areas_keep_one_trg on public.professional_areas;
create trigger areas_keep_one_trg before delete on public.professional_areas
  for each row execute function public.areas_keep_one();

-- Portfolio (réalisations)
create table if not exists public.portfolio_items (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  storage_path text not null,
  caption text,
  created_at timestamptz not null default now()
);
create index if not exists portfolio_items_user_id_idx on public.portfolio_items (user_id);

create or replace function public.portfolio_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if (select count(*) from portfolio_items where user_id = new.user_id) >= 20 then
      raise exception 'maximum 20 photos';
    end if;
  else
    new.user_id := old.user_id;
    new.storage_path := old.storage_path;
  end if;
  return new;
end $$;
drop trigger if exists portfolio_guard_trg on public.portfolio_items;
create trigger portfolio_guard_trg before insert or update on public.portfolio_items
  for each row execute function public.portfolio_guard();

alter table public.portfolio_items enable row level security;
drop policy if exists "portfolio: lecture par le propriétaire" on public.portfolio_items;
create policy "portfolio: lecture par le propriétaire" on public.portfolio_items
  for select to authenticated using (auth.uid() = user_id);
drop policy if exists "portfolio: ajout" on public.portfolio_items;
create policy "portfolio: ajout" on public.portfolio_items
  for insert to authenticated with check (auth.uid() = user_id and public.pro_is_approved(user_id));
drop policy if exists "portfolio: modification" on public.portfolio_items;
create policy "portfolio: modification" on public.portfolio_items
  for update to authenticated using (auth.uid() = user_id and public.pro_is_approved(user_id))
  with check (auth.uid() = user_id);
drop policy if exists "portfolio: suppression" on public.portfolio_items;
create policy "portfolio: suppression" on public.portfolio_items
  for delete to authenticated using (auth.uid() = user_id and public.pro_is_approved(user_id));

-- Photos PUBLIQUES (réalisations et photo de profil) : 5 Mo max, JPG / PNG / WEBP
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('pro-portfolio', 'pro-portfolio', true, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "photos pro: envoi par le propriétaire approuvé" on storage.objects;
create policy "photos pro: envoi par le propriétaire approuvé" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'pro-portfolio' and (storage.foldername(name))[1] = auth.uid()::text
              and public.pro_is_approved(auth.uid()));
drop policy if exists "photos pro: suppression par le propriétaire" on storage.objects;
create policy "photos pro: suppression par le propriétaire" on storage.objects
  for delete to authenticated
  using (bucket_id = 'pro-portfolio' and (storage.foldername(name))[1] = auth.uid()::text);
