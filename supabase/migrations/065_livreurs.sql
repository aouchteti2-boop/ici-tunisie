-- 065 — Livreurs (rôle « driver »)
-- Un livreur s'inscrit, remplit sa fiche (véhicule, zone, prix de base, pièces), l'admin la valide.
-- Clients et commerçants le trouvent dans leur zone (en ligne d'abord), l'appellent / WhatsApp,
-- ou lui envoient une demande de course (directe, ou à tous les livreurs en ligne de la zone).
-- Le livreur accepte → récupéré → livré ; le demandeur peut noter le livreur.

-- ---------------------------------------------------------------- Inscription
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
  elsif new.raw_user_meta_data->>'role' = 'driver' then
    r := 'driver';
  end if;
  insert into public.profiles
    (id, role, first_name, last_name, phone, language, terms_accepted_at, terms_version)
  values (
    new.id, r,
    new.raw_user_meta_data->>'first_name',
    new.raw_user_meta_data->>'last_name',
    case when ph ~ '^\+216[2-579][0-9]{7}$' then ph else null end,
    case when lg in ('ar', 'fr', 'en') then lg else 'fr' end,
    case when new.raw_user_meta_data->>'terms_accepted' = 'true'
           and accepted_version = '2026-11-v1' then now() end,
    case when new.raw_user_meta_data->>'terms_accepted' = 'true'
           and accepted_version = '2026-11-v1' then accepted_version end
  );
  if r = 'driver' then
    insert into public.driver_profiles (user_id) values (new.id) on conflict do nothing;
  end if;
  return new;
end $$;

-- ---------------------------------------------------------------- Tables
create table if not exists public.driver_profiles (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  vehicle text not null default 'moto' check (vehicle in ('moto', 'voiture', 'velo', 'pied', 'camionnette')),
  governorate_id smallint references public.governorates(id),
  delegation_id integer references public.delegations(id),
  base_price numeric(8,3) check (base_price is null or (base_price >= 0 and base_price <= 500)),
  bio text check (bio is null or length(bio) <= 400),
  is_online boolean not null default false,
  online_at timestamptz,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'suspended')),
  review_note text,
  cin_path text,
  license_path text,
  rating_sum integer not null default 0,
  rating_count integer not null default 0,
  done_count integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists driver_profiles_zone_idx on public.driver_profiles (governorate_id, delegation_id) where status = 'approved';

