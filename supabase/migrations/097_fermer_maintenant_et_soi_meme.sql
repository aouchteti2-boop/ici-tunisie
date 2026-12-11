-- 1) « Fermer maintenant » : le commerçant ferme sa boutique à la main jusqu'à une heure donnée (ou jusqu'à ce qu'il rouvre)
alter table public.professional_profiles add column if not exists closed_until timestamptz;

create or replace function public.set_shop_closed(p_until timestamptz)
returns timestamptz
language plpgsql
security definer
set search_path to 'public'
as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  if p_until is not null and (p_until <= now() or p_until > now() + interval '30 days') then
    raise exception 'Heure de réouverture invalide.';
  end if;
  update professional_profiles set closed_until = p_until where user_id = me;
  if not found then raise exception 'Boutique introuvable.'; end if;
  return p_until;
end $$;
revoke all on function public.set_shop_closed(timestamptz) from public, anon;
grant execute on function public.set_shop_closed(timestamptz) to authenticated;

-- « Ouvert maintenant » tient compte de la fermeture manuelle (recherche, produits, autour de moi)
do $$
declare d text; f text;
begin
  foreach f in array array['search_professionals', 'find_products'] loop
    select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = f;
    if position('closed_until' in d) = 0 then
      d := replace(d, $r$and (now() at time zone 'Africa/Tunis')::time < r.end_time)$r$,
                      $r$and (now() at time zone 'Africa/Tunis')::time < r.end_time) and (p.closed_until is null or p.closed_until <= now())$r$);
      if position('closed_until' in d) = 0 then raise exception 'motif introuvable dans %', f; end if;
      execute d;
    end if;
  end loop;
  select pg_get_functiondef('public.open_now_near'::regproc) into d;
  if position('closed_until' in d) = 0 then
    d := replace(d, 'where pp.latitude is not null', 'where (pp.closed_until is null or pp.closed_until <= now()) and pp.latitude is not null');
    if position('closed_until' in d) = 0 then raise exception 'motif introuvable dans open_now_near'; end if;
    execute d;
  end if;
end $$;

-- 2) Mode client : on ne commande / réserve / demande pas chez soi-même ; boutique fermée à la main = pas de commande
create or replace function public.guard_not_self_order()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.client_id = new.commerce_id then
    raise exception 'Tu ne peux pas commander dans ta propre boutique.';
  end if;
  if tg_table_name = 'commerce_orders' and exists (
       select 1 from professional_profiles where user_id = new.commerce_id and closed_until > now()) then
    raise exception 'Cette boutique est fermée pour le moment.';
  end if;
  return new;
end $$;
drop trigger if exists trg_not_self_order on public.commerce_orders;
create trigger trg_not_self_order before insert on public.commerce_orders
  for each row execute function public.guard_not_self_order();
drop trigger if exists trg_not_self_booking on public.commerce_bookings;
create trigger trg_not_self_booking before insert on public.commerce_bookings
  for each row execute function public.guard_not_self_order();

create or replace function public.guard_not_self_pro_booking()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.client_id = new.professional_id then
    raise exception 'Tu ne peux pas réserver tes propres services.';
  end if;
  return new;
end $$;
drop trigger if exists trg_not_self_pro_booking on public.bookings;
create trigger trg_not_self_pro_booking before insert on public.bookings
  for each row execute function public.guard_not_self_pro_booking();

-- Une demande de devis n'est jamais envoyée à son propre auteur (on l'ignore sans bloquer les autres)
create or replace function public.skip_self_assignment()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if exists (select 1 from requests where id = new.request_id and client_id = new.professional_id) then
    return null;
  end if;
  return new;
end $$;
drop trigger if exists trg_skip_self_assignment on public.request_assignments;
create trigger trg_skip_self_assignment before insert on public.request_assignments
  for each row execute function public.skip_self_assignment();
