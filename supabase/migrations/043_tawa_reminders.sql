-- 043 — Houmti Tawa (disponibilité des produits en temps réel) + Mes rappels (auto / maison)
-- Peut être relancé sans risque.

-- ===== 1. Houmti Tawa : chaque produit a un état simple =====
alter table public.commerce_products add column if not exists availability text not null default 'available';
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'commerce_products_availability_check') then
    alter table public.commerce_products add constraint commerce_products_availability_check
      check (availability in ('available', 'limited', 'out'));
  end if;
end $$;

-- Le commerçant change l'état d'un produit en un geste
create or replace function public.set_product_availability(p_product uuid, p_state text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_state not in ('available', 'limited', 'out') then raise exception 'État inconnu.'; end if;
  update commerce_products set availability = p_state, updated_at = now()
   where id = p_product and commerce_id = auth.uid();
  if not found then raise exception 'Produit introuvable.'; end if;
end $$;
revoke execute on function public.set_product_availability(uuid, text) from public, anon;
grant execute on function public.set_product_availability(uuid, text) to authenticated;

-- Houmti Find renvoie aussi l'état (les produits « Non disponible » passent en dernier)
drop function if exists public.find_products(text, double precision, double precision, integer);
create function public.find_products(p_q text, p_lat double precision default null, p_lng double precision default null, p_limit integer default 30)
returns table (product_id uuid, title text, price numeric, image_path text, in_stock boolean,
               commerce_id uuid, business_name text, open_now boolean, distance_km numeric, availability text)
language sql stable security definer set search_path = public as $$
  with q as (select btrim(coalesce(p_q, '')) as t)
  select cp.id, cp.title,
         coalesce((select min(v.price) from commerce_product_variants v where v.product_id = cp.id and v.is_active), cp.price),
         cp.image_path,
         (cp.availability <> 'out' and (coalesce(cp.stock, 1) > 0
           or exists (select 1 from commerce_product_variants v where v.product_id = cp.id and v.is_active and coalesce(v.stock, 1) > 0))),
         p.user_id, p.business_name,
         exists (select 1 from availability_rules r
                  where r.user_id = p.user_id
                    and r.weekday = extract(isodow from (now() at time zone 'Africa/Tunis'))::smallint
                    and (now() at time zone 'Africa/Tunis')::time >= r.start_time
                    and (now() at time zone 'Africa/Tunis')::time < r.end_time),
         case when p_lat is null or p_lng is null or coalesce(p.latitude, g.latitude) is null then null
              else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, g.latitude), coalesce(p.longitude, g.longitude))::numeric, 1) end,
         cp.availability
    from commerce_products cp
    join professional_profiles p on p.user_id = cp.commerce_id
    left join governorates g on g.id = p.governorate_id
    cross join q
   where char_length(q.t) >= 2 and cp.is_active and public.pro_is_public(p.user_id)
     and (cp.title ilike '%' || q.t || '%' or coalesce(cp.description, '') ilike '%' || q.t || '%'
          or exists (select 1 from commerce_product_variants v where v.product_id = cp.id and v.is_active and v.name ilike '%' || q.t || '%'))
   order by 5 desc, 9 asc nulls last, 3 asc
   limit least(greatest(p_limit, 1), 50)
$$;
grant execute on function public.find_products(text, double precision, double precision, integer) to authenticated;

-- ===== 2. Mes rappels (voiture, maison) =====
create table if not exists public.care_reminders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('oil_change', 'insurance', 'technical_visit', 'vignette', 'tires',
                                     'air_conditioner', 'water_heater', 'plumbing', 'other')),
  title text not null check (char_length(btrim(title)) between 2 and 80),
  due_date date not null,
  every_months integer check (every_months is null or every_months between 1 and 60),
  note text check (note is null or char_length(note) <= 300),
  notified_on date,
  created_at timestamptz not null default now()
);
create index if not exists care_reminders_user_idx on public.care_reminders (user_id, due_date);
alter table public.care_reminders enable row level security;
drop policy if exists "rappels: le propriétaire" on public.care_reminders;
create policy "rappels: le propriétaire" on public.care_reminders for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- « C'est fait » : le rappel passe à la prochaine échéance (ou disparaît s'il ne se répète pas)
create or replace function public.care_reminder_done(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
declare r public.care_reminders%rowtype;
begin
  select * into r from care_reminders where id = p_id and user_id = auth.uid() for update;
  if not found then raise exception 'Rappel introuvable.'; end if;
  if r.every_months is null then
    delete from care_reminders where id = p_id;
  else
    update care_reminders
       set due_date = greatest(r.due_date, public.tn_today()) + make_interval(months => r.every_months),
           notified_on = null
     where id = p_id;
  end if;
end $$;
revoke execute on function public.care_reminder_done(uuid) from public, anon;
grant execute on function public.care_reminder_done(uuid) to authenticated;

-- Chaque matin : prévenir 7 jours avant et le jour même (une notification par rappel et par jour au maximum)
create or replace function public.send_care_reminders() returns integer
language plpgsql security definer set search_path = public as $$
declare r record; n integer := 0; today date := public.tn_today();
begin
  for r in
    select * from care_reminders
     where (due_date = today or due_date = today + 7)
       and (notified_on is null or notified_on < today)
  loop
    perform public.notify(r.user_id, 'care_reminder',
      jsonb_build_object('reminder_id', r.id, 'title', r.title, 'kind', r.kind, 'due_date', r.due_date,
                         'days', r.due_date - today));
    update care_reminders set notified_on = today where id = r.id;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.send_care_reminders() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'houmti-care-reminders';
    perform cron.schedule('houmti-care-reminders', '0 7 * * *', 'select public.send_care_reminders()');
  end if;
end $$;
