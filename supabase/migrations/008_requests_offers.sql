-- M05 : demandes de devis, devis (offres), photos jointes, historique des statuts.
-- À exécuter dans Supabase > SQL Editor (après 001 à 007). Peut être exécuté plusieurs fois.
-- Toutes les écritures passent par des fonctions du serveur : l'application ne peut pas tricher sur les statuts.

create sequence if not exists public.request_number_seq;

create table if not exists public.requests (
  id uuid primary key default gen_random_uuid(),
  number text not null unique default ('D-' || lpad(nextval('public.request_number_seq')::text, 6, '0')),
  client_id uuid not null references public.profiles(id) on delete cascade,
  mode text not null default 'quote' check (mode in ('quote', 'direct')),
  category_id uuid not null references public.categories(id),
  subcategory_id uuid references public.subcategories(id),
  service_type text,
  description text not null check (char_length(trim(description)) between 10 and 2000),
  urgency text not null default 'flexible' check (urgency in ('flexible', 'soon', 'urgent')),
  governorate_id smallint not null references public.governorates(id),
  delegation_id integer not null,
  locality text not null default '',
  preferred_date date,
  preferred_slot text check (preferred_slot is null or preferred_slot in ('morning', 'afternoon', 'evening')),
  status text not null default 'submitted'
    check (status in ('draft', 'submitted', 'matching', 'offers_received', 'accepted', 'declined', 'cancelled', 'expired')),
  expires_at timestamptz not null default (now() + interval '14 days'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  foreign key (delegation_id, governorate_id) references public.delegations(id, governorate_id)
);
create index if not exists requests_client_idx on public.requests (client_id);

-- Adresse précise : visible seulement par le client et par le professionnel dont le devis est accepté
create table if not exists public.request_private (
  request_id uuid primary key references public.requests(id) on delete cascade,
  street text not null,
  complement text,
  instructions text
);

create table if not exists public.request_assignments (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.requests(id) on delete cascade,
  professional_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'offered', 'declined', 'accepted', 'closed')),
  decline_reason text,
  created_at timestamptz not null default now(),
  unique (request_id, professional_id)
);
create index if not exists assignments_pro_idx on public.request_assignments (professional_id);

create table if not exists public.request_attachments (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.requests(id) on delete cascade,
  storage_path text not null,
  file_name text,
  mime_type text,
  size_bytes integer,
  created_at timestamptz not null default now()
);
create index if not exists attachments_request_idx on public.request_attachments (request_id);

create table if not exists public.offers (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.requests(id) on delete cascade,
  professional_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  total_price numeric(10, 3) not null check (total_price > 0),
  delay_days integer check (delay_days is null or delay_days between 0 and 365),
  message text check (message is null or char_length(message) <= 1000),
  conditions text check (conditions is null or char_length(conditions) <= 1000),
  valid_until timestamptz not null,
  status text not null default 'sent' check (status in ('sent', 'accepted', 'declined', 'expired')),
  created_at timestamptz not null default now(),
  unique (request_id, professional_id)
);

create table if not exists public.offer_items (
  id uuid primary key default gen_random_uuid(),
  offer_id uuid not null references public.offers(id) on delete cascade,
  label text not null check (char_length(trim(label)) between 1 and 200),
  amount numeric(10, 3) check (amount is null or amount >= 0),
  sort_order integer not null default 0
);
create index if not exists offer_items_offer_idx on public.offer_items (offer_id);

create table if not exists public.request_status_history (
  id bigint generated always as identity primary key,
  request_id uuid not null references public.requests(id) on delete cascade,
  from_status text,
  to_status text not null,
  changed_by uuid,
  changed_at timestamptz not null default now()
);

create or replace function public.requests_before_update() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists requests_before_update_trg on public.requests;
create trigger requests_before_update_trg before update on public.requests
  for each row execute function public.requests_before_update();

create or replace function public.requests_log() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    insert into request_status_history (request_id, to_status, changed_by) values (new.id, new.status, auth.uid());
  elsif new.status is distinct from old.status then
    insert into request_status_history (request_id, from_status, to_status, changed_by)
    values (new.id, old.status, new.status, auth.uid());
  end if;
  return new;
