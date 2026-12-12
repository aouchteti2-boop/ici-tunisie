-- 106 : appels — ligne occupée, historique, blocage, statistiques admin
alter table public.lena_calls add column if not exists alive_at timestamptz;

-- L'écran d'appel signale toutes les 20 s qu'il est encore ouvert
create or replace function public.call_ping(p_call uuid) returns void
language sql security definer set search_path = public as $$
  update lena_calls set alive_at = now()
   where id = p_call and (caller = auth.uid() or callee = auth.uid()) and status in ('ringing', 'accepted');
$$;

-- Quelqu'un est déjà en appel (qui sonne depuis moins de 60 s, ou en cours et vivant)
create or replace function public.in_call(p_user uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from lena_calls c
                  where (c.caller = p_user or c.callee = p_user)
                    and ((c.status = 'ringing' and c.created_at > now() - interval '60 seconds')
                      or (c.status = 'accepted' and coalesce(c.alive_at, c.answered_at) > now() - interval '50 seconds')))
$$;

create or replace function public.call_start(p_callee uuid, p_context text default null) returns uuid
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid(); cid uuid; nm text;
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  if not public.can_call(me, p_callee) then raise exception 'Appel impossible avec ce compte.'; end if;
  if (select count(*) from lena_calls where caller = me and created_at > now() - interval '1 hour') >= 30 then
    raise exception 'Trop d''appels en une heure. Réessaie plus tard.';
  end if;
  -- appels restés « en train de sonner » ou abandonnés : on les ferme
  update lena_calls set status = 'missed', ended_at = now() where status = 'ringing' and created_at < now() - interval '90 seconds';
  update lena_calls set status = 'ended', ended_at = coalesce(alive_at, answered_at, now())
   where status = 'accepted' and coalesce(alive_at, answered_at) < now() - interval '2 minutes';
  if public.in_call(p_callee) then raise exception 'BUSY'; end if;
  insert into lena_calls (caller, callee, context, alive_at) values (me, p_callee, left(p_context, 120), now()) returning id into cid;
  select coalesce(nullif(btrim(pp.business_name), ''), btrim(coalesce(pr.first_name, '') || ' ' || coalesce(left(pr.last_name, 1) || '.', '')))
    into nm from profiles pr left join professional_profiles pp on pp.user_id = pr.id where pr.id = me;
  perform public.notify(p_callee, 'call_incoming', jsonb_build_object('call_id', cid, 'from', nm, 'context', p_context));
  return cid;
end $$;

-- Historique de mes appels
create or replace function public.my_calls(p_limit int default 60) returns table (
  id uuid, other_id uuid, other_name text, outgoing boolean, status text,
  created_at timestamptz, seconds int, blocked boolean, can_call boolean)
language sql stable security definer set search_path = public as $$
  select c.id, o.oid,
         coalesce(nullif(btrim(pp.business_name), ''), nullif(btrim(coalesce(pr.first_name, '') || ' ' || coalesce(left(pr.last_name, 1) || '.', '')), ''), 'Lena'),
         c.caller = auth.uid(), c.status, c.created_at,
         case when c.answered_at is not null
              then greatest(0, extract(epoch from (coalesce(c.ended_at, c.alive_at, c.answered_at) - c.answered_at)))::int end,
         exists (select 1 from user_blocks b where b.blocker_id = auth.uid() and b.blocked_id = o.oid),
         public.can_call(auth.uid(), o.oid)
    from lena_calls c
    cross join lateral (select case when c.caller = auth.uid() then c.callee else c.caller end as oid) o
    left join profiles pr on pr.id = o.oid
    left join professional_profiles pp on pp.user_id = o.oid
   where c.caller = auth.uid() or c.callee = auth.uid()
   order by c.created_at desc
   limit least(greatest(coalesce(p_limit, 60), 1), 200)
$$;

-- Bloquer / débloquer quelqu'un (plus d'appels ni de messages entre vous)
create or replace function public.set_user_block(p_user uuid, p_block boolean) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p_user is null or p_user = auth.uid() then raise exception 'Action impossible.'; end if;
  if p_block then
    insert into user_blocks (blocker_id, blocked_id) select auth.uid(), p_user
     where not exists (select 1 from user_blocks where blocker_id = auth.uid() and blocked_id = p_user);
  else
    delete from user_blocks where blocker_id = auth.uid() and blocked_id = p_user;
  end if;
  return p_block;
end $$;

-- Admin : appels par jour (14 derniers jours)
create or replace function public.admin_calls_stats() returns table (
  day date, total int, answered int, missed int, declined int, failed int, avg_seconds int)
language plpgsql security definer set search_path = public as $$
begin
  perform public.admin_begin('dashboard', false);
  return query
  select (c.created_at at time zone 'Africa/Tunis')::date d,
         count(*)::int,
         count(*) filter (where c.answered_at is not null)::int,
         count(*) filter (where c.status = 'missed')::int,
         count(*) filter (where c.status = 'declined')::int,
         count(*) filter (where c.status = 'failed')::int,
         coalesce(avg(extract(epoch from (coalesce(c.ended_at, c.alive_at) - c.answered_at)))
                    filter (where c.answered_at is not null and coalesce(c.ended_at, c.alive_at) is not null), 0)::int
    from lena_calls c
   where c.created_at > now() - interval '14 days'
   group by 1 order by 1 desc;
end $$;

revoke all on function public.in_call(uuid) from public, anon, authenticated;
grant execute on function public.call_ping(uuid), public.my_calls(int), public.set_user_block(uuid, boolean), public.admin_calls_stats() to authenticated;
revoke execute on function public.call_ping(uuid), public.my_calls(int), public.set_user_block(uuid, boolean), public.admin_calls_stats() from anon;
