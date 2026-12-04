-- 074 : suivi du livreur en temps réel (chaque seconde) + trajet réel
-- • Le téléphone du livreur diffuse sa position chaque seconde sur un canal Realtime privé « delivery:<id course> ».
--   Seuls le livreur (envoi) et le demandeur / le client de la commande (lecture) y ont accès.
-- • Les points sont aussi enregistrés (toutes les 5 s, par lots) : le trajet réel s'affiche même en ouvrant
--   la carte en cours de route, et sert de secours si le temps réel est coupé.

create table if not exists public.delivery_track (
  id bigserial primary key,
  job_id uuid not null references public.delivery_jobs(id) on delete cascade,
  lat double precision not null,
  lng double precision not null,
  heading real,
  speed real,
  at timestamptz not null default now()
);
create index if not exists delivery_track_job_idx on public.delivery_track (job_id, id);
create index if not exists delivery_track_at_idx on public.delivery_track (at);
alter table public.delivery_track enable row level security;   -- accès seulement par les fonctions ci-dessous

-- Qui peut voir une course en direct (livreur, demandeur, client de la commande liée)
create or replace function public.delivery_can_watch(p_job uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from delivery_jobs j
     where j.id = p_job
       and (auth.uid() in (j.driver_id, j.requester_id)
            or exists (select 1 from commerce_orders o where o.id = j.commerce_order_id and o.client_id = auth.uid())))
$$;

-- Le livreur envoie ses points par lots : [{"lat":..,"lng":..,"h":..,"s":..,"t":"iso"}, ...]
create or replace function public.delivery_track_push(p_job uuid, p_points jsonb)
returns integer language plpgsql security definer set search_path = public as $$
declare j delivery_jobs; n integer := 0; x jsonb; la double precision; lo double precision;
        last_la double precision; last_lo double precision;
begin
  select * into j from delivery_jobs where id = p_job and driver_id = auth.uid();
  if j.id is null or j.status not in ('accepted', 'picked_up') then return -1; end if;   -- -1 : arrêter le suivi
  if p_points is null or jsonb_typeof(p_points) <> 'array' then return 0; end if;
  if (select count(*) from delivery_track where job_id = p_job) > 20000 then return 0; end if;
  for x in select * from jsonb_array_elements(p_points) limit 120 loop
    la := (x->>'lat')::double precision;
    lo := (x->>'lng')::double precision;
    continue when la is null or lo is null or la not between 30 and 38 or lo not between 7 and 12;
    insert into delivery_track (job_id, lat, lng, heading, speed, at)
    values (p_job, la, lo, (x->>'h')::real, (x->>'s')::real,
            least(now(), greatest(now() - interval '10 minutes', coalesce((x->>'t')::timestamptz, now()))));
    last_la := la; last_lo := lo; n := n + 1;
  end loop;
  if n > 0 then
    update delivery_jobs set driver_lat = last_la, driver_lng = last_lo, driver_loc_at = now() where id = p_job;
  end if;
  return n;
end $$;

-- Trajet enregistré (après le point p_after) : [[id, lat, lng, heading, secondes depuis 1970], ...]
create or replace function public.delivery_track_get(p_job uuid, p_after bigint default 0)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  if not public.delivery_can_watch(p_job) then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_array(t.id, t.lat, t.lng, t.heading, extract(epoch from t.at)::bigint) order by t.id)
      from (select * from delivery_track where job_id = p_job and id > coalesce(p_after, 0) order by id limit 5000) t), '[]'::jsonb);
end $$;

-- Courses en cours du livreur (pour son téléphone : sur quels canaux diffuser)
create or replace function public.driver_active_jobs()
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(id), '{}') from delivery_jobs
   where driver_id = auth.uid() and status in ('accepted', 'picked_up')
$$;

revoke all on function public.delivery_can_watch(uuid) from public, anon;
grant execute on function public.delivery_can_watch(uuid) to authenticated;
revoke all on function public.delivery_track_push(uuid, jsonb) from public, anon;
grant execute on function public.delivery_track_push(uuid, jsonb) to authenticated;
revoke all on function public.delivery_track_get(uuid, bigint) from public, anon;
grant execute on function public.delivery_track_get(uuid, bigint) to authenticated;
revoke all on function public.driver_active_jobs() from public, anon;
grant execute on function public.driver_active_jobs() to authenticated;

-- Canaux Realtime privés « delivery:<id> » : lecture pour les personnes de la course, envoi pour le livreur
create or replace function public.delivery_topic_job(p_topic text)
returns uuid language plpgsql immutable as $$
begin
  if p_topic !~ '^delivery:[0-9a-f-]{36}$' then return null; end if;
  return split_part(p_topic, ':', 2)::uuid;
end $$;
grant execute on function public.delivery_topic_job(text) to authenticated;

do $$
begin
  if to_regclass('realtime.messages') is not null then
    execute 'drop policy if exists "houmti delivery live read" on realtime.messages';
    execute 'drop policy if exists "houmti delivery live send" on realtime.messages';
    execute $p$create policy "houmti delivery live read" on realtime.messages for select to authenticated
      using (realtime.messages.extension = 'broadcast'
             and public.delivery_topic_job(realtime.topic()) is not null
             and public.delivery_can_watch(public.delivery_topic_job(realtime.topic())))$p$;
    execute $p$create policy "houmti delivery live send" on realtime.messages for insert to authenticated
      with check (realtime.messages.extension = 'broadcast'
                  and public.delivery_topic_job(realtime.topic()) is not null
                  and exists (select 1 from public.delivery_jobs j
                               where j.id = public.delivery_topic_job(realtime.topic())
                                 and j.driver_id = auth.uid() and j.status in ('accepted', 'picked_up')))$p$;
  end if;
end $$;

-- Ménage : points de plus de 30 jours
create or replace function public.delivery_track_cleanup()
returns integer language sql security definer set search_path = public as $$
  with d as (delete from delivery_track where at < now() - interval '30 days' returning 1) select count(*)::int from d
$$;
revoke all on function public.delivery_track_cleanup() from public, anon, authenticated;
do $$ begin perform cron.unschedule('houmti-track-cleanup'); exception when others then null; end $$;
do $$ begin perform cron.schedule('houmti-track-cleanup', '50 2 * * *', 'select public.delivery_track_cleanup()');
exception when others then null; end $$;
