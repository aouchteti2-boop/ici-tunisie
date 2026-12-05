-- 091 : outils du quotidien pour les boutiques
--   1. Alerte de stock bas (seuil choisi par la boutique, 3 par défaut)
--   2. Vente au comptoir rapide (caisse) : enlève le stock, comptée dans le bilan du jour
--   3. Bilan du jour (ventes, encaissements, meilleurs produits) + notification chaque soir à 21 h 30

create table if not exists public.commerce_tools_settings (
  commerce_id uuid primary key references public.professional_profiles (user_id) on delete cascade,
  daily_report boolean not null default true,
  low_stock_threshold integer not null default 3 check (low_stock_threshold between 0 and 1000),
  updated_at timestamptz not null default now()
);
alter table public.commerce_tools_settings enable row level security;

create or replace function public.commerce_tools_get()
returns jsonb language sql stable security definer set search_path = public as $f$
  select jsonb_build_object('daily_report', coalesce(s.daily_report, true), 'low_stock_threshold', coalesce(s.low_stock_threshold, 3),
    'low_stock', (select count(*) from public.commerce_products p where p.commerce_id = pp.user_id and p.is_active and p.deleted_at is null
                   and p.stock is not null and p.stock <= coalesce(s.low_stock_threshold, 3)))
    from public.professional_profiles pp left join public.commerce_tools_settings s on s.commerce_id = pp.user_id
   where pp.user_id = auth.uid() and pp.account_kind = 'commerce'
$f$;
revoke all on function public.commerce_tools_get() from public, anon;
grant execute on function public.commerce_tools_get() to authenticated;

create or replace function public.commerce_tools_set(p_daily_report boolean, p_low_stock_threshold integer)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare me uuid := auth.uid();
begin
  if not exists (select 1 from public.professional_profiles where user_id = me and account_kind = 'commerce') then
    raise exception 'Réservé aux boutiques.';
  end if;
  if p_low_stock_threshold is null or p_low_stock_threshold < 0 or p_low_stock_threshold > 1000 then
    raise exception 'Seuil invalide (0 à 1000).';
  end if;
  insert into public.commerce_tools_settings (commerce_id, daily_report, low_stock_threshold, updated_at)
  values (me, coalesce(p_daily_report, true), p_low_stock_threshold, now())
  on conflict (commerce_id) do update set daily_report = excluded.daily_report, low_stock_threshold = excluded.low_stock_threshold, updated_at = now();
  return public.commerce_tools_get();
end $f$;
revoke all on function public.commerce_tools_set(boolean, integer) from public, anon;
grant execute on function public.commerce_tools_set(boolean, integer) to authenticated;

-- 1. Stock bas : une seule alerte quand le stock passe sous le seuil
create or replace function public.trg_low_stock()
returns trigger language plpgsql security definer set search_path = public as $f$
declare thr integer;
begin
  if new.stock is null or not new.is_active or new.deleted_at is not null then return new; end if;
  select coalesce((select low_stock_threshold from public.commerce_tools_settings where commerce_id = new.commerce_id), 3) into thr;
  if thr > 0 and new.stock <= thr and (old.stock is null or old.stock > thr) then
    perform public.notify(new.commerce_id, 'low_stock',
      jsonb_build_object('product_id', new.id, 'title', new.title, 'stock', new.stock));
  end if;
  return new;
end $f$;
drop trigger if exists low_stock on public.commerce_products;
create trigger low_stock after update of stock on public.commerce_products
  for each row when (new.stock is distinct from old.stock) execute function public.trg_low_stock();
revoke all on function public.trg_low_stock() from public, anon, authenticated;

-- 2. Ventes au comptoir
create table if not exists public.commerce_counter_sales (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles (user_id) on delete cascade,
  number text not null,
  items jsonb not null check (jsonb_typeof(items) = 'array'),
  total numeric(12, 3) not null check (total >= 0),
  payment text not null check (payment in ('cash', 'card')),
  created_by uuid,
  created_at timestamptz not null default now(),
  cancelled_at timestamptz
);
create index if not exists commerce_counter_sales_idx on public.commerce_counter_sales (commerce_id, created_at desc);
alter table public.commerce_counter_sales enable row level security;
drop policy if exists counter_sales_read on public.commerce_counter_sales;
create policy counter_sales_read on public.commerce_counter_sales for select to authenticated using (commerce_id = auth.uid());

create or replace function public.commerce_counter_sale(p_items jsonb, p_payment text)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  me uuid := auth.uid();
  actor uuid := coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'acting_user', auth.uid()::text)::uuid;
  it jsonb; pr public.commerce_products; q integer; snap jsonb := '[]'::jsonb; amount numeric := 0; num text; sid uuid;