create table if not exists public.delivery_jobs (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  requester_kind text not null default 'client' check (requester_kind in ('client', 'commerce')),
  commerce_order_id uuid references public.commerce_orders(id) on delete set null,
  driver_id uuid references public.profiles(id) on delete set null,
  direct boolean not null default false,
  governorate_id smallint references public.governorates(id),
  delegation_id integer references public.delegations(id),
  pickup_address text not null check (length(pickup_address) between 3 and 300),
  dropoff_address text not null check (length(dropoff_address) between 3 and 300),
  pickup_lat double precision, pickup_lng double precision,
  dropoff_lat double precision, dropoff_lng double precision,
  details text check (details is null or length(details) <= 600),
  contact_phone text,
  price_offer numeric(8,3) check (price_offer is null or (price_offer >= 0 and price_offer <= 1000)),
  status text not null default 'pending'
    check (status in ('pending', 'accepted', 'picked_up', 'delivered', 'cancelled', 'declined')),
  cancel_reason text,
  cancelled_by uuid,
  expires_at timestamptz not null default now() + interval '45 minutes',
  accepted_at timestamptz, picked_at timestamptz, delivered_at timestamptz, cancelled_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists delivery_jobs_requester_idx on public.delivery_jobs (requester_id, created_at desc);
create index if not exists delivery_jobs_driver_idx on public.delivery_jobs (driver_id, created_at desc);
create index if not exists delivery_jobs_open_idx on public.delivery_jobs (governorate_id, created_at desc) where status = 'pending';
create index if not exists delivery_jobs_order_idx on public.delivery_jobs (commerce_order_id);

create table if not exists public.delivery_job_declines (
  job_id uuid not null references public.delivery_jobs(id) on delete cascade,
  driver_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (job_id, driver_id)
);
create index if not exists delivery_job_declines_driver_idx on public.delivery_job_declines (driver_id);

create table if not exists public.driver_reviews (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null unique references public.delivery_jobs(id) on delete cascade,
  driver_id uuid not null references public.profiles(id) on delete cascade,
  author_id uuid not null references public.profiles(id) on delete cascade,
  rating smallint not null check (rating between 1 and 5),
  comment text check (comment is null or length(comment) <= 500),
  created_at timestamptz not null default now()
);
create index if not exists driver_reviews_driver_idx on public.driver_reviews (driver_id, created_at desc);
create index if not exists driver_reviews_author_idx on public.driver_reviews (author_id);

alter table public.driver_profiles enable row level security;
alter table public.delivery_jobs enable row level security;
alter table public.delivery_job_declines enable row level security;
alter table public.driver_reviews enable row level security;

drop policy if exists "livreur: sa fiche" on public.driver_profiles;
create policy "livreur: sa fiche" on public.driver_profiles for select to authenticated
  using (user_id = (select auth.uid()));
drop policy if exists "courses: demandeur ou livreur" on public.delivery_jobs;
create policy "courses: demandeur ou livreur" on public.delivery_jobs for select to authenticated
  using (requester_id = (select auth.uid()) or driver_id = (select auth.uid()));
-- Toutes les écritures passent par les fonctions ci-dessous.

-- ---------------------------------------------------------------- Pièces (CIN, permis)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('driver-documents', 'driver-documents', false, 10485760, array['image/jpeg', 'image/png', 'application/pdf'])
on conflict (id) do nothing;

drop policy if exists "docs livreur: lecture" on storage.objects;
create policy "docs livreur: lecture" on storage.objects for select to authenticated
  using (bucket_id = 'driver-documents'
         and ((storage.foldername(name))[1] = (select auth.uid())::text or public.admin_can('pros_read')));
drop policy if exists "docs livreur: envoi" on storage.objects;
create policy "docs livreur: envoi" on storage.objects for insert to authenticated
  with check (bucket_id = 'driver-documents' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "docs livreur: remplacement" on storage.objects;
create policy "docs livreur: remplacement" on storage.objects for update to authenticated
  using (bucket_id = 'driver-documents' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "docs livreur: suppression" on storage.objects;
create policy "docs livreur: suppression" on storage.objects for delete to authenticated
  using (bucket_id = 'driver-documents' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ---------------------------------------------------------------- Outils
create or replace function public.driver_in_zone(p_driver uuid, p_gov smallint, p_deleg integer)
returns boolean language sql stable security definer set search_path = public as $$
  select p_gov is null or exists (
    select 1 from driver_profiles d
     where d.user_id = p_driver and d.governorate_id = p_gov
       and (p_deleg is null or d.delegation_id is null or d.delegation_id = p_deleg))
$$;

create or replace function public.is_blocked_pair(p_a uuid, p_b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from user_blocks
                  where (blocker_id = p_a and blocked_id = p_b) or (blocker_id = p_b and blocked_id = p_a))
$$;

-- Fiche publique d'un livreur (jsonb)
create or replace function public.driver_card(p_driver uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'user_id', d.user_id,
    'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(left(p.last_name, 1) || '.', '')),
    'avatar_path', p.avatar_path,
    'phone', p.phone,
    'vehicle', d.vehicle,
    'governorate_id', d.governorate_id,
    'delegation_id', d.delegation_id,
    'governorate', g.name_fr, 'governorate_ar', g.name_ar,
    'delegation', dl.name_fr, 'delegation_ar', dl.name_ar,
    'base_price', d.base_price,
    'bio', d.bio,
    'is_online', d.is_online,
    'rating', case when d.rating_count > 0 then round(d.rating_sum::numeric / d.rating_count, 1) end,
    'rating_count', d.rating_count,
    'done_count', d.done_count,
    'verified', d.status = 'approved',
    'since', d.created_at)
  from driver_profiles d
  join profiles p on p.id = d.user_id
  left join governorates g on g.id = d.governorate_id
  left join delegations dl on dl.id = d.delegation_id
  where d.user_id = p_driver
$$;

-- ---------------------------------------------------------------- Côté livreur : sa fiche
create or replace function public.my_driver_profile()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  return (select public.driver_card(me) || jsonb_build_object(
            'status', d.status, 'review_note', d.review_note,
            'cin_path', d.cin_path, 'license_path', d.license_path)
            from driver_profiles d where d.user_id = me);
end $$;

create or replace function public.driver_save_profile(
  p_vehicle text, p_gov smallint, p_deleg integer, p_price numeric, p_bio text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or (select role from profiles where id = me) <> 'driver' then
    raise exception 'Réservé aux livreurs.';
  end if;
  if p_vehicle not in ('moto', 'voiture', 'velo', 'pied', 'camionnette') then raise exception 'Véhicule invalide.'; end if;
  if p_gov is null then raise exception 'Choisissez votre zone.'; end if;
  if p_deleg is not null and not exists (select 1 from delegations where id = p_deleg and governorate_id = p_gov) then
    raise exception 'Délégation invalide.';
  end if;
  insert into driver_profiles (user_id, vehicle, governorate_id, delegation_id, base_price, bio)
  values (me, p_vehicle, p_gov, p_deleg, p_price, nullif(btrim(coalesce(p_bio, '')), ''))
  on conflict (user_id) do update
     set vehicle = excluded.vehicle, governorate_id = excluded.governorate_id,
         delegation_id = excluded.delegation_id, base_price = excluded.base_price, bio = excluded.bio,
         -- dossier refusé puis corrigé : il repart en vérification
         status = case when driver_profiles.status = 'rejected' then 'pending' else driver_profiles.status end,
         updated_at = now();
end $$;

create or replace function public.driver_set_documents(p_cin text, p_license text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or not exists (select 1 from driver_profiles where user_id = me) then
    raise exception 'Réservé aux livreurs.';
  end if;
  if (p_cin is not null and split_part(p_cin, '/', 1) <> me::text)
     or (p_license is not null and split_part(p_license, '/', 1) <> me::text) then
    raise exception 'Fichier invalide.';
  end if;
  update driver_profiles
     set cin_path = coalesce(p_cin, cin_path), license_path = coalesce(p_license, license_path),
         status = case when status = 'rejected' then 'pending' else status end,
         updated_at = now()
   where user_id = me;
end $$;

create or replace function public.driver_set_online(p_on boolean)
returns boolean language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); st text;
begin
  select status into st from driver_profiles where user_id = me;
  if st is null then raise exception 'Réservé aux livreurs.'; end if;
  if p_on and st <> 'approved' then raise exception 'Votre dossier doit d''abord être validé.'; end if;
  update driver_profiles set is_online = p_on, online_at = case when p_on then now() else online_at end, updated_at = now()
   where user_id = me;
  return p_on;
end $$;

-- ---------------------------------------------------------------- Côté client / commerçant
create or replace function public.drivers_near(p_gov smallint, p_deleg integer)
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.driver_card(d.user_id)
    from driver_profiles d
    join profiles p on p.id = d.user_id
   where d.status = 'approved' and p.is_active and p.deleted_at is null
     and d.governorate_id is not null
     and (p_gov is null or (d.governorate_id = p_gov
          and (p_deleg is null or d.delegation_id is null or d.delegation_id = p_deleg)))
     and not public.is_blocked_pair(d.user_id, auth.uid())
   order by d.is_online desc, (d.rating_count > 0) desc,
            case when d.rating_count > 0 then d.rating_sum::numeric / d.rating_count end desc nulls last,
            d.done_count desc
   limit 80
$$;

create or replace function public.driver_public(p_driver uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select public.driver_card(p_driver) || jsonb_build_object('reviews', coalesce((
           select jsonb_agg(jsonb_build_object(
                    'rating', r.rating, 'comment', r.comment, 'created_at', r.created_at,
                    'author', coalesce(a.first_name, '')) order by r.created_at desc)
             from (select * from driver_reviews where driver_id = p_driver order by created_at desc limit 20) r
             join profiles a on a.id = r.author_id), '[]'::jsonb))
   where exists (select 1 from driver_profiles where user_id = p_driver and status = 'approved')
$$;

create or replace function public.delivery_create(
  p_driver uuid, p_gov smallint, p_deleg integer,
  p_pickup text, p_dropoff text, p_details text, p_price numeric, p_phone text,
  p_order uuid default null,
  p_pickup_lat double precision default null, p_pickup_lng double precision default null,
  p_drop_lat double precision default null, p_drop_lng double precision default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  my_role public.user_role;
  kind text := 'client';
  jid uuid;
  d record;
  n int := 0;
begin
  select role into my_role from profiles where id = me and is_active and deleted_at is null;
  if me is null or my_role is null then raise exception 'Connexion requise.'; end if;
  if my_role = 'driver' then raise exception 'Un livreur ne peut pas demander de course.'; end if;
  if my_role = 'professional' then kind := 'commerce'; end if;
  if (select count(*) from delivery_jobs where requester_id = me and created_at > now() - interval '1 hour') >= 15 then
    raise exception 'Trop de demandes en une heure. Réessayez plus tard.';
  end if;
  if length(btrim(coalesce(p_pickup, ''))) < 3 or length(btrim(coalesce(p_dropoff, ''))) < 3 then
    raise exception 'Adresses de départ et d''arrivée obligatoires.';
  end if;
  if p_order is not null and not exists (select 1 from commerce_orders where id = p_order and commerce_id = me) then
    raise exception 'Commande introuvable.';
  end if;
  if p_driver is not null then
    if not exists (select 1 from driver_profiles where user_id = p_driver and status = 'approved') then
      raise exception 'Livreur indisponible.';
    end if;
    if public.is_blocked_pair(me, p_driver) then raise exception 'Livreur indisponible.'; end if;
    if p_gov is null then select governorate_id, delegation_id into p_gov, p_deleg from driver_profiles where user_id = p_driver; end if;
  elsif p_gov is null then
    raise exception 'Choisissez la zone.';
  end if;

  insert into delivery_jobs (requester_id, requester_kind, commerce_order_id, driver_id, direct,
                             governorate_id, delegation_id, pickup_address, dropoff_address,
                             pickup_lat, pickup_lng, dropoff_lat, dropoff_lng,
                             details, contact_phone, price_offer)
  values (me, kind, p_order, p_driver, p_driver is not null, p_gov, p_deleg,
          btrim(p_pickup), btrim(p_dropoff), p_pickup_lat, p_pickup_lng, p_drop_lat, p_drop_lng,
          nullif(btrim(coalesce(p_details, '')), ''),
          coalesce(nullif(btrim(coalesce(p_phone, '')), ''), (select phone from profiles where id = me)),
          p_price)
  returning id into jid;

  if p_driver is not null then
    perform public.notify(p_driver, 'delivery_new', jsonb_build_object('job_id', jid, 'direct', true));
  else
    for d in
      select dp.user_id from driver_profiles dp join profiles p on p.id = dp.user_id
       where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null
         and dp.governorate_id = p_gov
         and (p_deleg is null or dp.delegation_id is null or dp.delegation_id = p_deleg)
         and not public.is_blocked_pair(dp.user_id, me)
       order by dp.online_at desc nulls last limit 25
    loop
      perform public.notify(d.user_id, 'delivery_new', jsonb_build_object('job_id', jid, 'direct', false));
      n := n + 1;
    end loop;
  end if;
  return jid;
end $$;

-- ---------------------------------------------------------------- Côté livreur : les courses
create or replace function public.delivery_job_json(j public.delivery_jobs, me uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select to_jsonb(j) - 'cancelled_by'
    || jsonb_build_object(
         'shown_status', case when j.status = 'pending' and j.expires_at < now() then 'expired' else j.status end,
         'mine_as_driver', j.driver_id = me,
         'mine_as_requester', j.requester_id = me,
         'requester_name', btrim(coalesce(rp.first_name, '') || ' ' || coalesce(left(rp.last_name, 1) || '.', '')),
         'shop_name', case when j.requester_kind = 'commerce' then pp.business_name end,
         -- le téléphone du demandeur n'est donné au livreur qu'une fois la course acceptée
         'requester_phone', case when j.requester_id = me or (j.driver_id = me and j.status in ('accepted', 'picked_up', 'delivered'))
                                 then coalesce(j.contact_phone, rp.phone) end,
         'driver', case when j.driver_id is not null then public.driver_card(j.driver_id) end,
         'reviewed', exists (select 1 from driver_reviews r where r.job_id = j.id),
         'order_number', (select o.number from commerce_orders o where o.id = j.commerce_order_id))
    from profiles rp
    left join professional_profiles pp on pp.user_id = rp.id
   where rp.id = j.requester_id
$$;

create or replace function public.driver_open_jobs()
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); dp record;
begin
  select * into dp from driver_profiles where user_id = me;
  if dp is null or dp.status <> 'approved' then return; end if;
  return query
    select public.delivery_job_json(j, me)
      from delivery_jobs j
     where j.status = 'pending' and j.expires_at > now()
       and (j.driver_id = me
            or (j.driver_id is null and j.governorate_id = dp.governorate_id
                and (j.delegation_id is null or dp.delegation_id is null or j.delegation_id = dp.delegation_id)
                and not exists (select 1 from delivery_job_declines x where x.job_id = j.id and x.driver_id = me)))
       and not public.is_blocked_pair(me, j.requester_id)
     order by j.direct desc, j.created_at desc
     limit 50;
end $$;

create or replace function public.my_deliveries()
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.delivery_job_json(j, auth.uid())
    from delivery_jobs j
   where j.requester_id = auth.uid() or j.driver_id = auth.uid()
   order by j.created_at desc
   limit 150
$$;

create or replace function public.delivery_get(p_job uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs; dp record;
begin
  select * into j from delivery_jobs where id = p_job;
  if j.id is null then return null; end if;
  if j.requester_id = me or j.driver_id = me then return public.delivery_job_json(j, me); end if;
  -- livreur de la zone qui regarde une course encore ouverte
  select * into dp from driver_profiles where user_id = me and status = 'approved';
  if dp.user_id is not null and j.status = 'pending' and j.driver_id is null and j.governorate_id = dp.governorate_id then
    return public.delivery_job_json(j, me);
  end if;
  return null;
end $$;

create or replace function public.delivery_respond(p_job uuid, p_accept boolean)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); dp record; j delivery_jobs; nm text; ph text;
begin
  select * into dp from driver_profiles where user_id = me;
  if dp is null or dp.status <> 'approved' then raise exception 'Votre dossier doit d''abord être validé.'; end if;
  select * into j from delivery_jobs where id = p_job for update;
  if j.id is null then raise exception 'Course introuvable.'; end if;

  if not p_accept then
    if j.driver_id = me and j.status = 'pending' then
      update delivery_jobs set status = 'declined' where id = p_job;
      perform public.notify(j.requester_id, 'delivery_declined', jsonb_build_object('job_id', p_job));
    else
      insert into delivery_job_declines (job_id, driver_id) values (p_job, me) on conflict do nothing;
    end if;
    return 'declined';
  end if;

  if (select count(*) from delivery_jobs where driver_id = me and status in ('accepted', 'picked_up')) >= 5 then
    raise exception 'Terminez d''abord vos courses en cours (5 au maximum).';
  end if;
  if j.status <> 'pending' or j.expires_at < now()
     or not (j.driver_id = me or (j.driver_id is null and j.governorate_id = dp.governorate_id
             and (j.delegation_id is null or dp.delegation_id is null or j.delegation_id = dp.delegation_id))) then
    raise exception 'Cette course n''est plus disponible.';
  end if;
  update delivery_jobs set driver_id = me, status = 'accepted', accepted_at = now() where id = p_job;
  select btrim(coalesce(first_name, '') || ' ' || coalesce(last_name, '')), phone into nm, ph from profiles where id = me;
  if j.commerce_order_id is not null then
    update commerce_orders set driver_name = nm, driver_phone = ph, updated_at = now() where id = j.commerce_order_id;
  end if;
  perform public.notify(j.requester_id, 'delivery_accepted', jsonb_build_object('job_id', p_job, 'driver', nm));
  return 'accepted';
end $$;

create or replace function public.delivery_advance(p_job uuid, p_status text)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs;
begin
  select * into j from delivery_jobs where id = p_job for update;
  if j.id is null or j.driver_id is distinct from me then raise exception 'Course introuvable.'; end if;
  if p_status = 'picked_up' and j.status = 'accepted' then
    update delivery_jobs set status = 'picked_up', picked_at = now() where id = p_job;
  elsif p_status = 'delivered' and j.status in ('accepted', 'picked_up') then
    update delivery_jobs set status = 'delivered', delivered_at = now(),
                             picked_at = coalesce(picked_at, now()) where id = p_job;
    update driver_profiles set done_count = done_count + 1 where user_id = me;
  else
    raise exception 'Changement impossible.';
  end if;
  perform public.notify(j.requester_id, 'delivery_status', jsonb_build_object('job_id', p_job, 'status', p_status));
  return p_status;
end $$;

create or replace function public.delivery_cancel(p_job uuid, p_reason text)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs; reason text := nullif(btrim(coalesce(p_reason, '')), '');
begin
  select * into j from delivery_jobs where id = p_job for update;
  if j.id is null then raise exception 'Course introuvable.'; end if;
  if j.requester_id = me then
    if j.status not in ('pending', 'accepted') then raise exception 'La course ne peut plus être annulée.'; end if;
    update delivery_jobs set status = 'cancelled', cancelled_at = now(), cancelled_by = me, cancel_reason = reason where id = p_job;
    if j.driver_id is not null and j.status = 'accepted' or (j.direct and j.driver_id is not null) then
      perform public.notify(j.driver_id, 'delivery_cancelled', jsonb_build_object('job_id', p_job, 'by', 'requester'));
    end if;
  elsif j.driver_id = me then
    if j.status not in ('accepted', 'picked_up') then raise exception 'La course ne peut plus être annulée.'; end if;
    if reason is null then raise exception 'Le motif est obligatoire.'; end if;
    update delivery_jobs set status = 'cancelled', cancelled_at = now(), cancelled_by = me, cancel_reason = reason where id = p_job;
    if j.commerce_order_id is not null then
      update commerce_orders set driver_name = null, driver_phone = null, updated_at = now() where id = j.commerce_order_id;
    end if;
    perform public.notify(j.requester_id, 'delivery_cancelled', jsonb_build_object('job_id', p_job, 'by', 'driver', 'reason', reason));
  else
    raise exception 'Course introuvable.';
  end if;
  return 'cancelled';
end $$;

create or replace function public.delivery_review(p_job uuid, p_rating integer, p_comment text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs;
begin
  select * into j from delivery_jobs where id = p_job;
  if j.id is null or j.requester_id is distinct from me then raise exception 'Course introuvable.'; end if;
  if j.status <> 'delivered' or j.driver_id is null then raise exception 'Notez le livreur après la livraison.'; end if;
  if p_rating not between 1 and 5 then raise exception 'Note invalide.'; end if;
  insert into driver_reviews (job_id, driver_id, author_id, rating, comment)
  values (p_job, j.driver_id, me, p_rating, nullif(btrim(coalesce(p_comment, '')), ''));
  update driver_profiles set rating_sum = rating_sum + p_rating, rating_count = rating_count + 1 where user_id = j.driver_id;
  perform public.notify(j.driver_id, 'driver_review', jsonb_build_object('job_id', p_job, 'rating', p_rating));
exception when unique_violation then
  raise exception 'Vous avez déjà noté cette course.';
end $$;

create or replace function public.driver_stats()
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'today_count', count(*) filter (where status = 'delivered' and delivered_at >= date_trunc('day', now())),
    'today_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= date_trunc('day', now())), 0),
    'week_count', count(*) filter (where status = 'delivered' and delivered_at >= now() - interval '7 days'),
    'week_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= now() - interval '7 days'), 0),
    'month_count', count(*) filter (where status = 'delivered' and delivered_at >= now() - interval '30 days'),
    'month_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= now() - interval '30 days'), 0),
    'active', count(*) filter (where status in ('accepted', 'picked_up')))
  from delivery_jobs where driver_id = auth.uid()
$$;

-- ---------------------------------------------------------------- Administration
create or replace function public.admin_list_drivers(p_status text)
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('pros_read', false);
  return query
    select public.driver_card(d.user_id) || jsonb_build_object(
             'status', d.status, 'review_note', d.review_note, 'cin_path', d.cin_path, 'license_path', d.license_path,
             'full_name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')),
             'email', u.email, 'created_at', d.created_at, 'account_active', p.is_active)
      from driver_profiles d
      join profiles p on p.id = d.user_id
      left join auth.users u on u.id = d.user_id
     where p.deleted_at is null and (p_status is null or p_status = '' or d.status = p_status)
     order by d.created_at desc
     limit 300;
end $$;

create or replace function public.admin_set_driver_status(p_user uuid, p_status text, p_note text)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid; old text; note text := nullif(btrim(coalesce(p_note, '')), '');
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
  perform public.notify(p_user, 'driver_' || p_status, jsonb_build_object('note', note));
  perform public.admin_log(a, 'driver_status', 'driver', p_user::text, jsonb_build_object('from', old, 'to', p_status, 'note', note));
  return 'ok';
end $$;

-- ---------------------------------------------------------------- Droits
revoke all on function public.driver_in_zone(uuid, smallint, integer) from public, anon;
revoke all on function public.is_blocked_pair(uuid, uuid) from public, anon;
revoke all on function public.driver_card(uuid) from public, anon, authenticated;
revoke all on function public.delivery_job_json(public.delivery_jobs, uuid) from public, anon, authenticated;
do $$
declare f text;
begin
  foreach f in array array[
    'my_driver_profile()', 'driver_save_profile(text, smallint, integer, numeric, text)',
    'driver_set_documents(text, text)', 'driver_set_online(boolean)', 'drivers_near(smallint, integer)',
    'driver_public(uuid)',
    'delivery_create(uuid, smallint, integer, text, text, text, numeric, text, uuid, double precision, double precision, double precision, double precision)',
    'driver_open_jobs()', 'my_deliveries()', 'delivery_get(uuid)', 'delivery_respond(uuid, boolean)',
    'delivery_advance(uuid, text)', 'delivery_cancel(uuid, text)', 'delivery_review(uuid, integer, text)',
    'driver_stats()', 'admin_list_drivers(text)', 'admin_set_driver_status(uuid, text, text)']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
