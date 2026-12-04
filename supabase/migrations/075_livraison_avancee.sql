-- 075 : livraison avancée
-- • Alertes « le livreur arrive (≈ 2 min) » puis « le livreur est arrivé » (calculées sur le trajet réel)
-- • Lien de suivi partageable sans compte (expire 1 h après la fin de la course)
-- • Rejeu du trajet réel pour l'admin
-- • Dispatch intelligent : d'abord les 3 livreurs en ligne les plus proches (GPS réel), tous les autres après 60 s
-- • Relevé hebdomadaire du livreur (courses, km réels, commission)
-- • Zone de livraison dessinée sur la carte par le commerce (+ position exacte du client sur la commande)

-- ═════════ Position des livreurs en ligne (même sans course) ═════════
alter table public.driver_profiles
  add column if not exists last_lat double precision,
  add column if not exists last_lng double precision,
  add column if not exists last_loc_at timestamptz;

create or replace function public.driver_heartbeat(p_lat double precision, p_lng double precision)
returns void language sql security definer set search_path = public as $$
  update driver_profiles
     set online_at = now(),
         last_lat = case when p_lat between 30 and 38 and p_lng between 7 and 12 then p_lat else last_lat end,
         last_lng = case when p_lat between 30 and 38 and p_lng between 7 and 12 then p_lng else last_lng end,
         last_loc_at = case when p_lat between 30 and 38 and p_lng between 7 and 12 then now() else last_loc_at end
   where user_id = auth.uid() and is_online
$$;
revoke all on function public.driver_heartbeat(double precision, double precision) from public, anon;
grant execute on function public.driver_heartbeat(double precision, double precision) to authenticated;

alter table public.delivery_jobs
  add column if not exists near_notified boolean not null default false,
  add column if not exists arrived_notified boolean not null default false,
  add column if not exists share_token text unique,
  add column if not exists wave1 uuid[],
  add column if not exists exclusive_until timestamptz,
  add column if not exists wave2_sent boolean not null default true;

create or replace function public.geo_m(a_lat double precision, a_lng double precision, b_lat double precision, b_lng double precision)
returns double precision language sql immutable as $$
  select 6371000 * 2 * asin(sqrt(power(sin(radians(b_lat - a_lat) / 2), 2)
         + cos(radians(a_lat)) * cos(radians(b_lat)) * power(sin(radians(b_lng - a_lng) / 2), 2)))
$$;

-- ═════════ Trajet + alertes d'approche ═════════
create or replace function public.delivery_track_push(p_job uuid, p_points jsonb)
returns integer language plpgsql security definer set search_path = public as $$
declare j delivery_jobs; n integer := 0; x jsonb; la double precision; lo double precision;
        last_la double precision; last_lo double precision; v_speed real; who uuid; dist double precision;
begin
  select * into j from delivery_jobs where id = p_job and driver_id = auth.uid();
  if j.id is null or j.status not in ('accepted', 'picked_up') then return -1; end if;
  if p_points is null or jsonb_typeof(p_points) <> 'array' then return 0; end if;
  if (select count(*) from delivery_track where job_id = p_job) > 20000 then return 0; end if;
  for x in select * from jsonb_array_elements(p_points) limit 120 loop
    la := (x->>'lat')::double precision;
    lo := (x->>'lng')::double precision;
    continue when la is null or lo is null or la not between 30 and 38 or lo not between 7 and 12;
    insert into delivery_track (job_id, lat, lng, heading, speed, at)
    values (p_job, la, lo, (x->>'h')::real, (x->>'s')::real,
            least(now(), greatest(now() - interval '10 minutes', coalesce((x->>'t')::timestamptz, now()))));
    last_la := la; last_lo := lo; v_speed := (x->>'s')::real; n := n + 1;
  end loop;
  if n = 0 then return 0; end if;
  update delivery_jobs set driver_lat = last_la, driver_lng = last_lo, driver_loc_at = now() where id = p_job;
  update driver_profiles set last_lat = last_la, last_lng = last_lo, last_loc_at = now(), online_at = now()
   where user_id = j.driver_id;

  -- Approche de l'arrivée (colis récupéré) : ≈ 2 min (600 m) puis arrivé (80 m)
  if j.status = 'picked_up' and j.dropoff_lat is not null then
    dist := public.geo_m(last_la, last_lo, j.dropoff_lat, j.dropoff_lng);
    who := coalesce((select o.client_id from commerce_orders o where o.id = j.commerce_order_id), j.requester_id);
    if dist <= 80 and not j.arrived_notified then
      update delivery_jobs set arrived_notified = true, near_notified = true where id = p_job;
      perform public.notify(who, 'delivery_arrived', jsonb_build_object('job_id', p_job, 'code', j.delivery_code));
    elsif dist <= 600 and not j.near_notified then
      update delivery_jobs set near_notified = true where id = p_job;
      perform public.notify(who, 'delivery_near', jsonb_build_object('job_id', p_job,
              'minutes', greatest(1, round(dist / greatest(coalesce(v_speed, 0), 5) / 60))));
    end if;
  end if;
  return n;
