-- 069 — « À la une » (commerces / pros sponsorisés, payés hors ligne, activés par l'admin)
--        + niveaux des livreurs (Nouveau / Bronze / Argent / Or) avec priorité sur les courses.

-- ---------------------------------------------------------------- Mise en avant
create table if not exists public.sponsored_spots (
  id uuid primary key default gen_random_uuid(),
  pro_id uuid not null references public.profiles(id) on delete cascade,
  placement text not null check (placement in ('home', 'search')),
  governorate_id smallint references public.governorates(id),   -- null = toute la Tunisie
  starts_at timestamptz not null default now(),
  ends_at timestamptz not null,
  amount numeric(10,3),
  note text check (note is null or length(note) <= 300),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  stopped_at timestamptz,
  check (ends_at > starts_at)
);
create index if not exists sponsored_spots_active_idx on public.sponsored_spots (placement, ends_at) where stopped_at is null;
create index if not exists sponsored_spots_pro_idx on public.sponsored_spots (pro_id);
create index if not exists sponsored_spots_created_by_idx on public.sponsored_spots (created_by);
alter table public.sponsored_spots enable row level security;

-- Pros mis en avant maintenant dans une zone (visibles et approuvés seulement), ordre aléatoire pour l'équité
create or replace function public.sponsored_ids(p_placement text, p_gov smallint)
returns uuid[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(pro_id order by random()), '{}')
    from (select distinct s.pro_id from sponsored_spots s
           where s.placement = p_placement and s.stopped_at is null
             and now() between s.starts_at and s.ends_at
             and (s.governorate_id is null or p_gov is null or s.governorate_id = p_gov)
             and public.pro_is_public(s.pro_id)) x
$$;

create or replace function public.admin_sponsor_pro(p_pro uuid, p_placement text, p_days integer, p_gov smallint, p_amount numeric, p_note text)
returns uuid language plpgsql security definer set search_path = public as $$
declare a uuid; sid uuid;
begin
  a := public.admin_begin('finance', false);
  if p_placement not in ('home', 'search') then raise exception 'Emplacement invalide.'; end if;
  if coalesce(p_days, 0) not between 1 and 365 then raise exception 'Durée : 1 à 365 jours.'; end if;
  if not exists (select 1 from professional_profiles where user_id = p_pro) then raise exception 'Professionnel introuvable.'; end if;
  insert into sponsored_spots (pro_id, placement, governorate_id, ends_at, amount, note, created_by)
  values (p_pro, p_placement, p_gov, now() + make_interval(days => p_days), p_amount, nullif(btrim(coalesce(p_note, '')), ''), a)
  returning id into sid;
  perform public.admin_log(a, 'sponsor', 'pro', p_pro::text,
                           jsonb_build_object('placement', p_placement, 'days', p_days, 'gov', p_gov, 'amount', p_amount));
  return sid;
end $$;

create or replace function public.admin_stop_sponsor(p_spot uuid)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid;
begin
  a := public.admin_begin('finance', false);
  update sponsored_spots set stopped_at = now() where id = p_spot and stopped_at is null;
  if not found then raise exception 'Mise en avant introuvable.'; end if;
  perform public.admin_log(a, 'sponsor_stop', 'sponsor', p_spot::text, '{}'::jsonb);
  return 'ok';
end $$;

create or replace function public.admin_list_sponsors()
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform public.admin_begin('finance', false);
  return query
    select jsonb_build_object('id', s.id, 'pro_id', s.pro_id, 'business_name', pp.business_name, 'placement', s.placement,
             'governorate', g.name_fr, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'amount', s.amount, 'note', s.note,
             'active', s.stopped_at is null and now() between s.starts_at and s.ends_at)
      from sponsored_spots s
      left join professional_profiles pp on pp.user_id = s.pro_id
      left join governorates g on g.id = s.governorate_id
     where s.stopped_at is null and s.ends_at > now() - interval '30 days'
     order by s.ends_at desc
     limit 200;
end $$;

-- ---------------------------------------------------------------- Niveaux des livreurs
create or replace function public.driver_level(p_done integer, p_sum integer, p_count integer)
returns text language sql immutable set search_path = public as $$
  select case
    when p_done >= 100 and p_count >= 20 and p_sum::numeric / nullif(p_count, 0) >= 4.7 then 'gold'
    when p_done >= 30 and p_count >= 8 and p_sum::numeric / nullif(p_count, 0) >= 4.5 then 'silver'
    when p_done >= 5 and (p_count = 0 or p_sum::numeric / nullif(p_count, 0) >= 4.0) then 'bronze'
    else 'new' end
$$;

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
    'level', public.driver_level(d.done_count, d.rating_sum, d.rating_count),
    'verified', d.status = 'approved',
    'since', d.created_at)
  from driver_profiles d
  join profiles p on p.id = d.user_id
  left join governorates g on g.id = d.governorate_id
  left join delegations dl on dl.id = d.delegation_id
  where d.user_id = p_driver
$$;
revoke all on function public.driver_card(uuid) from public, anon, authenticated;

-- Annuaire : en ligne d'abord, puis niveau, puis note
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
   order by d.is_online desc,
            array_position(array['gold', 'silver', 'bronze', 'new'], public.driver_level(d.done_count, d.rating_sum, d.rating_count)),
            case when d.rating_count > 0 then d.rating_sum::numeric / d.rating_count end desc nulls last,
            d.done_count desc
   limit 80
$$;

-- Courses diffusées : les livreurs Or / Argent les reçoivent tout de suite, les autres 2 minutes après
create or replace function public.driver_open_jobs()
returns setof jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid(); dp record; lvl text; wait interval;
begin
  select * into dp from driver_profiles where user_id = me;
  if dp is null or dp.status <> 'approved' then return; end if;
  lvl := public.driver_level(dp.done_count, dp.rating_sum, dp.rating_count);
  wait := case when lvl in ('gold', 'silver') then interval '0' else interval '2 minutes' end;
  return query
    select public.delivery_job_json(j, me)
      from delivery_jobs j
     where j.status = 'pending' and j.expires_at > now()
       and (j.driver_id = me
            or (j.driver_id is null and j.governorate_id = dp.governorate_id
                and j.created_at <= now() - wait
                and (j.delegation_id is null or dp.delegation_id is null or j.delegation_id = dp.delegation_id)
                and not exists (select 1 from delivery_job_declines x where x.job_id = j.id and x.driver_id = me)))
       and not public.is_blocked_pair(me, j.requester_id)
     order by j.direct desc, coalesce(j.scheduled_at, j.created_at) asc
     limit 50;
end $$;

do $$
declare f text;
begin
  foreach f in array array['sponsored_ids(text, smallint)', 'admin_sponsor_pro(uuid, text, integer, smallint, numeric, text)',
    'admin_stop_sponsor(uuid)', 'admin_list_sponsors()', 'drivers_near(smallint, integer)', 'driver_open_jobs()']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.driver_level(integer, integer, integer) from public, anon;

-- 069b (appliqué séparément) : l'attente de 2 min ne s'applique que s'il y a un livreur Or / Argent en ligne dans le gouvernorat.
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
                and (j.delegation_id is null or dp.delegation_id is null or j.delegation_id = dp.delegation_id)
                and not exists (select 1 from delivery_job_declines x where x.job_id = j.id and x.driver_id = me)))
       and not public.is_blocked_pair(me, j.requester_id)
     order by j.direct desc, coalesce(j.scheduled_at, j.created_at) asc
     limit 50;
end $$;
