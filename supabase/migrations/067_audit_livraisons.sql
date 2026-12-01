-- 067 — Audit sécurité / cas d'usage des livraisons
-- 1) Code de remise : plus de devinette possible (5 essais, puis photo obligatoire).
-- 2) Course sans livreur : le demandeur est prévenu quand elle expire ; rappel 30 min avant une course planifiée.
-- 3) Pièces livreur : seuls les livreurs peuvent envoyer des fichiers dans driver-documents.
-- 4) Petites fermetures : fonctions internes non appelables, search_path fixé, délégation vérifiée.

alter table public.delivery_jobs
  add column if not exists code_attempts smallint not null default 0,
  add column if not exists expiry_notified boolean not null default false,
  add column if not exists reminded boolean not null default false;

-- ---------------------------------------------------------------- 1) Code de remise limité à 5 essais
drop function if exists public.delivery_advance(uuid, text, text, text);
create or replace function public.delivery_advance(p_job uuid, p_status text, p_code text default null, p_proof text default null)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); j delivery_jobs; pct numeric;
begin
  select * into j from delivery_jobs where id = p_job for update;
  if j.id is null or j.driver_id is distinct from me then raise exception 'Course introuvable.'; end if;
  if p_proof is not null and split_part(p_proof, '/', 1) <> p_job::text then raise exception 'Photo invalide.'; end if;
  if p_status = 'picked_up' and j.status = 'accepted' then
    update delivery_jobs set status = 'picked_up', picked_at = now() where id = p_job;
  elsif p_status = 'delivered' and j.status in ('accepted', 'picked_up') then
    if p_proof is null and j.delivery_code is not null then
      if j.code_attempts >= 5 then
        return 'locked';           -- trop d'essais : photo de remise obligatoire
      end if;
      if btrim(coalesce(p_code, '')) <> j.delivery_code then
        update delivery_jobs set code_attempts = code_attempts + 1 where id = p_job;
        return case when j.code_attempts + 1 >= 5 then 'locked' else 'bad_code' end;
      end if;
    end if;
    pct := coalesce((public.delivery_pricing()->>'commission_pct')::numeric, 0);
    update delivery_jobs set status = 'delivered', delivered_at = now(), picked_at = coalesce(picked_at, now()),
                             proof_path = coalesce(p_proof, proof_path),
                             commission = case when pct > 0 and price_offer is not null then round(price_offer * pct / 100, 3) end
     where id = p_job;
    update driver_profiles set done_count = done_count + 1 where user_id = me;
  else
    raise exception 'Changement impossible.';
  end if;
  perform public.notify(j.requester_id, 'delivery_status',
                        jsonb_build_object('job_id', p_job, 'status', p_status, 'with_photo', p_proof is not null));
  if j.commerce_order_id is not null then
    perform public.notify(o.client_id, 'delivery_status', jsonb_build_object('job_id', p_job, 'status', p_status))
      from commerce_orders o where o.id = j.commerce_order_id and o.client_id is not null;
  end if;
  return p_status;
end $$;

-- ---------------------------------------------------------------- 2) Expiration et rappels
create or replace function public.deliveries_tick()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer := 0; r record;
begin
  -- Course restée sans livreur : on prévient le demandeur (une seule fois)
  for r in
    update delivery_jobs set expiry_notified = true
     where status = 'pending' and expires_at < now() and not expiry_notified
    returning id, requester_id
  loop
    perform public.notify(r.requester_id, 'delivery_expired', jsonb_build_object('job_id', r.id));
    n := n + 1;
  end loop;
  -- Course planifiée acceptée : rappel au livreur et au demandeur ~30 min avant
  for r in
    update delivery_jobs set reminded = true
     where status = 'accepted' and scheduled_at is not null and not reminded
       and scheduled_at between now() and now() + interval '35 minutes'
    returning id, requester_id, driver_id
  loop
    perform public.notify(r.driver_id, 'delivery_reminder', jsonb_build_object('job_id', r.id));
    perform public.notify(r.requester_id, 'delivery_reminder', jsonb_build_object('job_id', r.id));
    n := n + 1;
  end loop;
  perform public.drivers_auto_offline();
  return n;
end $$;
revoke all on function public.deliveries_tick() from public, anon, authenticated;

do $$ begin perform cron.unschedule('houmti-drivers-offline'); exception when others then null; end $$;
do $$ begin perform cron.unschedule('houmti-deliveries'); exception when others then null; end $$;
do $$ begin perform cron.schedule('houmti-deliveries', '*/10 * * * *', 'select public.deliveries_tick()');
exception when others then null; end $$;

-- ---------------------------------------------------------------- 3) Pièces : réservé aux livreurs
drop policy if exists "docs livreur: envoi" on storage.objects;
create policy "docs livreur: envoi" on storage.objects for insert to authenticated
  with check (bucket_id = 'driver-documents' and (storage.foldername(name))[1] = (select auth.uid())::text
              and exists (select 1 from public.driver_profiles d where d.user_id = (select auth.uid())));

-- ---------------------------------------------------------------- 4) Fermetures
create or replace function public.km_between(a_lat double precision, a_lng double precision, b_lat double precision, b_lng double precision)
returns numeric language sql immutable set search_path = public as $$
  select case when a_lat is null or a_lng is null or b_lat is null or b_lng is null then null else
    round((6371 * 2 * asin(sqrt(power(sin(radians(b_lat - a_lat) / 2), 2)
      + cos(radians(a_lat)) * cos(radians(b_lat)) * power(sin(radians(b_lng - a_lng) / 2), 2))))::numeric, 2) end
$$;
-- Outils internes : utilisés seulement par d'autres fonctions (qui tournent avec les droits du propriétaire)
revoke execute on function public.is_blocked_pair(uuid, uuid) from authenticated;
revoke execute on function public.driver_in_zone(uuid, smallint, integer) from authenticated;

-- Délégation cohérente avec le gouvernorat dans une demande de course
create or replace function public.delivery_zone_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.delegation_id is not null and new.governorate_id is not null
     and not exists (select 1 from delegations where id = new.delegation_id and governorate_id = new.governorate_id) then
    new.delegation_id := null;
  end if;
  return new;
end $$;
drop trigger if exists delivery_zone_guard on public.delivery_jobs;
create trigger delivery_zone_guard before insert on public.delivery_jobs
  for each row execute function public.delivery_zone_guard();

grant execute on function public.delivery_advance(uuid, text, text, text) to authenticated;
revoke all on function public.delivery_advance(uuid, text, text, text) from public, anon;
