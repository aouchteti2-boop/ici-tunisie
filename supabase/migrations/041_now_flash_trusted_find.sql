-- 041 — Houmti Now (disponible maintenant), Houmti Flash (offres de quelques heures),
--        Mes pros de confiance (refaire en 1 clic), Houmti Find (trouver un produit près de moi)
-- Peut être relancé sans risque.

-- ===== 1. Houmti Now =====
-- Table à part (la fiche pro a ses propres contrôles à chaque modification)
create table if not exists public.pro_available_now (
  user_id uuid primary key references public.professional_profiles(user_id) on delete cascade,
  until_at timestamptz not null
);
alter table public.pro_available_now enable row level security;
drop policy if exists "dispo: lecture" on public.pro_available_now;
create policy "dispo: lecture" on public.pro_available_now for select to authenticated using (true);

-- Le pro / commerçant se déclare disponible pour 1 à 12 heures (0 = plus disponible)
create or replace function public.set_available_now(p_hours integer) returns timestamptz
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); until_at timestamptz;
begin
  if uid is null or not exists (select 1 from professional_profiles where user_id = uid) then
    raise exception 'Réservé aux professionnels.';
  end if;
  if coalesce(p_hours, 0) <= 0 then
    delete from pro_available_now where user_id = uid;
    return null;
  end if;
  until_at := now() + make_interval(hours => least(p_hours, 12));
  insert into pro_available_now (user_id, until_at) values (uid, until_at)
  on conflict (user_id) do update set until_at = excluded.until_at;
  return until_at;
end $$;
revoke execute on function public.set_available_now(integer) from public, anon;
grant execute on function public.set_available_now(integer) to authenticated;

create or replace function public.my_available_until() returns timestamptz
language sql stable security definer set search_path = public as $$
  select until_at from pro_available_now where user_id = auth.uid() and until_at > now()
$$;
grant execute on function public.my_available_until() to authenticated;

-- Identifiants des pros / commerces visibles et disponibles maintenant (filtre « Disponible tawa »)
create or replace function public.available_now_ids() returns uuid[]
language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(user_id), '{}') from pro_available_now
   where until_at > now() and public.pro_is_public(user_id)
$$;
grant execute on function public.available_now_ids() to authenticated;

-- ===== 2. Houmti Flash : offres courtes, visibles tout de suite =====
create table if not exists public.flash_offers (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 3 and 80),
  details text check (details is null or char_length(details) <= 200),
  ends_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index if not exists flash_offers_live_idx on public.flash_offers (ends_at desc);
alter table public.flash_offers enable row level security;
drop policy if exists "flash: lecture" on public.flash_offers;
create policy "flash: lecture" on public.flash_offers for select to authenticated
  using (owner_id = auth.uid() or (ends_at > now() and public.pro_is_public(owner_id)));

create or replace function public.create_flash_offer(p_title text, p_details text, p_hours integer) returns uuid
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); fid uuid; biz text; f record;
begin
  if uid is null or not public.pro_is_public(uid) then
    raise exception 'Votre fiche doit être approuvée et abonnée pour publier une offre.';
  end if;
  if (select count(*) from flash_offers where owner_id = uid and ends_at > now()) >= 3 then
    raise exception 'Maximum 3 offres flash en même temps.';
  end if;
  if (select count(*) from flash_offers where owner_id = uid and created_at > now() - interval '24 hours') >= 6 then
    raise exception 'Maximum 6 offres flash par jour.';
  end if;
  insert into flash_offers (owner_id, title, details, ends_at)
  values (uid, btrim(p_title), nullif(btrim(coalesce(p_details, '')), ''),
          now() + make_interval(hours => greatest(1, least(coalesce(p_hours, 3), 12))))
  returning id into fid;
  select business_name into biz from professional_profiles where user_id = uid;
  -- Les clients qui ont ce commerce / ce pro en favori sont prévenus (une fois par jour au maximum)
  for f in
    select fa.user_id from favorites fa
     where fa.professional_id = uid
       and not exists (select 1 from notifications n
                        where n.user_id = fa.user_id and n.kind = 'flash_offer'
                          and n.data->>'owner_id' = uid::text and n.created_at > now() - interval '20 hours')
  loop
    perform public.notify(f.user_id, 'flash_offer',
      jsonb_build_object('owner_id', uid, 'offer_id', fid, 'business', biz, 'title', btrim(p_title)));
  end loop;
  return fid;
