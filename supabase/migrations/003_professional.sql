-- M10a : dossier professionnel, documents privés, validation et journal des statuts.
-- À exécuter dans Supabase > SQL Editor (après 001 et 002).

create type public.pro_status as enum
  ('draft', 'pending', 'correction_requested', 'approved', 'rejected', 'suspended');

-- Types de documents (configurables ; CIN recto/verso obligatoires par défaut)
create table public.document_types (
  code text primary key,
  name_fr text not null,
  name_ar text not null,
  required_by_default boolean not null default false,
  sort_order integer not null default 0
);
insert into public.document_types (code, name_fr, name_ar, required_by_default, sort_order) values
  ('cin_front', 'CIN (recto)', 'بطاقة التعريف الوطنية (الوجه)', true, 1),
  ('cin_back', 'CIN (verso)', 'بطاقة التعريف الوطنية (الظهر)', true, 2),
  ('diploma', 'Diplôme ou attestation', 'شهادة أو دبلوم', false, 3),
  ('business_license', 'Patente ou justificatif d''activité', 'ترخيص أو وثيقة النشاط', false, 4),
  ('pro_card', 'Carte professionnelle', 'بطاقة مهنية', false, 5);

-- Documents exigés en plus, par catégorie (rempli par l'administration)
create table public.category_document_requirements (
  category_id uuid not null references public.categories(id) on delete cascade,
  document_code text not null references public.document_types(code) on delete cascade,
  primary key (category_id, document_code)
);

create table public.professional_profiles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  activity_type text not null default 'independent' check (activity_type in ('independent', 'company')),
  business_name text,
  manager_name text,
  phone text check (phone is null or phone ~ '^\+216[2-579][0-9]{7}$'),
  email text,
  description text,
  governorate_id smallint references public.governorates(id),
  delegation_id integer,
  address_text text,
  status public.pro_status not null default 'draft',
  review_note text,
  submitted_at timestamptz,
  reviewed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (delegation_id, governorate_id) references public.delegations(id, governorate_id)
);

create table public.professional_categories (
  user_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  category_id uuid not null references public.categories(id) on delete cascade,
  primary key (user_id, category_id)
);

create table public.professional_areas (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  governorate_id smallint not null references public.governorates(id),
  delegation_id integer,
  foreign key (delegation_id, governorate_id) references public.delegations(id, governorate_id),
  unique nulls not distinct (user_id, governorate_id, delegation_id)
);

create table public.professional_documents (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  type_code text not null references public.document_types(code),
  storage_path text not null,
  file_name text,
  mime_type text,
  size_bytes integer,
  status text not null default 'uploaded' check (status in ('uploaded', 'accepted', 'rejected')),
  review_note text,
  uploaded_at timestamptz not null default now(),
  unique (user_id, type_code)
);

-- Journal : chaque changement de statut est enregistré
create table public.pro_status_history (
  id bigint generated always as identity primary key,
  user_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  from_status text,
  to_status text not null,
  note text,
  changed_by uuid,
  changed_at timestamptz not null default now()
);

-- Le dossier n'est modifiable qu'en brouillon ou en correction
create function public.pro_is_editable(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from professional_profiles
                  where user_id = uid and status in ('draft', 'correction_requested'))
$$;

-- Liste de ce qui manque encore (fonction interne)
create function public.pro_missing_items(uid uuid) returns text[]
language plpgsql stable security definer set search_path = public as $$
declare
  p professional_profiles;
  m text[] := '{}';
  d record;
begin
  select * into p from professional_profiles where user_id = uid;
  if not found then return array['profile']; end if;
  if coalesce(trim(p.business_name), '') = '' then m := m || 'business_name'::text; end if;
  if coalesce(trim(p.manager_name), '') = '' then m := m || 'manager_name'::text; end if;
  if p.phone is null then m := m || 'phone'::text; end if;
  if coalesce(trim(p.email), '') = '' then m := m || 'email'::text; end if;
  if coalesce(trim(p.description), '') = '' then m := m || 'description'::text; end if;
  if p.governorate_id is null or p.delegation_id is null or coalesce(trim(p.address_text), '') = '' then
    m := m || 'address'::text;
  end if;
  if not exists (select 1 from professional_categories where user_id = uid) then m := m || 'categories'::text; end if;
  if not exists (select 1 from professional_areas where user_id = uid) then m := m || 'areas'::text; end if;
  for d in
    select dt.code from document_types dt
     where dt.required_by_default
        or exists (select 1 from category_document_requirements r
                     join professional_categories pc on pc.category_id = r.category_id and pc.user_id = uid
                    where r.document_code = dt.code)
  loop
    if not exists (select 1 from professional_documents x
                    where x.user_id = uid and x.type_code = d.code and x.status <> 'rejected') then
      m := m || ('doc:' || d.code);
    end if;
  end loop;
  return m;
end $$;

-- Version appelable par l'application : uniquement pour son propre dossier
create function public.my_pro_missing_items() returns text[]
language sql stable security definer set search_path = public as $$
  select public.pro_missing_items(auth.uid())
