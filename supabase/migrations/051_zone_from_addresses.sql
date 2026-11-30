-- 051 : les offres de la 7ouma arrivent aussi aux clients qui n'ont pas encore choisi leur zone dans l'app
--       (on prend la zone de leur adresse), et une promo publiée directement « approuvée » prévient aussi.

-- Zone ← adresse (si le client n'a pas de zone)
insert into public.client_zones (user_id, governorate_id, delegation_id)
select distinct on (a.user_id) a.user_id, a.governorate_id, a.delegation_id
  from public.addresses a
  join public.profiles p on p.id = a.user_id and p.role = 'client'
 order by a.user_id, a.is_default desc, a.created_at desc
on conflict (user_id) do nothing;

create or replace function public.trg_address_zone() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into client_zones (user_id, governorate_id, delegation_id)
  values (new.user_id, new.governorate_id, new.delegation_id)
  on conflict (user_id) do nothing;
  return new;
exception when others then
  return new;
end $$;
revoke execute on function public.trg_address_zone() from public, anon, authenticated;
drop trigger if exists address_zone on public.addresses;
create trigger address_zone after insert on public.addresses
  for each row execute function public.trg_address_zone();

-- Promo : prévenir aussi quand elle est créée déjà approuvée
create or replace function public.trg_promotion_zone() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.status = 'approved' and (tg_op = 'INSERT' or old.status is distinct from 'approved') then
    perform public.notify_zone_offer(new.owner_id, 'promo', new.title, new.id);
  end if;
  return new;
exception when others then
  return new;
end $$;
revoke execute on function public.trg_promotion_zone() from public, anon, authenticated;
drop trigger if exists promotion_zone on public.promotions;
create trigger promotion_zone after insert or update of status on public.promotions
  for each row execute function public.trg_promotion_zone();

-- Ne plus effacer la zone quand un téléphone n'en a pas choisi
create or replace function public.set_my_zone(p_governorate smallint, p_delegation integer)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null or p_governorate is null then return; end if;
  insert into client_zones (user_id, governorate_id, delegation_id) values (auth.uid(), p_governorate, p_delegation)
  on conflict (user_id) do update set governorate_id = excluded.governorate_id,
                                      delegation_id = excluded.delegation_id, updated_at = now();
end $$;
revoke execute on function public.set_my_zone(smallint, integer) from public, anon;
grant execute on function public.set_my_zone(smallint, integer) to authenticated;

-- Plus de limite par jour : chaque nouvelle offre de la 7ouma est envoyée (une seule fois par offre)
create or replace function public.notify_zone_offer(p_owner uuid, p_kind text, p_title text, p_offer uuid) returns integer
language plpgsql security definer set search_path = public as $$
declare
  p public.professional_profiles%rowtype;
  r record;
  n integer := 0;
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
       and not exists (select 1 from notifications x
                        where x.user_id = z.user_id and x.kind in ('offer_nearby', 'flash_offer')
                          and x.data->>'offer_id' = p_offer::text)
     limit 2000
  loop
    perform public.notify(r.user_id, 'offer_nearby',
      jsonb_build_object('owner_id', p_owner, 'offer_id', p_offer, 'business', p.business_name,
                         'title', p_title, 'offer_kind', p_kind));
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.notify_zone_offer(uuid, text, text, uuid) from public, anon, authenticated;
