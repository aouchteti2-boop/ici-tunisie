-- 073 : corrections du parcours livreur (audit du 4 décembre 2026)
-- 1) La délégation du livreur n'exclut plus les courses : un livreur couvre tout son gouvernorat
--    (sa délégation sert seulement à le mettre en premier). Avant : un client d'une autre délégation
--    ne voyait aucun livreur et le livreur ne recevait jamais ses courses.
-- 2) Prix obligatoire : sans prix, on prend le prix conseillé (distance) ; sinon refus clair.
-- 3) Course bloquée (acceptée / récupérée depuis plus de 3 h) : livreur et demandeur sont prévenus une fois.
-- 4) Gains « aujourd'hui » du livreur à l'heure de Tunis (et non UTC).

alter table public.delivery_jobs add column if not exists stale_notified boolean not null default false;

-- 1) Annuaire : délégation du client en premier, sans exclure les autres
create or replace function public.drivers_near(p_gov smallint, p_deleg integer)
returns setof jsonb language sql stable security definer set search_path = public as $$
  select public.driver_card(d.user_id)
    from driver_profiles d
    join profiles p on p.id = d.user_id
   where d.status = 'approved' and p.is_active and p.deleted_at is null
     and d.governorate_id is not null
     and (p_gov is null or d.governorate_id = p_gov)
     and not public.is_blocked_pair(d.user_id, auth.uid())
   order by d.is_online desc,
            (p_deleg is not null and d.delegation_id = p_deleg) desc,
            array_position(array['gold', 'silver', 'bronze', 'new'], public.driver_level(d.done_count, d.rating_sum, d.rating_count)),
            case when d.rating_count > 0 then d.rating_sum::numeric / d.rating_count end desc nulls last,
            d.done_count desc
   limit 80
$$;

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
    select public.delivery_job_json(j, me)
      from delivery_jobs j
     where j.status = 'pending' and j.expires_at > now()
       and (j.driver_id = me
            or (j.driver_id is null and j.governorate_id = dp.governorate_id
                and j.created_at <= now() - wait
                and not exists (select 1 from delivery_job_declines x where x.job_id = j.id and x.driver_id = me)))
       and not public.is_blocked_pair(me, j.requester_id)
     order by j.direct desc, (dp.delegation_id is not null and j.delegation_id = dp.delegation_id) desc,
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
     or not (j.driver_id = me or (j.driver_id is null and j.governorate_id = dp.governorate_id)) then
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

-- 1) + 2) Création : tous les livreurs en ligne du gouvernorat (délégation d'abord) + prix obligatoire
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
    -- course directe : elle appartient à la zone du livreur
    select governorate_id, coalesce(p_deleg, delegation_id) into p_gov, p_deleg from driver_profiles where user_id = p_driver;
  elsif p_gov is null then
    raise exception 'Choisissez la zone.';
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

-- 3) + 4)
create or replace function public.deliveries_tick()
returns integer language plpgsql security definer set search_path = public as $$
declare n integer := 0; r record;
begin
  for r in
    update delivery_jobs set expiry_notified = true
     where status = 'pending' and expires_at < now() and not expiry_notified
    returning id, requester_id
  loop
    perform public.notify(r.requester_id, 'delivery_expired', jsonb_build_object('job_id', r.id));
    n := n + 1;
  end loop;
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
  -- Course bloquée : acceptée ou récupérée depuis plus de 3 h (après l'heure prévue s'il y en a une)
  for r in
    update delivery_jobs set stale_notified = true
     where status in ('accepted', 'picked_up') and not stale_notified
       and greatest(coalesce(picked_at, accepted_at, created_at), coalesce(scheduled_at, accepted_at, created_at)) < now() - interval '3 hours'
    returning id, requester_id, driver_id
  loop
    perform public.notify(r.driver_id, 'delivery_stale', jsonb_build_object('job_id', r.id, 'role', 'driver'));
    perform public.notify(r.requester_id, 'delivery_stale', jsonb_build_object('job_id', r.id, 'role', 'requester'));
    n := n + 1;
  end loop;
  for r in
    update driver_profiles set license_reminded_at = now()
     where license_expires is not null and license_reminded_at is null
       and license_expires <= current_date + 30
    returning user_id, license_expires
  loop
    perform public.notify(r.user_id, 'driver_license_expiring', jsonb_build_object('date', r.license_expires));
  end loop;
  update driver_profiles set is_online = false
   where is_online and vehicle in ('moto', 'voiture', 'camionnette')
     and license_expires is not null and license_expires < current_date;
  perform public.drivers_auto_offline();
  return n;
end $$;
revoke all on function public.deliveries_tick() from public, anon, authenticated;

create or replace function public.driver_stats()
returns jsonb language sql stable security definer set search_path = public as $$
  with t as (select (date_trunc('day', now() at time zone 'Africa/Tunis') at time zone 'Africa/Tunis') as day0)
  select jsonb_build_object(
    'today_count', count(*) filter (where status = 'delivered' and delivered_at >= (select day0 from t)),
    'today_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= (select day0 from t)), 0),
    'week_count', count(*) filter (where status = 'delivered' and delivered_at >= now() - interval '7 days'),
    'week_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= now() - interval '7 days'), 0),
    'month_count', count(*) filter (where status = 'delivered' and delivered_at >= now() - interval '30 days'),
    'month_amount', coalesce(sum(price_offer) filter (where status = 'delivered' and delivered_at >= now() - interval '30 days'), 0),
    'commission_due', coalesce(sum(commission) filter (where status = 'delivered' and commission_settled_at is null), 0),
    'commission_pct', coalesce((public.delivery_pricing()->>'commission_pct')::numeric, 0),
    'active', count(*) filter (where status in ('accepted', 'picked_up')))
  from delivery_jobs where driver_id = auth.uid()
$$;
