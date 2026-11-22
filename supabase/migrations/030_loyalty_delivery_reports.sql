-- Niveaux de fidélité, parrainage, ETA de livraison et rapports administratifs.
-- À exécuter après 029_customer_and_merchant_experience.sql.

alter table public.commerce_loyalty_accounts
  add column if not exists lifetime_points integer not null default 0 check (lifetime_points >= 0),
  add column if not exists tier text not null default 'bronze'
    check (tier in ('bronze', 'silver', 'gold'));

alter table public.commerce_orders
  add column if not exists estimated_delivery_minutes integer
    check (estimated_delivery_minutes is null or estimated_delivery_minutes between 5 and 1440),
  add column if not exists eta_updated_at timestamptz,
  add column if not exists client_cancelled_at timestamptz;

create table if not exists public.commerce_referrals (
  id uuid primary key default gen_random_uuid(),
  referrer_id uuid not null references public.profiles(id) on delete cascade,
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  code text not null,
  referred_id uuid references public.profiles(id) on delete set null,
  status text not null default 'pending'
    check (status in ('pending', 'qualified', 'cancelled')),
  created_at timestamptz not null default now(),
  qualified_at timestamptz,
  unique (referrer_id, commerce_id),
  unique (commerce_id, code)
);
alter table public.commerce_referrals enable row level security;
drop policy if exists "parrainage: lecture du propriétaire" on public.commerce_referrals;
create policy "parrainage: lecture du propriétaire" on public.commerce_referrals
  for select to authenticated using (referrer_id = auth.uid());

create or replace function public.my_commerce_loyalty_profile(p_commerce uuid)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  account public.commerce_loyalty_accounts%rowtype;
  referral public.commerce_referrals%rowtype;
  result jsonb;
begin
  select * into account
    from public.commerce_loyalty_accounts
   where commerce_id = p_commerce and client_id = uid;

  select * into referral
    from public.commerce_referrals
   where commerce_id = p_commerce and referrer_id = uid;

  if referral.id is null then
    insert into public.commerce_referrals
      (referrer_id, commerce_id, code)
    values (
      uid,
      p_commerce,
      upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 8))
    )
    returning * into referral;
  end if;

  select jsonb_build_object(
    'points', coalesce(account.points, 0),
    'lifetime_points', coalesce(account.lifetime_points, 0),
    'tier', coalesce(account.tier, 'bronze'),
    'referral_code', referral.code,
    'referral_status', referral.status
  ) into result;
  return result;
end $$;

create or replace function public.apply_commerce_referral(p_commerce uuid, p_code text)
returns boolean
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  referral public.commerce_referrals%rowtype;
begin
  if uid is null or p_code is null then return false; end if;
  select * into referral
    from public.commerce_referrals
   where commerce_id = p_commerce
     and code = upper(btrim(p_code))
     and referrer_id <> uid
     and referred_id is null
   for update;
  if not found then return false; end if;
  update public.commerce_referrals
     set referred_id = uid, status = 'qualified', qualified_at = now()
   where id = referral.id;

  insert into public.commerce_loyalty_accounts
    (commerce_id, client_id, points, lifetime_points)
  values (p_commerce, uid, 100, 100)
  on conflict (commerce_id, client_id) do update
    set points = public.commerce_loyalty_accounts.points + 100,
        lifetime_points = public.commerce_loyalty_accounts.lifetime_points + 100,
        tier = case
          when public.commerce_loyalty_accounts.lifetime_points + 100 >= 2000 then 'gold'
          when public.commerce_loyalty_accounts.lifetime_points + 100 >= 500 then 'silver'
          else 'bronze' end,
        updated_at = now();

  insert into public.commerce_loyalty_accounts
    (commerce_id, client_id, points, lifetime_points)
  values (p_commerce, referral.referrer_id, 100, 100)
  on conflict (commerce_id, client_id) do update
    set points = public.commerce_loyalty_accounts.points + 100,
        lifetime_points = public.commerce_loyalty_accounts.lifetime_points + 100,
        tier = case
          when public.commerce_loyalty_accounts.lifetime_points + 100 >= 2000 then 'gold'
          when public.commerce_loyalty_accounts.lifetime_points + 100 >= 500 then 'silver'
          else 'bronze' end,
        updated_at = now();

  perform public.notify(uid, 'loyalty_referral',
    jsonb_build_object('commerce_id', p_commerce, 'points', 100));
  perform public.notify(referral.referrer_id, 'loyalty_referral',
    jsonb_build_object('commerce_id', p_commerce, 'points', 100));
  return true;
end $$;

create or replace function public.refresh_commerce_loyalty_tiers()
returns void
language plpgsql security definer set search_path = public as $$
begin
  update public.commerce_loyalty_accounts
     set tier = case
       when lifetime_points >= 2000 then 'gold'
       when lifetime_points >= 500 then 'silver'
       else 'bronze' end,
         updated_at = now();
end $$;