end $$;
revoke execute on function public.create_flash_offer(text, text, integer) from public, anon;
grant execute on function public.create_flash_offer(text, text, integer) to authenticated;

create or replace function public.end_flash_offer(p_id uuid) returns void
language sql security definer set search_path = public as $$
  update flash_offers set ends_at = now() where id = p_id and owner_id = auth.uid() and ends_at > now()
$$;
revoke execute on function public.end_flash_offer(uuid) from public, anon;
grant execute on function public.end_flash_offer(uuid) to authenticated;

-- Offres flash en cours, les plus proches d'abord
create or replace function public.flash_offers_near(p_lat double precision default null, p_lng double precision default null, p_limit integer default 20)
returns table (id uuid, owner_id uuid, title text, details text, ends_at timestamptz, business_name text,
               account_kind text, photo_path text, cover_path text, distance_km numeric)
language sql stable security definer set search_path = public as $$
  select f.id, f.owner_id, f.title, f.details, f.ends_at, p.business_name, p.account_kind, p.photo_path, p.cover_path,
         case when p_lat is null or p_lng is null or coalesce(p.latitude, g.latitude) is null then null
              else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, g.latitude), coalesce(p.longitude, g.longitude))::numeric, 1) end
    from flash_offers f
    join professional_profiles p on p.user_id = f.owner_id
    left join governorates g on g.id = p.governorate_id
   where f.ends_at > now() and public.pro_is_public(f.owner_id)
   order by 10 asc nulls last, f.ends_at asc
   limit least(greatest(p_limit, 1), 50)
$$;
grant execute on function public.flash_offers_near(double precision, double precision, integer) to authenticated;

-- ===== 3. Mes pros de confiance : ceux qui m'ont déjà servi + mes favoris =====
create or replace function public.my_trusted_pros() returns table (
  professional_id uuid, account_kind text, times integer, last_at timestamptz, is_favorite boolean)
language sql stable security definer set search_path = public as $$
  with done as (
    select professional_id as pid, coalesce(updated_at, starts_at) as at from bookings
     where client_id = auth.uid() and status in ('completed', 'payment_pending', 'paid')
    union all
    select commerce_id, coalesce(completed_at, updated_at) from commerce_orders
     where client_id = auth.uid() and status = 'completed'
    union all
    select commerce_id, starts_at from commerce_bookings
     where client_id = auth.uid() and status = 'done'
  ), agg as (
    select pid, count(*)::integer as times, max(at) as last_at from done group by pid
  ), fav as (
    select professional_id as pid from favorites where user_id = auth.uid()
  )
  select p.user_id, p.account_kind, coalesce(a.times, 0), a.last_at, (f.pid is not null)
    from professional_profiles p
    left join agg a on a.pid = p.user_id
    left join fav f on f.pid = p.user_id
   where (a.pid is not null or f.pid is not null) and public.pro_is_public(p.user_id)
   order by coalesce(a.times, 0) desc, a.last_at desc nulls last
   limit 30
$$;
revoke execute on function public.my_trusted_pros() from public, anon;
grant execute on function public.my_trusted_pros() to authenticated;

-- ===== 4. Houmti Find : quel commerce proche a ce produit ? =====
create or replace function public.find_products(p_q text, p_lat double precision default null, p_lng double precision default null, p_limit integer default 30)
returns table (product_id uuid, title text, price numeric, image_path text, in_stock boolean,
               commerce_id uuid, business_name text, open_now boolean, distance_km numeric)
language sql stable security definer set search_path = public as $$
  with q as (select btrim(coalesce(p_q, '')) as t)
  select cp.id, cp.title,
         coalesce((select min(v.price) from commerce_product_variants v where v.product_id = cp.id and v.is_active), cp.price),
         cp.image_path,
         (coalesce(cp.stock, 1) > 0 or exists (select 1 from commerce_product_variants v where v.product_id = cp.id and v.is_active and coalesce(v.stock, 1) > 0)),
         p.user_id, p.business_name,
         exists (select 1 from availability_rules r
                  where r.user_id = p.user_id
                    and r.weekday = extract(isodow from (now() at time zone 'Africa/Tunis'))::smallint
                    and (now() at time zone 'Africa/Tunis')::time >= r.start_time
                    and (now() at time zone 'Africa/Tunis')::time < r.end_time),
         case when p_lat is null or p_lng is null or coalesce(p.latitude, g.latitude) is null then null
              else round(public.haversine_km(p_lat, p_lng, coalesce(p.latitude, g.latitude), coalesce(p.longitude, g.longitude))::numeric, 1) end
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