end $$;

-- ═════════ Lien de suivi partageable (sans compte) ═════════
create or replace function public.delivery_share_create(p_job uuid)
returns text language plpgsql security definer set search_path = public as $$
declare t text;
begin
  if not public.delivery_can_watch(p_job) then raise exception 'Course introuvable.'; end if;
  select share_token into t from delivery_jobs where id = p_job;
  if t is null then
    t := substr(translate(encode(decode(md5(random()::text || clock_timestamp()::text || p_job::text), 'hex'), 'base64'), '+/=', 'xyz'), 1, 22);
    update delivery_jobs set share_token = t where id = p_job;
  end if;
  return t;
end $$;
revoke all on function public.delivery_share_create(uuid) from public, anon;
grant execute on function public.delivery_share_create(uuid) to authenticated;

-- Lecture publique, données réduites : pas de téléphone, pas d'adresse écrite, pas de code de remise
create or replace function public.delivery_share_get(p_token text)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare j delivery_jobs; d record;
begin
  if p_token is null or length(p_token) < 16 then return null; end if;
  select * into j from delivery_jobs where share_token = p_token;
  if j.id is null then return null; end if;
  if j.status in ('cancelled', 'declined')
     or (j.status = 'delivered' and j.delivered_at < now() - interval '1 hour')
     or (j.status = 'pending' and j.expires_at < now()) then
    return jsonb_build_object('expired', true, 'status', j.status);
  end if;
  select dp.vehicle, p.first_name into d from driver_profiles dp join profiles p on p.id = dp.user_id where dp.user_id = j.driver_id;
  return jsonb_build_object(
    'status', j.status,
    'shop', (select business_name from professional_profiles where user_id = j.requester_id and j.requester_kind = 'commerce'),
    'driver', d.first_name, 'vehicle', d.vehicle,
    'pickup', case when j.pickup_lat is not null then jsonb_build_array(j.pickup_lat, j.pickup_lng) end,
    'dropoff', case when j.dropoff_lat is not null then jsonb_build_array(j.dropoff_lat, j.dropoff_lng) end,
    'pos', case when j.status in ('accepted', 'picked_up') and j.driver_lat is not null
                then jsonb_build_array(j.driver_lat, j.driver_lng) end,
    'at', j.driver_loc_at,
    'heading', (select heading from delivery_track where job_id = j.id order by id desc limit 1),
    'path', coalesce((select jsonb_agg(jsonb_build_array(t.lat, t.lng) order by t.id)
                        from (select * from delivery_track where job_id = j.id order by id desc limit 400) t), '[]'::jsonb),
    'delivered_at', j.delivered_at);
end $$;
grant execute on function public.delivery_share_get(text) to anon, authenticated;