end $$;
drop trigger if exists requests_log_trg on public.requests;
create trigger requests_log_trg after insert or update on public.requests
  for each row execute function public.requests_log();

-- Fonctions d'aide (évitent les boucles entre politiques RLS)
create or replace function public.is_client(uid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = uid and role = 'client' and is_active)
$$;
create or replace function public.req_is_client(rid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from requests where id = rid and client_id = auth.uid())
$$;
create or replace function public.req_is_pro(rid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from request_assignments where request_id = rid and professional_id = auth.uid())
$$;
create or replace function public.req_pro_accepted(rid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from offers where request_id = rid and professional_id = auth.uid() and status = 'accepted')
$$;
create or replace function public.offer_visible(oid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from offers o where o.id = oid
                  and (o.professional_id = auth.uid()
                       or exists (select 1 from requests r where r.id = o.request_id and r.client_id = auth.uid())))
$$;

-- Sécurité (RLS) : lecture seule depuis l'application, écriture uniquement par les fonctions ci-dessous
alter table public.requests enable row level security;
alter table public.request_private enable row level security;
alter table public.request_assignments enable row level security;
alter table public.request_attachments enable row level security;
alter table public.offers enable row level security;
alter table public.offer_items enable row level security;
alter table public.request_status_history enable row level security;

drop policy if exists "demandes: lecture" on public.requests;
create policy "demandes: lecture" on public.requests
  for select to authenticated using (client_id = auth.uid() or public.req_is_pro(id));
drop policy if exists "adresse précise: lecture" on public.request_private;
create policy "adresse précise: lecture" on public.request_private
  for select to authenticated using (public.req_is_client(request_id) or public.req_pro_accepted(request_id));
drop policy if exists "destinataires: lecture" on public.request_assignments;
create policy "destinataires: lecture" on public.request_assignments
  for select to authenticated using (professional_id = auth.uid() or public.req_is_client(request_id));
drop policy if exists "pièces jointes: lecture" on public.request_attachments;
create policy "pièces jointes: lecture" on public.request_attachments
  for select to authenticated using (public.req_is_client(request_id) or public.req_is_pro(request_id));
drop policy if exists "devis: lecture" on public.offers;
create policy "devis: lecture" on public.offers
  for select to authenticated using (professional_id = auth.uid() or public.req_is_client(request_id));
drop policy if exists "lignes de devis: lecture" on public.offer_items;
create policy "lignes de devis: lecture" on public.offer_items
  for select to authenticated using (public.offer_visible(offer_id));
drop policy if exists "historique demande: lecture" on public.request_status_history;
create policy "historique demande: lecture" on public.request_status_history
  for select to authenticated using (public.req_is_client(request_id));