begin
  if not exists (select 1 from public.professional_profiles where user_id = me and account_kind = 'commerce') then
    raise exception 'Réservé aux boutiques.';
  end if;
  if p_payment not in ('cash', 'card') then raise exception 'Mode de paiement invalide.'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then raise exception 'Ajoutez au moins un produit.'; end if;
  if jsonb_array_length(p_items) > 60 then raise exception 'Trop de lignes (60 maximum).'; end if;
  for it in select * from jsonb_array_elements(p_items) loop
    q := coalesce((it ->> 'quantity')::integer, 0);
    if q < 1 or q > 999 then raise exception 'Quantité invalide.'; end if;
    select * into pr from public.commerce_products
     where id = (it ->> 'product_id')::uuid and commerce_id = me and deleted_at is null for update;
    if pr.id is null then raise exception 'Produit introuvable.'; end if;
    if pr.stock is not null and pr.stock < q then
      raise exception 'Stock insuffisant pour « % » (disponible : %).', pr.title, pr.stock;
    end if;
    if pr.stock is not null then
      update public.commerce_products set stock = stock - q, updated_at = now() where id = pr.id;
    end if;
    amount := amount + round(pr.price * q, 3);
    snap := snap || jsonb_build_array(jsonb_build_object('product_id', pr.id, 'title', pr.title,
      'unit_price', pr.price, 'quantity', q, 'total', round(pr.price * q, 3)));
  end loop;
  num := 'C' || to_char(now() at time zone 'Africa/Tunis', 'YYMMDD') || '-' ||
         lpad((select count(*) + 1 from public.commerce_counter_sales
                where commerce_id = me and (created_at at time zone 'Africa/Tunis')::date = (now() at time zone 'Africa/Tunis')::date)::text, 3, '0');
  insert into public.commerce_counter_sales (commerce_id, number, items, total, payment, created_by)
  values (me, num, snap, amount, p_payment, actor) returning id into sid;
  return jsonb_build_object('id', sid, 'number', num, 'total', amount, 'items', snap);
end $f$;
revoke all on function public.commerce_counter_sale(jsonb, text) from public, anon;
grant execute on function public.commerce_counter_sale(jsonb, text) to authenticated;

create or replace function public.commerce_counter_sale_cancel(p_sale uuid)
returns void language plpgsql security definer set search_path = public as $f$
declare s public.commerce_counter_sales; it jsonb;
begin
  select * into s from public.commerce_counter_sales where id = p_sale and commerce_id = auth.uid() for update;
  if s.id is null then raise exception 'Vente introuvable.'; end if;
  if s.cancelled_at is not null then return; end if;
  if s.created_at < now() - interval '24 hours' then raise exception 'Une vente ne peut plus être annulée après 24 h.'; end if;
  for it in select * from jsonb_array_elements(s.items) loop
    update public.commerce_products set stock = stock + (it ->> 'quantity')::integer, updated_at = now()
     where id = (it ->> 'product_id')::uuid and stock is not null;
  end loop;
  update public.commerce_counter_sales set cancelled_at = now() where id = p_sale;
end $f$;
revoke all on function public.commerce_counter_sale_cancel(uuid) from public, anon;
grant execute on function public.commerce_counter_sale_cancel(uuid) to authenticated;

