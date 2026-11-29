-- 046 — Offres de la 7ouma : notification aux clients de la zone quand un commerce publie une offre flash
--        ou quand une promo est validée, + un résumé quotidien « Nouveau dans ta 7ouma ».
-- Respecte le réglage « promotions_nearby » (notification_preferences) et limite le nombre d'envois.
-- Peut être relancé sans risque.

-- ===== 1. Zone du client (copiée depuis le téléphone quand il choisit sa zone) =====
create table if not exists public.client_zones (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  governorate_id smallint not null,
  delegation_id integer,
  updated_at timestamptz not null default now()
);
create index if not exists client_zones_zone_idx on public.client_zones (governorate_id, delegation_id);
alter table public.client_zones enable row level security;
drop policy if exists "zone: le propriétaire" on public.client_zones;
create policy "zone: le propriétaire" on public.client_zones for select to authenticated using (user_id = auth.uid());

create or replace function public.set_my_zone(p_governorate smallint, p_delegation integer) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return; end if;
  if p_governorate is null then
    delete from client_zones where user_id = auth.uid();
  else
    insert into client_zones (user_id, governorate_id, delegation_id) values (auth.uid(), p_governorate, p_delegation)
    on conflict (user_id) do update set governorate_id = excluded.governorate_id,
                                        delegation_id = excluded.delegation_id, updated_at = now();
  end if;
end $$;
revoke execute on function public.set_my_zone(smallint, integer) from public, anon;
grant execute on function public.set_my_zone(smallint, integer) to authenticated;

-- Réglage « Offres de ma 7ouma » (oui / non) en un geste
create or replace function public.set_offers_nearby(p_on boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return; end if;
  insert into notification_preferences (user_id, promotions_nearby) values (auth.uid(), coalesce(p_on, true))
  on conflict (user_id) do update set promotions_nearby = excluded.promotions_nearby, updated_at = now();
end $$;
revoke execute on function public.set_offers_nearby(boolean) from public, anon;
grant execute on function public.set_offers_nearby(boolean) to authenticated;

create or replace function public.my_offers_nearby() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select promotions_nearby from notification_preferences where user_id = auth.uid()), true)
$$;
grant execute on function public.my_offers_nearby() to authenticated;

-- ===== 2. Prévenir les clients de la zone d'un commerce / pro =====
-- Au plus 2 notifications « offre près de chez vous » par client et par jour, une seule par commerce et par jour,
-- au plus 500 clients par offre.
create or replace function public.notify_zone_offer(p_owner uuid, p_kind text, p_title text, p_offer uuid) returns integer
language plpgsql security definer set search_path = public as $$
declare
  p public.professional_profiles%rowtype;
  r record;
  n integer := 0;
  today timestamptz := date_trunc('day', now() at time zone 'Africa/Tunis') at time zone 'Africa/Tunis';
begin
  select * into p from professional_profiles where user_id = p_owner;
  if not found or p.governorate_id is null then return 0; end if;
  for r in
    select z.user_id
      from client_zones z
      join profiles pr on pr.id = z.user_id and pr.role <> 'professional' and pr.is_active
      left join notification_preferences np on np.user_id = z.user_id
     where z.user_id <> p_owner
       and coalesce(np.promotions_nearby, true)
       and (z.governorate_id = p.governorate_id
            or exists (select 1 from professional_areas a where a.user_id = p_owner and a.governorate_id = z.governorate_id))
       and (z.delegation_id is null or p.delegation_id is null or z.delegation_id = p.delegation_id
            or exists (select 1 from professional_areas a where a.user_id = p_owner
                        and a.governorate_id = z.governorate_id and (a.delegation_id is null or a.delegation_id = z.delegation_id)))
       and (select count(*) from notifications x
             where x.user_id = z.user_id and x.kind in ('offer_nearby', 'flash_offer') and x.created_at >= today) < 2
       and not exists (select 1 from notifications x
                        where x.user_id = z.user_id and x.kind in ('offer_nearby', 'flash_offer')
                          and x.data->>'owner_id' = p_owner::text and x.created_at >= today)
     limit 500
  loop
    perform public.notify(r.user_id, 'offer_nearby',
      jsonb_build_object('owner_id', p_owner, 'offer_id', p_offer, 'business', p.business_name,
                         'title', p_title, 'offer_kind', p_kind));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.notify_zone_offer(uuid, text, text, uuid) from public, anon, authenticated;

-- Offre flash publiée → les clients de la zone (en plus des clients qui ont ce commerce en favori)
create or replace function public.trg_flash_offer_zone() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.notify_zone_offer(new.owner_id, 'flash', new.title, new.id);
  return new;
exception when others then
  return new;
end $$;
drop trigger if exists flash_offer_zone on public.flash_offers;
create trigger flash_offer_zone after insert on public.flash_offers
  for each row execute function public.trg_flash_offer_zone();

-- Promo validée par l'administration → les clients de la zone
create or replace function public.trg_promotion_zone() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'approved' and old.status is distinct from 'approved' then
    perform public.notify_zone_offer(new.owner_id, 'promo', new.title, new.id);
  end if;
  return new;
exception when others then
  return new;
end $$;
drop trigger if exists promotion_zone on public.promotions;
create trigger promotion_zone after update of status on public.promotions
  for each row execute function public.trg_promotion_zone();

-- ===== 3. Résumé quotidien « Nouveau dans ta 7ouma » (10 h) =====
create or replace function public.send_daily_zone_digest() returns integer
language plpgsql security definer set search_path = public as $$
declare r record; n integer := 0; cnt integer;
begin
  for r in
    select z.* from client_zones z
      join profiles pr on pr.id = z.user_id and pr.role <> 'professional' and pr.is_active
      left join notification_preferences np on np.user_id = z.user_id
     where coalesce(np.promotions_nearby, true)
       -- pas de résumé si une offre lui a déjà été envoyée ces 12 dernières heures
       and not exists (select 1 from notifications x where x.user_id = z.user_id
                        and x.kind in ('offer_nearby', 'flash_offer', 'daily_digest') and x.created_at > now() - interval '12 hours')
  loop
    select count(*) into cnt from (
      select f.owner_id from flash_offers f join professional_profiles p on p.user_id = f.owner_id
       where f.created_at > now() - interval '24 hours' and f.ends_at > now() and public.pro_is_public(f.owner_id)
         and p.governorate_id = r.governorate_id and (r.delegation_id is null or p.delegation_id is null or p.delegation_id = r.delegation_id)
      union all
      select pm.owner_id from promotions pm join professional_profiles p on p.user_id = pm.owner_id
       where pm.status = 'approved' and pm.reviewed_at > now() - interval '24 hours' and pm.ends_at >= public.tn_today()
         and p.governorate_id = r.governorate_id and (r.delegation_id is null or p.delegation_id is null or p.delegation_id = r.delegation_id)
    ) x;
    if cnt > 0 then
      perform public.notify(r.user_id, 'daily_digest', jsonb_build_object('count', cnt));
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
revoke execute on function public.send_daily_zone_digest() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(jobid) from cron.job where jobname = 'houmti-daily-digest';
    perform cron.schedule('houmti-daily-digest', '0 9 * * *', 'select public.send_daily_zone_digest()');
  end if;
end $$;
