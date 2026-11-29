-- 045 — Effacer de mon historique (commandes, réservations, demandes, portefeuille, notifications)
--        + Mon budget (capital du client : il fixe un montant, Houmti suit ses dépenses)
-- Peut être relancé sans risque.

-- ===== 1. Historique : le client masque ce qui est terminé (le commerçant / pro garde sa trace) =====
create table if not exists public.client_hidden_items (
  user_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('order', 'cbooking', 'booking', 'request', 'wallet')),
  item_id uuid not null,
  hidden_at timestamptz not null default now(),
  primary key (user_id, kind, item_id)
);
alter table public.client_hidden_items enable row level security;
drop policy if exists "historique masqué: le propriétaire" on public.client_hidden_items;
create policy "historique masqué: le propriétaire" on public.client_hidden_items for select to authenticated
  using (user_id = auth.uid());

-- Un élément « terminé » de ce client (on ne peut pas effacer ce qui est en cours)
create or replace function public.client_item_finished(p_kind text, p_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select case p_kind
    when 'order' then exists (select 1 from commerce_orders where id = p_id and client_id = auth.uid()
                               and status in ('completed', 'cancelled', 'rejected'))
    when 'cbooking' then exists (select 1 from commerce_bookings where id = p_id and client_id = auth.uid()
                               and status in ('done', 'cancelled', 'declined', 'no_show'))
    when 'booking' then exists (select 1 from bookings where id = p_id and client_id = auth.uid()
                               and status in ('completed', 'paid', 'cancelled', 'refunded'))
    when 'request' then exists (select 1 from requests where id = p_id and client_id = auth.uid()
                               and status in ('accepted', 'declined', 'cancelled', 'expired'))
    when 'wallet' then exists (select 1 from commerce_orders where id = p_id and client_id = auth.uid()
                               and (payment_status in ('paid', 'refunded') or status in ('cancelled', 'rejected')))
                     or exists (select 1 from payments where id = p_id and payer_id = auth.uid() and status <> 'pending')
    else false end
$$;

create or replace function public.hide_from_history(p_kind text, p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if not public.client_item_finished(p_kind, p_id) then
    raise exception 'On ne peut effacer que ce qui est terminé ou annulé.';
  end if;
  insert into client_hidden_items (user_id, kind, item_id) values (auth.uid(), p_kind, p_id)
  on conflict do nothing;
end $$;
revoke execute on function public.hide_from_history(text, uuid) from public, anon;
grant execute on function public.hide_from_history(text, uuid) to authenticated;

-- « Tout effacer » : seulement les éléments terminés
create or replace function public.clear_history(p_kind text) returns integer
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid(); n integer;
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  insert into client_hidden_items (user_id, kind, item_id)
  select uid, p_kind, x.id from (
    select id from commerce_orders where p_kind = 'order' and client_id = uid and status in ('completed', 'cancelled', 'rejected')
    union all
    select id from commerce_bookings where p_kind = 'cbooking' and client_id = uid and status in ('done', 'cancelled', 'declined', 'no_show')
    union all
    select id from bookings where p_kind = 'booking' and client_id = uid and status in ('completed', 'paid', 'cancelled', 'refunded')
    union all
    select id from requests where p_kind = 'request' and client_id = uid and status in ('accepted', 'declined', 'cancelled', 'expired')
    union all
    select id from commerce_orders where p_kind = 'wallet' and client_id = uid
       and (payment_status in ('paid', 'refunded') or status in ('cancelled', 'rejected'))
    union all
    select id from payments where p_kind = 'wallet' and payer_id = uid and status <> 'pending'
  ) x
  on conflict do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.clear_history(text) from public, anon;
grant execute on function public.clear_history(text) to authenticated;

-- Notifications : chacun peut supprimer les siennes
drop policy if exists "notifications: suppression par le propriétaire" on public.notifications;
create policy "notifications: suppression par le propriétaire" on public.notifications for delete to authenticated
  using (user_id = auth.uid());

-- Portefeuille : sans les éléments effacés
create or replace function public.my_wallet() returns jsonb
language sql stable security definer set search_path = public as $$
  with items as (
    select 'order' as kind, o.number, o.seller_name as name, o.total as amount,
           o.payment_status as status, coalesce(o.paid_at, o.created_at) as at, o.id
      from public.commerce_orders o
     where o.client_id = auth.uid() and o.status not in ('cancelled', 'rejected')
    union all
    select 'booking', b.number, coalesce(pp.business_name, ''), p.amount,
           case when p.status = 'paid' then 'paid' else 'unpaid' end, coalesce(p.paid_at, p.created_at), p.id
      from public.payments p
      join public.bookings b on b.id = p.booking_id
      left join public.professional_profiles pp on pp.user_id = p.payee_id
     where p.payer_id = auth.uid() and p.kind = 'booking'
  ), visible as (
    select * from items i
     where not exists (select 1 from public.client_hidden_items h
                        where h.user_id = auth.uid() and h.kind = 'wallet' and h.item_id = i.id)
  )
  select jsonb_build_object(
    'total_paid', coalesce((select sum(amount) from items where status = 'paid'), 0),
    'month_paid', coalesce((select sum(amount) from items where status = 'paid' and at >= date_trunc('month', now())), 0),
    'to_pay',     coalesce((select sum(amount) from items where status = 'unpaid'), 0),
    'items',      coalesce((select jsonb_agg(to_jsonb(i) order by i.at desc) from (select * from visible order by at desc limit 100) i), '[]'::jsonb)
  )
  where auth.uid() is not null
$$;
revoke execute on function public.my_wallet() from public, anon;
grant execute on function public.my_wallet() to authenticated;

-- ===== 2. Mon budget =====
create table if not exists public.client_budgets (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  amount numeric(12, 3) not null check (amount > 0 and amount <= 1000000),
  period text not null default 'month' check (period in ('week', 'month', 'total')),
  starts_on date not null default current_date,
  updated_at timestamptz not null default now()
);
alter table public.client_budgets enable row level security;
drop policy if exists "budget: le propriétaire" on public.client_budgets;
create policy "budget: le propriétaire" on public.client_budgets for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Dépenses ajoutées à la main (hors Houmti : essence, courses au marché…)
create table if not exists public.client_expenses (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  label text not null check (char_length(btrim(label)) between 1 and 80),
  amount numeric(12, 3) not null check (amount > 0 and amount <= 1000000),
  spent_on date not null default current_date,
  created_at timestamptz not null default now()
);
create index if not exists client_expenses_user_idx on public.client_expenses (user_id, spent_on desc);
alter table public.client_expenses enable row level security;
drop policy if exists "dépenses: le propriétaire" on public.client_expenses;
create policy "dépenses: le propriétaire" on public.client_expenses for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- Où en est mon budget ? (dépenses payées via Houmti + dépenses ajoutées à la main, sur la période)
create or replace function public.my_budget() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
  b public.client_budgets%rowtype;
  since date;
  app numeric := 0;
  manual numeric := 0;
  items jsonb;
begin
  if uid is null then return null; end if;
  select * into b from client_budgets where user_id = uid;
  if not found then return jsonb_build_object('has_budget', false); end if;
  since := case b.period
             when 'week' then date_trunc('week', (now() at time zone 'Africa/Tunis'))::date
             when 'month' then date_trunc('month', (now() at time zone 'Africa/Tunis'))::date
             else b.starts_on end;
  with spent as (
    select 'houmti' as source, o.id, o.seller_name as label, o.total as amount,
           (o.paid_at at time zone 'Africa/Tunis')::date as day
      from commerce_orders o
     where o.client_id = uid and o.payment_status = 'paid' and o.paid_at is not null
       and (o.paid_at at time zone 'Africa/Tunis')::date >= since
    union all
    select 'houmti', p.id, coalesce(pp.business_name, ''), p.amount, (p.paid_at at time zone 'Africa/Tunis')::date
      from payments p left join professional_profiles pp on pp.user_id = p.payee_id
     where p.payer_id = uid and p.kind = 'booking' and p.status = 'paid' and p.paid_at is not null
       and (p.paid_at at time zone 'Africa/Tunis')::date >= since
    union all
    select 'manual', e.id, e.label, e.amount, e.spent_on
      from client_expenses e where e.user_id = uid and e.spent_on >= since
  )
  select coalesce(sum(amount) filter (where source = 'houmti'), 0),
         coalesce(sum(amount) filter (where source = 'manual'), 0),
         coalesce(jsonb_agg(jsonb_build_object('source', source, 'id', id, 'label', label, 'amount', amount, 'day', day)
                            order by day desc), '[]'::jsonb)
    into app, manual, items
    from spent;
  return jsonb_build_object(
    'has_budget', true, 'amount', b.amount, 'period', b.period, 'since', since,
    'spent_app', app, 'spent_manual', manual, 'spent', app + manual,
    'left', b.amount - (app + manual), 'items', items);
end $$;
revoke execute on function public.my_budget() from public, anon;
grant execute on function public.my_budget() to authenticated;