-- 3. Bilan du jour (date de Tunis)
create or replace function public.commerce_daily_report_for(p_commerce uuid, p_date date)
returns jsonb language sql stable security definer set search_path = public as $f$
  with o as (
    select * from public.commerce_orders
     where commerce_id = p_commerce and (created_at at time zone 'Africa/Tunis')::date = p_date
  ), cs as (
    select * from public.commerce_counter_sales
     where commerce_id = p_commerce and cancelled_at is null and (created_at at time zone 'Africa/Tunis')::date = p_date
  ), lines as (
    select it ->> 'title' as title, (it ->> 'quantity')::numeric as qty, (it ->> 'total')::numeric as amount
      from o, jsonb_array_elements(o.items) it where o.status = 'completed'
    union all
    select it ->> 'title', (it ->> 'quantity')::numeric, (it ->> 'total')::numeric
      from cs, jsonb_array_elements(cs.items) it
  )
  select jsonb_build_object(
    'date', p_date,
    'orders', (select count(*) from o),
    'completed', (select count(*) from o where status = 'completed'),
    'cancelled', (select count(*) from o where status in ('cancelled', 'rejected')),
    'in_progress', (select count(*) from o where status in ('pending', 'accepted', 'preparing', 'ready', 'picked_up', 'on_the_way')),
    'orders_revenue', coalesce((select sum(total) from o where status = 'completed'), 0),
    'orders_cash', coalesce((select sum(total) from o where status = 'completed' and coalesce(payment_method, 'cash_on_pickup') <> 'online'), 0),
    'orders_online', coalesce((select sum(total) from o where status = 'completed' and payment_method = 'online'), 0),
    'counter_count', (select count(*) from cs),
    'counter_total', coalesce((select sum(total) from cs), 0),
    'counter_cash', coalesce((select sum(total) from cs where payment = 'cash'), 0),
    'counter_card', coalesce((select sum(total) from cs where payment = 'card'), 0),
    'revenue', coalesce((select sum(total) from o where status = 'completed'), 0) + coalesce((select sum(total) from cs), 0),
    'new_clients', (select count(distinct o.client_id) from o where o.client_id is not null and not exists (
        select 1 from public.commerce_orders x where x.commerce_id = p_commerce and x.client_id = o.client_id
           and (x.created_at at time zone 'Africa/Tunis')::date < p_date)),
    'top_products', coalesce((select jsonb_agg(t order by t.qty desc) from (
        select title, sum(qty) as qty, sum(amount) as amount from lines group by title order by sum(qty) desc limit 5) t), '[]'::jsonb),
    'low_stock', (select count(*) from public.commerce_products p where p.commerce_id = p_commerce and p.is_active and p.deleted_at is null
        and p.stock is not null and p.stock <= coalesce((select low_stock_threshold from public.commerce_tools_settings where commerce_id = p_commerce), 3))
  )
$f$;
revoke all on function public.commerce_daily_report_for(uuid, date) from public, anon, authenticated;

create or replace function public.commerce_daily_report(p_date date default null)
returns jsonb language plpgsql stable security definer set search_path = public as $f$
begin
  if not exists (select 1 from public.professional_profiles where user_id = auth.uid() and account_kind = 'commerce') then
    raise exception 'Réservé aux boutiques.';
  end if;
  return public.commerce_daily_report_for(auth.uid(), coalesce(p_date, (now() at time zone 'Africa/Tunis')::date));
end $f$;
revoke all on function public.commerce_daily_report(date) from public, anon;
grant execute on function public.commerce_daily_report(date) to authenticated;

create or replace function public.commerce_counter_sales_list(p_date date default null)
returns setof public.commerce_counter_sales language sql stable security definer set search_path = public as $f$
  select * from public.commerce_counter_sales
   where commerce_id = auth.uid()
     and (created_at at time zone 'Africa/Tunis')::date = coalesce(p_date, (now() at time zone 'Africa/Tunis')::date)
   order by created_at desc
$f$;
revoke all on function public.commerce_counter_sales_list(date) from public, anon;
grant execute on function public.commerce_counter_sales_list(date) to authenticated;

create or replace function public.shop_daily_report_tick()
returns integer language plpgsql security definer set search_path = public as $f$
declare s record; r jsonb; n integer := 0; d date := (now() at time zone 'Africa/Tunis')::date;
begin
  for s in select pp.user_id from public.professional_profiles pp
            left join public.commerce_tools_settings t on t.commerce_id = pp.user_id
           where pp.account_kind = 'commerce' and coalesce(t.daily_report, true) and public.pro_is_public_commerce(pp.user_id) loop
    r := public.commerce_daily_report_for(s.user_id, d);
    if (r ->> 'orders')::int > 0 or (r ->> 'counter_count')::int > 0 then
      perform public.notify(s.user_id, 'shop_daily_report', jsonb_build_object('date', d, 'orders', (r ->> 'orders')::int,
        'revenue', (r ->> 'revenue')::numeric, 'counter', (r ->> 'counter_count')::int));
      n := n + 1;
    end if;
  end loop;
  return n;
end $f$;
revoke all on function public.shop_daily_report_tick() from public, anon, authenticated;

-- Le caissier peut encaisser et annuler une vente au comptoir
do $$
declare def text;
begin
  select pg_get_functiondef('public.houmti_pre_request()'::regprocedure) into def;
  if position('commerce_counter_sale' in def) = 0 then
    if position('''toggle_block_conversation'')' in def) = 0 then raise exception 'liste du caissier introuvable'; end if;
    execute replace(def, '''toggle_block_conversation'')', '''toggle_block_conversation'', ''commerce_counter_sale'', ''commerce_counter_sale_cancel'')');
  end if;
end $$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('lena-shop-daily-report') where exists (select 1 from cron.job where jobname = 'lena-shop-daily-report');
    perform cron.schedule('lena-shop-daily-report', '30 20 * * *', 'select public.shop_daily_report_tick()');
  end if;
end $$;
