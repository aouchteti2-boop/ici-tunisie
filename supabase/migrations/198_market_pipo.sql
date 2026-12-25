-- 198 : Pipo, la mascotte qui accompagne le commerçant (premiers pas, série de jours, objectif de la semaine, badges)
create table if not exists mk.pipo_days (merchant_id uuid not null references mk.merchants(id) on delete cascade, day date not null, primary key (merchant_id, day));
create table if not exists mk.pipo_state (merchant_id uuid primary key references mk.merchants(id) on delete cascade, weekly_goal int not null default 5 check (weekly_goal between 1 and 500), streak_warned date);
create table if not exists mk.pipo_badges (merchant_id uuid not null references mk.merchants(id) on delete cascade, badge text not null, earned_at timestamptz not null default now(), seen boolean not null default false, primary key (merchant_id, badge));
alter table mk.pipo_days enable row level security; alter table mk.pipo_state enable row level security; alter table mk.pipo_badges enable row level security;

-- commandes qui comptent comme une vente (pas annulées, refusées ni expirées)
create or replace function mk.pipo_sale(st text) returns boolean language sql immutable set search_path = pg_catalog, pg_temp as
$$ select st !~ '^(cancel|refus|reject|expir|declin)' $$;

-- Série de jours (jours consécutifs où le commerçant a ouvert LENA, jusqu'à aujourd'hui ou hier)
create or replace function mk.pipo_streak(m uuid) returns int language plpgsql stable set search_path = mk, public as $$
declare d date := (now() at time zone 'Africa/Tunis')::date; n int := 0;
begin
  if not exists (select 1 from mk.pipo_days where merchant_id = m and day = d) then d := d - 1; end if;
  while exists (select 1 from mk.pipo_days where merchant_id = m and day = d) loop n := n + 1; d := d - 1; end loop;
  return n;
end $$;

create or replace function public.mk_pipo_merchant() returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); m mk.merchants; today date := (now() at time zone 'Africa/Tunis')::date;
  wk date := date_trunc('week', (now() at time zone 'Africa/Tunis'))::date;
  n_prod int; n_sales int; n_week int; n_rev int; n_visits int; streak int; goal int; steps jsonb; b text; newb jsonb;
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  select * into m from mk.merchants where id = mid;
  insert into mk.pipo_days values (mid, today) on conflict do nothing;
  insert into mk.pipo_state (merchant_id) values (mid) on conflict do nothing;
  select weekly_goal into goal from mk.pipo_state where merchant_id = mid;
  select count(*) into n_prod from mk.products where merchant_id = mid and active and not coalesce(admin_hidden, false);
  select count(*) filter (where mk.pipo_sale(status)), count(*) filter (where mk.pipo_sale(status) and (created_at at time zone 'Africa/Tunis')::date >= wk)
    into n_sales, n_week from mk.orders where merchant_id = mid;
  select count(*) into n_rev from mk.reviews where merchant_id = mid and hidden_at is null;
  select coalesce(sum(visits), 0) into n_visits from mk.site_stats where merchant_id = mid;
  streak := mk.pipo_streak(mid);
  steps := jsonb_build_array(
    jsonb_build_object('k', 'logo', 'done', m.logo_path is not null),
    jsonb_build_object('k', 'products', 'done', n_prod >= 3, 'n', least(n_prod, 3), 'of', 3),
    jsonb_build_object('k', 'site', 'done', m.site is not null),
    jsonb_build_object('k', 'share', 'done', n_visits > 0),
    jsonb_build_object('k', 'sale', 'done', n_sales > 0));
  -- badges gagnés (une seule fois chacun)
  foreach b in array array[
      case when n_prod >= 3 then 'products3' end, case when n_sales >= 1 then 'sale1' end, case when n_sales >= 10 then 'sale10' end,
      case when n_sales >= 50 then 'sale50' end, case when n_sales >= 100 then 'sale100' end, case when n_rev >= 5 then 'reviews5' end,
      case when streak >= 7 then 'streak7' end, case when streak >= 30 then 'streak30' end,
      case when n_week >= goal then 'goal_' || to_char(wk, 'IYYY-IW') end] loop
    if b is not null then insert into mk.pipo_badges (merchant_id, badge) values (mid, b) on conflict do nothing; end if;
  end loop;
  select coalesce(jsonb_agg(badge order by earned_at), '[]') into newb from mk.pipo_badges where merchant_id = mid and not seen;
  return jsonb_build_object('steps', steps, 'onboarded', not exists (select 1 from jsonb_array_elements(steps) s where not (s->>'done')::boolean),
    'streak', streak, 'goal', goal, 'week', n_week, 'sales', n_sales,
    'badges', (select coalesce(jsonb_agg(badge order by earned_at), '[]') from mk.pipo_badges where merchant_id = mid and badge not like 'goal\_%'),
    'goals_won', (select count(*) from mk.pipo_badges where merchant_id = mid and badge like 'goal\_%'),
    'new', newb);
end $$;

create or replace function public.mk_pipo_seen() returns void language sql security definer set search_path = mk, public as
$$ update mk.pipo_badges set seen = true where merchant_id = mk.my_merchant() and not seen $$;

create or replace function public.mk_pipo_goal(p_goal int) returns int language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant();
begin
  if mid is null then raise exception 'Boutique introuvable.'; end if;
  if p_goal is null or p_goal not between 1 and 500 then raise exception 'Objectif entre 1 et 500 commandes.'; end if;
  insert into mk.pipo_state (merchant_id, weekly_goal) values (mid, p_goal) on conflict (merchant_id) do update set weekly_goal = excluded.weekly_goal;
  return p_goal;
end $$;

revoke execute on function public.mk_pipo_merchant(), public.mk_pipo_seen(), public.mk_pipo_goal(int) from public, anon;
grant execute on function public.mk_pipo_merchant(), public.mk_pipo_seen(), public.mk_pipo_goal(int) to authenticated;

-- Rappel du soir : série d'au moins 3 jours, pas encore ouvert aujourd'hui → Pipo prévient (une fois par jour)
create or replace function mk.pipo_streak_tick() returns int language plpgsql security definer set search_path = mk, public as $$
declare r record; today date := (now() at time zone 'Africa/Tunis')::date; n int := 0; s int;
begin
  for r in select m.id, m.owner_id from mk.merchants m
           where m.status = 'approved' and not coalesce(m.is_demo, false)
             and exists (select 1 from mk.pipo_days d where d.merchant_id = m.id and d.day = today - 1)
             and not exists (select 1 from mk.pipo_days d where d.merchant_id = m.id and d.day = today)
             and not exists (select 1 from mk.pipo_state p where p.merchant_id = m.id and p.streak_warned = today) loop
    s := mk.pipo_streak(r.id);
    continue when s < 3;
    perform mk.notify(r.owner_id, 'pipo_streak', jsonb_build_object('days', s));
    insert into mk.pipo_state (merchant_id, streak_warned) values (r.id, today) on conflict (merchant_id) do update set streak_warned = today;
    n := n + 1;
  end loop;
  return n;
end $$;
select cron.schedule('lena-mk-pipo-streak', '7 19 * * *', $c$select mk.pipo_streak_tick()$c$);