-- ═════════ Rejeu du trajet pour l'admin ═════════
create or replace function public.admin_delivery_track(p_job uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('pros_read', false);
  return coalesce((select jsonb_agg(jsonb_build_array(lat, lng, extract(epoch from at)::bigint, speed) order by id)
                     from delivery_track where job_id = p_job), '[]'::jsonb);
end $$;
revoke all on function public.admin_delivery_track(uuid) from public, anon;
grant execute on function public.admin_delivery_track(uuid) to authenticated;

-- ═════════ Dispatch intelligent ═════════
create or replace function public.delivery_create(p_driver uuid, p_gov smallint, p_deleg integer, p_pickup text, p_dropoff text,
                                                  p_details text, p_price numeric, p_phone text, p_order uuid default null,
                                                  p_pickup_lat double precision default null, p_pickup_lng double precision default null,
                                                  p_drop_lat double precision default null, p_drop_lng double precision default null,
                                                  p_scheduled_at timestamptz default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  my_role public.user_role;
  kind text := 'client';
  jid uuid;
  d record;
  km numeric;
  pr jsonb;
  near uuid[];
  online_count integer;
  sched timestamptz := case when p_scheduled_at is not null and p_scheduled_at > now() + interval '10 minutes'
                            then p_scheduled_at end;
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
  if sched is not null and sched > now() + interval '14 days' then raise exception 'Date trop lointaine (14 jours au maximum).'; end if;
  if p_order is not null and not exists (select 1 from commerce_orders where id = p_order and commerce_id = me) then
    raise exception 'Commande introuvable.';
  end if;
  if p_driver is not null then
    if not exists (select 1 from driver_profiles where user_id = p_driver and status = 'approved') then
      raise exception 'Livreur indisponible.';
    end if;
    if public.is_blocked_pair(me, p_driver) then raise exception 'Livreur indisponible.'; end if;
    select governorate_id, coalesce(p_deleg, delegation_id) into p_gov, p_deleg from driver_profiles where user_id = p_driver;
  elsif p_gov is null then
    raise exception 'Choisissez la zone.';
  end if;

  -- Commande d'une boutique : l'arrivée = position exacte du client si on l'a
  if p_order is not null and p_drop_lat is null then
    select delivery_lat, delivery_lng into p_drop_lat, p_drop_lng from commerce_orders where id = p_order;
  end if;
  if kind = 'commerce' and p_pickup_lat is null then
    select latitude, longitude into p_pickup_lat, p_pickup_lng from professional_profiles where user_id = me;
  end if;

  km := public.km_between(p_pickup_lat, p_pickup_lng, p_drop_lat, p_drop_lng);
  if p_price is null then
    if km is null then raise exception 'Indiquez le prix de la course.'; end if;
    pr := public.delivery_pricing();
    p_price := round(coalesce((pr->>'base')::numeric, 3) + coalesce((pr->>'per_km')::numeric, 0.8) * km, 1);
  end if;
  if p_price <= 0 then raise exception 'Indiquez le prix de la course.'; end if;

  insert into delivery_jobs (requester_id, requester_kind, commerce_order_id, driver_id, direct,
                             governorate_id, delegation_id, pickup_address, dropoff_address,
                             pickup_lat, pickup_lng, dropoff_lat, dropoff_lng, distance_km,
                             details, contact_phone, price_offer, scheduled_at, expires_at, delivery_code)
  values (me, kind, p_order, p_driver, p_driver is not null, p_gov, p_deleg,
          btrim(p_pickup), btrim(p_dropoff), p_pickup_lat, p_pickup_lng, p_drop_lat, p_drop_lng, km,
          nullif(btrim(coalesce(p_details, '')), ''),
          coalesce(nullif(btrim(coalesce(p_phone, '')), ''), (select phone from profiles where id = me)),
          p_price, sched,
          coalesce(sched, now()) + interval '45 minutes',
          lpad((floor(random() * 10000))::int::text, 4, '0'))
  returning id into jid;

  if p_driver is not null then
    perform public.notify(p_driver, 'delivery_new', jsonb_build_object('job_id', jid, 'direct', true, 'scheduled_at', sched));
    return jid;
  end if;

  select count(*) into online_count
    from driver_profiles dp join profiles p on p.id = dp.user_id
   where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null and dp.governorate_id = p_gov
     and not public.is_blocked_pair(dp.user_id, me);

  -- Course immédiate avec point de départ : 1re vague = les 3 plus proches (position de moins de 15 min)
  if sched is null and p_pickup_lat is not null and online_count > 3 then
    select array_agg(user_id) into near from (
      select dp.user_id from driver_profiles dp join profiles p on p.id = dp.user_id
       where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null and dp.governorate_id = p_gov
         and dp.last_loc_at > now() - interval '15 minutes'
         and not public.is_blocked_pair(dp.user_id, me)
       order by public.geo_m(dp.last_lat, dp.last_lng, p_pickup_lat, p_pickup_lng)
       limit 3) x;
  end if;

  if coalesce(cardinality(near), 0) > 0 then
    update delivery_jobs set wave1 = near, exclusive_until = now() + interval '60 seconds', wave2_sent = false where id = jid;
    for d in select unnest(near) as user_id loop
      perform public.notify(d.user_id, 'delivery_new', jsonb_build_object('job_id', jid, 'direct', false, 'nearest', true));
    end loop;
  else
    for d in
      select dp.user_id from driver_profiles dp join profiles p on p.id = dp.user_id
       where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null
         and dp.governorate_id = p_gov
         and not public.is_blocked_pair(dp.user_id, me)
       order by (p_deleg is not null and dp.delegation_id = p_deleg) desc, dp.online_at desc nulls last
       limit 25
    loop
      perform public.notify(d.user_id, 'delivery_new', jsonb_build_object('job_id', jid, 'direct', false, 'scheduled_at', sched));
    end loop;
  end if;
  return jid;
end $$;

-- 2e vague : après 60 s sans réponse, tous les autres livreurs en ligne du gouvernorat
create or replace function public.delivery_dispatch_tick()
returns integer language plpgsql security definer set search_path = public as $$
declare j record; d record; n integer := 0;
begin
  for j in
    update delivery_jobs set wave2_sent = true
     where status = 'pending' and not wave2_sent and exclusive_until <= now() and driver_id is null
    returning id, governorate_id, delegation_id, requester_id, wave1
  loop
    for d in
      select dp.user_id from driver_profiles dp join profiles p on p.id = dp.user_id
       where dp.status = 'approved' and dp.is_online and p.is_active and p.deleted_at is null
         and dp.governorate_id = j.governorate_id and not (dp.user_id = any (coalesce(j.wave1, '{}')))
         and not public.is_blocked_pair(dp.user_id, j.requester_id)
       order by (j.delegation_id is not null and dp.delegation_id = j.delegation_id) desc, dp.online_at desc nulls last
       limit 25
    loop
      perform public.notify(d.user_id, 'delivery_new', jsonb_build_object('job_id', j.id, 'direct', false));
    end loop;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke all on function public.delivery_dispatch_tick() from public, anon, authenticated;

create or replace function public.driver_open_jobs()
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); dp record; lvl text; wait interval := interval '0';
begin
  select * into dp from driver_profiles where user_id = me;
  if dp is null or dp.status <> 'approved' then return; end if;
  lvl := public.driver_level(dp.done_count, dp.rating_sum, dp.rating_count);
  if lvl not in ('gold', 'silver') and exists (
       select 1 from driver_profiles o
        where o.governorate_id = dp.governorate_id and o.status = 'approved' and o.is_online and o.user_id <> me
          and public.driver_level(o.done_count, o.rating_sum, o.rating_count) in ('gold', 'silver')) then
    wait := interval '2 minutes';
  end if;
  return query
    select public.delivery_job_json(j, me) || jsonb_build_object('nearest', me = any (coalesce(j.wave1, '{}')),
             'dist_m', case when dp.last_lat is not null and j.pickup_lat is not null
                            then round(public.geo_m(dp.last_lat, dp.last_lng, j.pickup_lat, j.pickup_lng)) end)
      from delivery_jobs j
     where j.status = 'pending' and j.expires_at > now()
       and (j.driver_id = me
            or (j.driver_id is null and j.governorate_id = dp.governorate_id
                and (me = any (coalesce(j.wave1, '{}'))
                     or ((j.exclusive_until is null or j.exclusive_until <= now()) and j.created_at <= now() - wait))
                and not exists (select 1 from delivery_job_declines x where x.job_id = j.id and x.driver_id = me)))
       and not public.is_blocked_pair(me, j.requester_id)
     order by j.direct desc, (me = any (coalesce(j.wave1, '{}'))) desc,
              (dp.delegation_id is not null and j.delegation_id = dp.delegation_id) desc,
              coalesce(j.scheduled_at, j.created_at) asc
     limit 50;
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
    if j.driver_id is not distinct from me and j.status = 'pending' then
      update delivery_jobs set status = 'declined' where id = p_job;
      perform public.notify(j.requester_id, 'delivery_declined', jsonb_build_object('job_id', p_job));
    else
      insert into delivery_job_declines (job_id, driver_id) values (p_job, me) on conflict do nothing;
      -- toute la 1re vague a refusé : on passe tout de suite aux autres
      if j.wave1 is not null and not j.wave2_sent
         and (select count(*) from delivery_job_declines x where x.job_id = p_job and x.driver_id = any (j.wave1)) >= cardinality(j.wave1) then
        update delivery_jobs set exclusive_until = now() where id = p_job;
      end if;
    end if;
    return 'declined';
  end if;

  if (select count(*) from delivery_jobs where driver_id = me and status in ('accepted', 'picked_up')) >= 5 then
    raise exception 'Terminez d''abord vos courses en cours (5 au maximum).';
  end if;
  if j.status <> 'pending' or j.expires_at < now()
     or not (j.driver_id is not distinct from me or (j.driver_id is null and j.governorate_id = dp.governorate_id
             and (me = any (coalesce(j.wave1, '{}')) or j.exclusive_until is null or j.exclusive_until <= now()))) then
    raise exception 'Cette course n''est plus disponible.';
  end if;
  update delivery_jobs set driver_id = me, status = 'accepted', accepted_at = now(), wave2_sent = true where id = p_job;
  select btrim(coalesce(first_name, '') || ' ' || coalesce(last_name, '')), phone into nm, ph from profiles where id = me;
  if j.commerce_order_id is not null then
    update commerce_orders set driver_name = nm, driver_phone = ph, updated_at = now() where id = j.commerce_order_id;
  end if;
  perform public.notify(j.requester_id, 'delivery_accepted', jsonb_build_object('job_id', p_job, 'driver', nm));
  return 'accepted';
end $$;

do $$ begin perform cron.unschedule('houmti-dispatch'); exception when others then null; end $$;
do $$
begin
  begin
    perform cron.schedule('houmti-dispatch', '15 seconds', 'select public.delivery_dispatch_tick()');
  exception when others then
    perform cron.schedule('houmti-dispatch', '* * * * *', 'select public.delivery_dispatch_tick()');
  end;
exception when others then null;
end $$;

-- ═════════ Relevé hebdomadaire du livreur ═════════
create or replace function public.driver_week_report(p_from date)
returns jsonb language sql stable security definer set search_path = public as $$
  with w as (select (p_from::timestamp at time zone 'Africa/Tunis') a, ((p_from + 7)::timestamp at time zone 'Africa/Tunis') b),
  j as (
    select dj.*, coalesce((
      select sum(public.geo_m(t.plat, t.plng, t.lat, t.lng)) / 1000
        from (select lat, lng, lag(lat) over (order by id) plat, lag(lng) over (order by id) plng
                from delivery_track where job_id = dj.id) t
       where t.plat is not null), 0) as track_km
      from delivery_jobs dj, w
     where dj.driver_id = auth.uid() and dj.status = 'delivered' and dj.delivered_at >= w.a and dj.delivered_at < w.b)
  select jsonb_build_object(
    'from', p_from, 'to', p_from + 6,
    'driver', (select btrim(coalesce(first_name, '') || ' ' || coalesce(last_name, '')) from profiles where id = auth.uid()),
    'vehicle', (select vehicle from driver_profiles where user_id = auth.uid()),
    'count', (select count(*) from j),
    'amount', coalesce((select sum(price_offer) from j), 0),
    'commission', coalesce((select sum(commission) from j), 0),
    'km', round(coalesce((select sum(case when track_km > 0.05 then track_km else coalesce(distance_km, 0) end) from j), 0)::numeric, 1),
    'jobs', coalesce((select jsonb_agg(jsonb_build_object(
               'date', delivered_at, 'from', pickup_address, 'to', dropoff_address, 'price', price_offer,
               'commission', commission, 'km', round((case when track_km > 0.05 then track_km else coalesce(distance_km, 0) end)::numeric, 1),
               'order', (select number from commerce_orders o where o.id = commerce_order_id))
             order by delivered_at) from j), '[]'::jsonb))
$$;
revoke all on function public.driver_week_report(date) from public, anon;
grant execute on function public.driver_week_report(date) to authenticated;

-- ═════════ Zone de livraison dessinée sur la carte ═════════
alter table public.commerce_delivery_settings add column if not exists zone_polygon jsonb;

create or replace function public.point_in_polygon(p_lat double precision, p_lng double precision, poly jsonb)
returns boolean language plpgsql immutable as $$
declare n int := jsonb_array_length(poly); i int; j int; inside boolean := false;
        yi double precision; xi double precision; yj double precision; xj double precision;
begin
  if poly is null or n < 3 or p_lat is null then return true; end if;
  j := n - 1;
  for i in 0 .. n - 1 loop
    yi := (poly->i->>0)::double precision; xi := (poly->i->>1)::double precision;
    yj := (poly->j->>0)::double precision; xj := (poly->j->>1)::double precision;
    if ((yi > p_lat) <> (yj > p_lat)) and (p_lng < (xj - xi) * (p_lat - yi) / nullif(yj - yi, 0) + xi) then
      inside := not inside;
    end if;
    j := i;
  end loop;
  return inside;
end $$;

create or replace function public.set_commerce_delivery_zone(p_polygon jsonb)
returns void language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); x jsonb;
begin
  if not exists (select 1 from professional_profiles where user_id = uid and account_kind = 'commerce' and status = 'approved') then
    raise exception 'Réservé aux commerçants approuvés.';
  end if;
  if p_polygon is not null then
    if jsonb_typeof(p_polygon) <> 'array' or jsonb_array_length(p_polygon) not between 3 and 80 then
      raise exception 'Dessinez au moins 3 points (80 au maximum).';
    end if;
    for x in select * from jsonb_array_elements(p_polygon) loop
      if (x->>0)::double precision not between 30 and 38 or (x->>1)::double precision not between 7 and 12 then
        raise exception 'Point hors de la Tunisie.';
      end if;
    end loop;
  end if;
  insert into commerce_delivery_settings (commerce_id, enabled, zone_polygon, updated_at)
  values (uid, false, p_polygon, now())
  on conflict (commerce_id) do update set zone_polygon = excluded.zone_polygon, updated_at = now();
