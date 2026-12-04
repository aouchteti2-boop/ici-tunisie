-- 076 : Parrainage boutique réactivé, version anti-abus.
-- Avant : 100 points tout de suite à la saisie du code (désactivé en 062 car farmable),
--         et un code ne servait qu'une seule fois.
-- Maintenant : un code sert à plusieurs amis ; chaque client ne peut être parrainé qu'une fois
-- par boutique, seulement s'il n'y a jamais commandé ; les 100 points (chacun) arrivent quand
-- la PREMIÈRE commande de l'ami dans cette boutique est terminée (status = completed).
-- Plafond : 30 parrainages récompensés par parrain et par boutique.

create table if not exists public.commerce_referral_uses (
  id uuid primary key default gen_random_uuid(),
  referral_id uuid not null references public.commerce_referrals(id) on delete cascade,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  referred_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'rewarded', 'cancelled')),
  order_id uuid references public.commerce_orders(id) on delete set null,
  created_at timestamptz not null default now(),
  rewarded_at timestamptz,
  unique (commerce_id, referred_id)
);
alter table public.commerce_referral_uses enable row level security;
drop policy if exists "parrainage utilisations: lecture" on public.commerce_referral_uses;
create policy "parrainage utilisations: lecture" on public.commerce_referral_uses
  for select to authenticated using (
    referred_id = (select auth.uid())
    or exists (select 1 from public.commerce_referrals r where r.id = referral_id and r.referrer_id = (select auth.uid()))
  );
create index if not exists commerce_referral_uses_ref_idx on public.commerce_referral_uses(referral_id);

-- Ajout de points (même barème de niveaux que le reste de la fidélité)
create or replace function public.loyalty_add_points(p_commerce uuid, p_client uuid, p_points int)
returns void language sql security definer set search_path = public as $$
  insert into public.commerce_loyalty_accounts (commerce_id, client_id, points, lifetime_points)
  values (p_commerce, p_client, p_points, p_points)
  on conflict (commerce_id, client_id) do update
    set points = public.commerce_loyalty_accounts.points + p_points,
        lifetime_points = public.commerce_loyalty_accounts.lifetime_points + p_points,
        tier = case
          when public.commerce_loyalty_accounts.lifetime_points + p_points >= 2000 then 'gold'
          when public.commerce_loyalty_accounts.lifetime_points + p_points >= 500 then 'silver'
          else 'bronze' end,
        updated_at = now();
$$;
revoke all on function public.loyalty_add_points(uuid, uuid, int) from public, anon, authenticated;

drop function if exists public.apply_commerce_referral(uuid, text);
-- Renvoie : ok | invalid | self | already | not_new | limit
create or replace function public.apply_commerce_referral(p_commerce uuid, p_code text)
returns text language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  r public.commerce_referrals%rowtype;
begin
  if uid is null then raise exception 'not_authenticated'; end if;
  if p_code is null or btrim(p_code) = '' then return 'invalid'; end if;
  select * into r from public.commerce_referrals
   where commerce_id = p_commerce and code = upper(btrim(p_code));
  if not found or r.status = 'cancelled' then return 'invalid'; end if;
  if r.referrer_id = uid then return 'self'; end if;
  if exists (select 1 from public.commerce_referral_uses where commerce_id = p_commerce and referred_id = uid) then
    return 'already';
  end if;
  if exists (select 1 from public.commerce_orders where commerce_id = p_commerce and client_id = uid
              and status not in ('rejected', 'cancelled')) then
    return 'not_new';
  end if;
  if (select count(*) from public.commerce_referral_uses where referral_id = r.id and status <> 'cancelled') >= 30 then
    return 'limit';
  end if;
  insert into public.commerce_referral_uses (referral_id, commerce_id, referred_id) values (r.id, p_commerce, uid);
  return 'ok';
end $$;
revoke all on function public.apply_commerce_referral(uuid, text) from public, anon;
grant execute on function public.apply_commerce_referral(uuid, text) to authenticated;

-- État du parrainage pour l'écran de commande
create or replace function public.my_referral_info(p_commerce uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'rewarded', (select count(*) from public.commerce_referral_uses u join public.commerce_referrals r on r.id = u.referral_id
                  where r.referrer_id = auth.uid() and r.commerce_id = p_commerce and u.status = 'rewarded'),
    'pending', (select count(*) from public.commerce_referral_uses u join public.commerce_referrals r on r.id = u.referral_id
                  where r.referrer_id = auth.uid() and r.commerce_id = p_commerce and u.status = 'pending'),
    'my_use', (select u.status from public.commerce_referral_uses u
                where u.commerce_id = p_commerce and u.referred_id = auth.uid())
  );
$$;
revoke all on function public.my_referral_info(uuid) from public, anon;
grant execute on function public.my_referral_info(uuid) to authenticated;

-- Récompense à la première commande terminée de l'ami
create or replace function public.trg_referral_reward()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  u public.commerce_referral_uses%rowtype;
  ref uuid;
begin
  if new.status <> 'completed' or old.status = 'completed' or new.client_id is null then return new; end if;
  select * into u from public.commerce_referral_uses
   where commerce_id = new.commerce_id and referred_id = new.client_id and status = 'pending'
   for update;
  if not found then return new; end if;
  select referrer_id into ref from public.commerce_referrals where id = u.referral_id;
  update public.commerce_referral_uses set status = 'rewarded', rewarded_at = now(), order_id = new.id where id = u.id;
  update public.commerce_referrals set status = 'qualified', qualified_at = coalesce(qualified_at, now()) where id = u.referral_id;
  perform public.loyalty_add_points(new.commerce_id, new.client_id, 100);
  if ref is not null then perform public.loyalty_add_points(new.commerce_id, ref, 100); end if;
  perform public.notify(new.client_id, 'loyalty_referral', jsonb_build_object('commerce_id', new.commerce_id, 'points', 100));
  if ref is not null then
    perform public.notify(ref, 'loyalty_referral', jsonb_build_object('commerce_id', new.commerce_id, 'points', 100));
  end if;
  return new;
end $$;
drop trigger if exists commerce_order_referral_reward on public.commerce_orders;
create trigger commerce_order_referral_reward after update of status on public.commerce_orders
  for each row execute function public.trg_referral_reward();

-- Une commande annulée/refusée avant la fin ne bloque pas : l'utilisation reste « pending »
-- jusqu'à une commande terminée.
