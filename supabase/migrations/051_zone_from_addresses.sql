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