end $$;
revoke all on function public.set_commerce_delivery_zone(jsonb) from public, anon;
grant execute on function public.set_commerce_delivery_zone(jsonb) to authenticated;

create or replace function public.commerce_delivery_zone(p_commerce uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select zone_polygon from commerce_delivery_settings where commerce_id = p_commerce
$$;
grant execute on function public.commerce_delivery_zone(uuid) to anon, authenticated;

create or replace function public.delivery_zone_check(p_commerce uuid, p_lat double precision, p_lng double precision)
returns boolean language sql stable security definer set search_path = public as $$
  select public.point_in_polygon(p_lat, p_lng, (select zone_polygon from commerce_delivery_settings where commerce_id = p_commerce))
$$;
grant execute on function public.delivery_zone_check(uuid, double precision, double precision) to anon, authenticated;

-- Position exacte de livraison choisie par le client (juste après la commande)
create or replace function public.commerce_order_set_location(p_order uuid, p_lat double precision, p_lng double precision)
returns void language plpgsql security definer set search_path = public as $$
declare o commerce_orders;
begin
  select * into o from commerce_orders where id = p_order and client_id = auth.uid() for update;
  if o.id is null or o.fulfillment <> 'delivery' then raise exception 'Commande introuvable.'; end if;
  if o.status not in ('pending', 'accepted', 'preparing', 'ready') then raise exception 'La commande ne peut plus être modifiée.'; end if;
  if p_lat not between 30 and 38 or p_lng not between 7 and 12 then raise exception 'Position invalide.'; end if;
  if not public.delivery_zone_check(o.commerce_id, p_lat, p_lng) then
    raise exception 'Cette adresse est hors de la zone de livraison de la boutique.';
  end if;
  update commerce_orders set delivery_lat = p_lat, delivery_lng = p_lng, delivery_location_updated_at = now() where id = p_order;
end $$;
revoke all on function public.commerce_order_set_location(uuid, double precision, double precision) from public, anon;
grant execute on function public.commerce_order_set_location(uuid, double precision, double precision) to authenticated;