$$;
revoke execute on function public.pro_missing_items(uuid) from public, anon, authenticated;
revoke execute on function public.my_pro_missing_items() from public, anon;
grant execute on function public.my_pro_missing_items() to authenticated;

-- Règles de statut gérées par le serveur
create function public.pro_guard() returns trigger
language plpgsql security definer set search_path = public as $$
declare missing text[];
begin
  if auth.uid() is not null then  -- appel depuis l'application (pas depuis le tableau de bord Supabase)
    if old.status not in ('draft', 'correction_requested') then
      raise exception 'dossier verrouillé';
    end if;
    if new.status not in (old.status, 'pending') then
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
create trigger pro_guard_trg before update on public.professional_profiles
  for each row execute function public.pro_guard();

create function public.pro_log_status() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status is distinct from old.status then
    insert into pro_status_history (user_id, from_status, to_status, note, changed_by)
    values (new.user_id, old.status::text, new.status::text, new.review_note, auth.uid());
  end if;
  return new;
end $$;
create trigger pro_log_status_trg after update on public.professional_profiles
  for each row execute function public.pro_log_status();

-- Un professionnel ne peut pas accepter lui-même ses documents
create function public.doc_guard() returns trigger
language plpgsql as $$
begin
  if auth.uid() is not null then
    if tg_op = 'UPDATE' and new.storage_path = old.storage_path then
      new.status := old.status;
      new.review_note := old.review_note;
    else
      new.status := 'uploaded';
      new.review_note := null;
      new.uploaded_at := now();
    end if;
  end if;
  return new;
end $$;
create trigger doc_guard_trg before insert or update on public.professional_documents
  for each row execute function public.doc_guard();

-- Sécurité (RLS)
alter table public.document_types enable row level security;
alter table public.category_document_requirements enable row level security;
alter table public.professional_profiles enable row level security;
alter table public.professional_categories enable row level security;
alter table public.professional_areas enable row level security;
alter table public.professional_documents enable row level security;
alter table public.pro_status_history enable row level security;

create policy "types de documents: lecture" on public.document_types for select to authenticated using (true);
create policy "exigences: lecture" on public.category_document_requirements for select to authenticated using (true);

create policy "pro: lecture du propre dossier" on public.professional_profiles
  for select to authenticated using (auth.uid() = user_id);
create policy "pro: création du propre dossier" on public.professional_profiles
  for insert to authenticated
  with check (auth.uid() = user_id and status = 'draft'
              and exists (select 1 from public.profiles where id = auth.uid() and role = 'professional'));
create policy "pro: modification du propre dossier" on public.professional_profiles
  for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

create policy "pro catégories: lecture" on public.professional_categories
  for select to authenticated using (auth.uid() = user_id);
create policy "pro catégories: ajout" on public.professional_categories
  for insert to authenticated with check (auth.uid() = user_id and public.pro_is_editable(user_id));
create policy "pro catégories: suppression" on public.professional_categories
  for delete to authenticated using (auth.uid() = user_id and public.pro_is_editable(user_id));

create policy "pro zones: lecture" on public.professional_areas
  for select to authenticated using (auth.uid() = user_id);
create policy "pro zones: ajout" on public.professional_areas
  for insert to authenticated with check (auth.uid() = user_id and public.pro_is_editable(user_id));
create policy "pro zones: suppression" on public.professional_areas
  for delete to authenticated using (auth.uid() = user_id and public.pro_is_editable(user_id));

create policy "pro documents: lecture" on public.professional_documents
  for select to authenticated using (auth.uid() = user_id);
create policy "pro documents: ajout" on public.professional_documents
  for insert to authenticated with check (auth.uid() = user_id and public.pro_is_editable(user_id));
create policy "pro documents: remplacement" on public.professional_documents
  for update to authenticated using (auth.uid() = user_id and public.pro_is_editable(user_id))
  with check (auth.uid() = user_id);
create policy "pro documents: suppression" on public.professional_documents
  for delete to authenticated using (auth.uid() = user_id and public.pro_is_editable(user_id));

create policy "pro journal: lecture" on public.pro_status_history
  for select to authenticated using (auth.uid() = user_id);

-- Stockage PRIVÉ des documents (10 Mo max, JPG / PNG / PDF)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('pro-documents', 'pro-documents', false, 10485760, array['image/jpeg', 'image/png', 'application/pdf'])
on conflict (id) do nothing;

create policy "docs pro: lecture par le propriétaire" on storage.objects
  for select to authenticated
  using (bucket_id = 'pro-documents' and (storage.foldername(name))[1] = auth.uid()::text);
create policy "docs pro: envoi par le propriétaire" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'pro-documents' and (storage.foldername(name))[1] = auth.uid()::text
              and public.pro_is_editable(auth.uid()));
create policy "docs pro: suppression par le propriétaire" on storage.objects
  for delete to authenticated
  using (bucket_id = 'pro-documents' and (storage.foldername(name))[1] = auth.uid()::text
         and public.pro_is_editable(auth.uid()));