-- Photos jointes : stockage PRIVÉ (5 Mo, JPG / PNG / WEBP)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('request-files', 'request-files', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "photos demande: envoi par le client" on storage.objects;
create policy "photos demande: envoi par le client" on storage.objects
  for insert to authenticated
  with check (bucket_id = 'request-files' and (storage.foldername(name))[1] = auth.uid()::text
              and public.is_client(auth.uid()));
drop policy if exists "photos demande: lecture client et pros destinataires" on storage.objects;
create policy "photos demande: lecture client et pros destinataires" on storage.objects
  for select to authenticated
  using (bucket_id = 'request-files'
         and ((storage.foldername(name))[1] = auth.uid()::text
              or exists (select 1 from public.request_attachments ra
                          where ra.storage_path = name and public.req_is_pro(ra.request_id))));
drop policy if exists "photos demande: suppression par le client" on storage.objects;
create policy "photos demande: suppression par le client" on storage.objects
  for delete to authenticated
  using (bucket_id = 'request-files' and (storage.foldername(name))[1] = auth.uid()::text);

-- 1) Le client crée une demande de devis (1 à 5 professionnels)
create or replace function public.create_quote_request(
  p_category uuid, p_subcategory uuid, p_service_type text, p_description text, p_urgency text,
  p_governorate smallint, p_delegation integer, p_locality text,
  p_street text, p_complement text, p_instructions text,
  p_date date, p_slot text, p_pro_ids uuid[], p_attachments jsonb
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  rid uuid;
  pid uuid;
  a jsonb;
  ids uuid[];
  n integer;
begin
  if uid is null or not public.is_client(uid) then raise exception 'Réservé aux clients.'; end if;
  if (select count(*) from requests where client_id = uid and created_at > now() - interval '24 hours') >= 10 then
    raise exception 'Trop de demandes aujourd''hui. Réessayez demain.';
  end if;
  select array_agg(distinct x) into ids from unnest(p_pro_ids) x;
  n := coalesce(array_length(ids, 1), 0);
  if n < 1 or n > 5 then raise exception 'Choisissez entre 1 et 5 professionnels.'; end if;
  foreach pid in array ids loop
    if not public.pro_is_approved(pid)
       or not exists (select 1 from professional_categories where user_id = pid and category_id = p_category) then
      raise exception 'Un professionnel n''est plus disponible pour cette catégorie.';
    end if;
  end loop;
  if p_subcategory is not null
     and not exists (select 1 from subcategories where id = p_subcategory and category_id = p_category) then
    raise exception 'Sous-catégorie incorrecte.';
  end if;
  if char_length(trim(coalesce(p_street, ''))) < 2 then raise exception 'Adresse incomplète.'; end if;
  if jsonb_array_length(coalesce(p_attachments, '[]'::jsonb)) > 5 then raise exception 'Maximum 5 photos.'; end if;

  insert into requests (client_id, category_id, subcategory_id, service_type, description, urgency,
                        governorate_id, delegation_id, locality, preferred_date, preferred_slot)
  values (uid, p_category, p_subcategory, nullif(trim(p_service_type), ''), trim(p_description), p_urgency,
          p_governorate, p_delegation, coalesce(trim(p_locality), ''), p_date, p_slot)
  returning id into rid;

  insert into request_private (request_id, street, complement, instructions)
  values (rid, trim(p_street), nullif(trim(p_complement), ''), nullif(trim(p_instructions), ''));

  insert into request_assignments (request_id, professional_id) select rid, x from unnest(ids) x;

  for a in select value from jsonb_array_elements(coalesce(p_attachments, '[]'::jsonb)) loop
    if (a->>'path') not like uid::text || '/%' then raise exception 'Fichier invalide.'; end if;
    insert into request_attachments (request_id, storage_path, file_name, mime_type, size_bytes)
    values (rid, a->>'path', a->>'name', a->>'mime', nullif(a->>'size', '')::integer);
  end loop;
  return rid;
end $$;

-- 2) Le professionnel envoie un devis (le total est calculé par le serveur)
create or replace function public.submit_offer(
  p_request_id uuid, p_items jsonb, p_delay_days integer, p_valid_days integer, p_message text, p_conditions text
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  r requests%rowtype;
  oid uuid;
  it jsonb;
  total numeric(10, 3) := 0;
  cnt integer;
  i integer := 0;
begin
  if uid is null or not public.pro_is_approved(uid) then raise exception 'Réservé aux professionnels approuvés.'; end if;
  select * into r from requests where id = p_request_id for update;
  if not found
     or not exists (select 1 from request_assignments
                     where request_id = p_request_id and professional_id = uid and status = 'pending') then
    raise exception 'Demande indisponible.';
  end if;
  if r.status not in ('submitted', 'offers_received') or r.expires_at < now() then
    raise exception 'Cette demande est clôturée.';
  end if;
  cnt := jsonb_array_length(coalesce(p_items, '[]'::jsonb));
  if cnt < 1 or cnt > 10 then raise exception 'Ajoutez entre 1 et 10 lignes.'; end if;
  for it in select value from jsonb_array_elements(p_items) loop
    total := total + coalesce(nullif(it->>'amount', '')::numeric, 0);
  end loop;
  if total <= 0 then raise exception 'Le total doit être supérieur à 0.'; end if;

  insert into offers (request_id, professional_id, total_price, delay_days, message, conditions, valid_until)
  values (p_request_id, uid, total, p_delay_days, nullif(trim(p_message), ''), nullif(trim(p_conditions), ''),
          now() + make_interval(days => greatest(1, least(coalesce(p_valid_days, 7), 30))))
  returning id into oid;

  for it in select value from jsonb_array_elements(p_items) loop
    i := i + 1;
    insert into offer_items (offer_id, label, amount, sort_order)
    values (oid, it->>'label', nullif(it->>'amount', '')::numeric, i);
  end loop;

  update request_assignments set status = 'offered' where request_id = p_request_id and professional_id = uid;
  update requests set status = 'offers_received' where id = p_request_id and status = 'submitted';
  return oid;
end $$;

-- 3) Le professionnel refuse une demande
create or replace function public.decline_request(p_request_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  update request_assignments
     set status = 'declined', decline_reason = left(nullif(trim(p_reason), ''), 500)
   where request_id = p_request_id and professional_id = uid and status = 'pending';
  if not found then raise exception 'Demande indisponible.'; end if;
  if not exists (select 1 from request_assignments where request_id = p_request_id and status <> 'declined') then
    update requests set status = 'declined' where id = p_request_id and status = 'submitted';
  end if;
end $$;

-- 4) Le client accepte un devis : une seule acceptation possible (verrou sur la demande)
create or replace function public.accept_offer(p_offer_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  o offers%rowtype;
  r requests%rowtype;
begin
  select * into o from offers where id = p_offer_id;
  if not found then raise exception 'Devis introuvable.'; end if;
  select * into r from requests where id = o.request_id for update;
  if r.client_id <> uid then raise exception 'Accès refusé.'; end if;
  select * into o from offers where id = p_offer_id for update;
  if r.status not in ('submitted', 'offers_received') then raise exception 'Cette demande est déjà clôturée.'; end if;
  if o.status <> 'sent' or o.valid_until < now() then raise exception 'Ce devis n''est plus valable.'; end if;
  update offers set status = 'accepted' where id = o.id;
  update offers set status = 'declined' where request_id = r.id and id <> o.id and status = 'sent';
  update request_assignments
     set status = case when professional_id = o.professional_id then 'accepted' else 'closed' end
   where request_id = r.id and status in ('pending', 'offered');
  update requests set status = 'accepted' where id = r.id;
end $$;

-- 5) Le client refuse un devis
create or replace function public.decline_offer(p_offer_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update offers set status = 'declined'
   where id = p_offer_id and status = 'sent' and public.req_is_client(request_id);
  if not found then raise exception 'Devis indisponible.'; end if;
end $$;

-- 6) Le client annule sa demande
create or replace function public.cancel_request(p_request_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  update requests set status = 'cancelled'
   where id = p_request_id and client_id = auth.uid() and status in ('submitted', 'offers_received');
  if not found then raise exception 'Cette demande ne peut plus être annulée.'; end if;
  update request_assignments set status = 'closed' where request_id = p_request_id and status in ('pending', 'offered');
  update offers set status = 'declined' where request_id = p_request_id and status = 'sent';
end $$;

-- 7) Expiration automatique (appelée à l'ouverture des listes)
create or replace function public.expire_requests() returns void
language plpgsql security definer set search_path = public as $$
begin
  update offers set status = 'expired' where status = 'sent' and valid_until < now();
  update requests set status = 'expired'
   where status in ('submitted', 'offers_received') and expires_at < now();
  update request_assignments set status = 'closed'
   where status in ('pending', 'offered')
     and request_id in (select id from requests where status = 'expired');
end $$;

revoke execute on function public.create_quote_request(uuid, uuid, text, text, text, smallint, integer, text, text, text, text, date, text, uuid[], jsonb) from public, anon;
revoke execute on function public.submit_offer(uuid, jsonb, integer, integer, text, text) from public, anon;
revoke execute on function public.decline_request(uuid, text) from public, anon;
revoke execute on function public.accept_offer(uuid) from public, anon;
revoke execute on function public.decline_offer(uuid) from public, anon;
revoke execute on function public.cancel_request(uuid) from public, anon;
revoke execute on function public.expire_requests() from public, anon;
grant execute on function public.create_quote_request(uuid, uuid, text, text, text, smallint, integer, text, text, text, text, date, text, uuid[], jsonb) to authenticated;
grant execute on function public.submit_offer(uuid, jsonb, integer, integer, text, text) to authenticated;
grant execute on function public.decline_request(uuid, text) to authenticated;
grant execute on function public.accept_offer(uuid) to authenticated;
grant execute on function public.decline_offer(uuid) to authenticated;
grant execute on function public.cancel_request(uuid) to authenticated;
grant execute on function public.expire_requests() to authenticated;