create or replace function public.trg_commerce_loyalty_lifetime()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.event = 'earned' and new.points_delta > 0 then
    insert into public.commerce_loyalty_accounts
      (commerce_id, client_id, points, lifetime_points)
    values (new.commerce_id, new.client_id, 0, new.points_delta)
    on conflict (commerce_id, client_id) do update
      set lifetime_points = public.commerce_loyalty_accounts.lifetime_points + new.points_delta,
          tier = case
            when public.commerce_loyalty_accounts.lifetime_points + new.points_delta >= 2000 then 'gold'
            when public.commerce_loyalty_accounts.lifetime_points + new.points_delta >= 500 then 'silver'
            else 'bronze' end,
          updated_at = now();
  end if;
  return new;
end $$;
drop trigger if exists commerce_loyalty_lifetime_trg on public.commerce_loyalty_ledger;
create trigger commerce_loyalty_lifetime_trg after insert on public.commerce_loyalty_ledger
  for each row execute function public.trg_commerce_loyalty_lifetime();

create or replace function public.set_commerce_delivery_eta(
  p_order uuid,
  p_minutes integer
) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  o public.commerce_orders%rowtype;
begin
  select * into o from public.commerce_orders where id = p_order for update;
  if not found or uid is null or o.commerce_id <> uid then
    raise exception 'Commande introuvable.';
  end if;
  if o.status not in ('accepted', 'preparing', 'ready', 'picked_up', 'on_the_way') then
    raise exception 'Le délai ne peut être mis à jour que pendant la livraison.';
  end if;
  if p_minutes is null or p_minutes not between 5 and 1440 then
    raise exception 'Le délai doit être compris entre 5 minutes et 24 heures.';
  end if;
  update public.commerce_orders
     set estimated_delivery_minutes = p_minutes,
         eta_updated_at = now(),
         updated_at = now()
   where id = o.id;
  perform public.notify(o.client_id, 'delivery_eta_updated',
    jsonb_build_object('order_id', o.id, 'minutes', p_minutes));
end $$;

create or replace function public.client_cancel_pending_commerce_order(
  p_order uuid,
  p_reason text
) returns void
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  o public.commerce_orders%rowtype;
begin
  select * into o from public.commerce_orders where id = p_order for update;
  if not found or uid is null or o.client_id <> uid then
    raise exception 'Commande introuvable.';
  end if;
  if o.status <> 'pending' then
    raise exception 'Seule une commande en attente peut être annulée par le client.';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) not between 5 and 500 then
    raise exception 'Indiquez un motif entre 5 et 500 caractères.';
  end if;
  update public.commerce_orders
     set status = 'cancelled',
         cancellation_reason = btrim(p_reason),
         cancelled_by = uid,
         client_cancelled_at = now(),
         updated_at = now()
   where id = o.id;
  perform public.notify(o.commerce_id, 'commerce_order_cancelled',
    jsonb_build_object('order_id', o.id, 'reason', btrim(p_reason)));
end $$;

create or replace function public.admin_commerce_reports()
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  result jsonb;
begin
  perform public.admin_begin('finance', false);
  select jsonb_build_object(
    'monthly_sales', coalesce((
      select jsonb_agg(v order by v.month)
      from (
        select to_char(date_trunc('month', created_at), 'YYYY-MM') as month,
               sum(total)::numeric as sales,
               count(*)::integer as orders
          from public.commerce_orders
         where status = 'completed'
           and created_at >= now() - interval '12 months'
         group by 1
      ) v
    ), '[]'::jsonb),
    'top_stores', coalesce((
      select jsonb_agg(v order by v.sales desc)
      from (
        select commerce_id, seller_name, sum(total)::numeric as sales,
               count(*)::integer as completed_orders
          from public.commerce_orders
         where status = 'completed'
           and created_at >= now() - interval '12 months'
         group by 1, 2
         order by sales desc
         limit 20
      ) v
    ), '[]'::jsonb),
    'support_cases', coalesce((
      select jsonb_build_object(
        'open', count(*) filter (where status in ('open', 'merchant_replied')),
        'resolved', count(*) filter (where status = 'resolved'),
        'declined', count(*) filter (where status = 'declined'))
        from public.commerce_support_cases
    ), '{}'::jsonb),
    'low_stock', (
      select count(*)::integer
        from public.commerce_products
       where is_active and stock <= 5
    )
  ) into result;
  return result;
end $$;

revoke execute on function public.my_commerce_loyalty_profile(uuid) from public, anon;
grant execute on function public.my_commerce_loyalty_profile(uuid) to authenticated;
revoke execute on function public.apply_commerce_referral(uuid, text) from public, anon;
grant execute on function public.apply_commerce_referral(uuid, text) to authenticated;
revoke execute on function public.refresh_commerce_loyalty_tiers() from public, anon, authenticated;
revoke execute on function public.set_commerce_delivery_eta(uuid, integer) from public, anon;
grant execute on function public.set_commerce_delivery_eta(uuid, integer) to authenticated;
revoke execute on function public.client_cancel_pending_commerce_order(uuid, text) from public, anon;
grant execute on function public.client_cancel_pending_commerce_order(uuid, text) to authenticated;
revoke execute on function public.admin_commerce_reports() from public, anon;
grant execute on function public.admin_commerce_reports() to authenticated;
