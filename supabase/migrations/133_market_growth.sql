-- LENA : demandes de produit (acheter depuis un post), recommandations, réputation partout,
-- vues produits + stats hebdo, résumé du jour, tournée livreur, caisse livreur, tableau de bord admin, exports.

-- ================================================================ 1. Demande « commander ce produit » (aucune boutique ne l'a encore)
create table if not exists mk.product_requests (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references auth.users(id),
  link text, title text, image text, price numeric, note text,
  governorate text,
  status text not null default 'open' check (status in ('open', 'found', 'closed')),
  product_id uuid references mk.products(id) on delete set null,
  admin_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists mk_product_requests_status on mk.product_requests (status, created_at desc);
alter table mk.product_requests enable row level security;

create or replace function public.mk_request_product(p_link text, p_title text, p_image text, p_price numeric, p_note text)
returns uuid language plpgsql security definer set search_path = mk, public as $$
declare v uuid; n int;
begin
  if auth.uid() is null then raise exception 'Connectez-vous pour envoyer la demande.'; end if;
  if char_length(btrim(coalesce(p_link, '') || coalesce(p_title, ''))) < 3 then raise exception 'Collez le lien ou décrivez le produit.'; end if;
  select count(*) into n from mk.product_requests where client_id = auth.uid() and created_at > now() - interval '1 day';
  if n >= 10 then raise exception 'Trop de demandes aujourd''hui, réessayez demain.'; end if;
  insert into mk.product_requests (client_id, link, title, image, price, note, governorate)
  values (auth.uid(), left(nullif(btrim(p_link), ''), 1000), left(nullif(btrim(p_title), ''), 200), left(nullif(btrim(p_image), ''), 1000),
          case when p_price > 0 then p_price end, left(nullif(btrim(p_note), ''), 500),
          (select a.governorate from mk.addresses a where a.user_id = auth.uid() order by a.is_default desc limit 1))
  returning id into v;
  perform mk.notify_admins('product_request', jsonb_build_object('request_id', v, 'title', coalesce(nullif(btrim(p_title), ''), 'Produit')));
  return v;
end $$;
grant execute on function public.mk_request_product(text, text, text, numeric, text) to authenticated;

create or replace function public.mk_my_requests() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'link', r.link, 'title', r.title, 'image', r.image, 'price', r.price,
      'status', r.status, 'product_id', r.product_id, 'admin_note', r.admin_note, 'created_at', r.created_at) order by r.created_at desc), '[]')
    from mk.product_requests r where r.client_id = auth.uid()
$$;
grant execute on function public.mk_my_requests() to authenticated;

create or replace function public.mk_admin_requests(p_status text default 'open') returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(r) || jsonb_build_object(
      'client', (select full_name from mk.accounts where user_id = r.client_id),
      'product', (select name from mk.products where id = r.product_id)) order by r.created_at desc), '[]')
    from mk.product_requests r where p_status is null or r.status = p_status);
end $$;
grant execute on function public.mk_admin_requests(text) to authenticated;

create or replace function public.mk_admin_request_decide(p_id uuid, p_status text, p_product uuid, p_note text)
returns void language plpgsql security definer set search_path = mk, public as $$
declare r mk.product_requests;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_status not in ('found', 'closed', 'open') then raise exception 'Statut invalide.'; end if;
  if p_status = 'found' and not exists (select 1 from mk.products where id = p_product and active) then raise exception 'Choisissez le produit trouvé.'; end if;
  update mk.product_requests set status = p_status, product_id = case when p_status = 'found' then p_product end,
         admin_note = left(nullif(btrim(p_note), ''), 500), updated_at = now()
   where id = p_id returning * into r;
  if r.id is null then raise exception 'Demande introuvable.'; end if;
  if p_status <> 'open' then
    perform mk.notify(r.client_id, 'request_' || p_status, jsonb_build_object('request_id', r.id, 'product_id', r.product_id,
      'title', coalesce(r.title, 'Produit'), 'note', r.admin_note));
  end if;
end $$;
grant execute on function public.mk_admin_request_decide(uuid, text, uuid, text) to authenticated;

-- ================================================================ 6. Réputation de la boutique sur chaque carte produit
alter table mk.merchants add column if not exists delivered_count int not null default 0;
alter table mk.merchants add column if not exists success_rate int;

create or replace function mk.refresh_perf(p_merchant uuid) returns void language sql security definer set search_path = mk, public as $$
  update mk.merchants m set
    delivered_count = x.d,
    success_rate = case when x.done >= 3 then round(100.0 * x.d / x.done)::int end
  from (select count(*) filter (where status = 'delivered') d,
               count(*) filter (where status in ('delivered', 'refused', 'failed', 'returning', 'returned')) done
          from mk.orders where merchant_id = p_merchant) x
  where m.id = p_merchant
$$;
create or replace function mk.trg_orders_perf() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  if new.status in ('delivered', 'refused', 'failed', 'returning', 'returned') then perform mk.refresh_perf(new.merchant_id); end if;
  return new;
exception when others then return new;
end $$;
drop trigger if exists mk_orders_perf on mk.orders;
create trigger mk_orders_perf after update of status on mk.orders for each row when (new.status is distinct from old.status) execute function mk.trg_orders_perf();
do $$ declare m record; begin for m in select id from mk.merchants loop perform mk.refresh_perf(m.id); end loop; end $$;

create or replace function mk.product_card(p mk.products, m mk.merchants) returns jsonb language sql stable set search_path = mk, public as $$
  select jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'old_price', p.old_price, 'image', p.images[1],
    'stock', p.stock, 'merchant_id', m.id, 'merchant', m.name, 'verified', m.verification = 'approved', 'rating', m.rating,
    'ratings_count', m.ratings_count, 'delivered', m.delivered_count, 'success', m.success_rate,
    'category_id', p.category_id, 'created_at', p.created_at, 'sold', p.sold)
$$;
create or replace function mk.merchant_card(m mk.merchants) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', m.id, 'name', m.name, 'description', m.description, 'governorate', m.governorate,
    'logo', m.logo_path, 'cover', m.cover_path, 'verified', m.verification = 'approved', 'rating', m.rating,
    'ratings_count', m.ratings_count, 'socials', m.socials, 'policies', m.policies, 'phone', m.phone,
    'delivered', m.delivered_count, 'success', m.success_rate,
    'products', (select count(*) from mk.products p where p.merchant_id = m.id and p.active))
$$;

-- ================================================================ 4. Recommandations
create or replace function public.mk_related(p_product uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  with me as (select * from mk.products where id = p_product),
  together as (
    select (it->>'product_id')::uuid pid, count(*) n
      from mk.orders o, jsonb_array_elements(o.items) it
     where o.status not in ('rejected', 'cancelled')
       and o.items @> jsonb_build_array(jsonb_build_object('product_id', p_product::text))
       and (it->>'product_id') <> p_product::text
     group by 1 order by 2 desc limit 8),
  sim as (
    select p.id pid from mk.products p, me
     where p.id <> me.id and p.active and (p.category_id = me.category_id or p.merchant_id = me.merchant_id)
     order by (p.category_id = me.category_id) desc, p.sold desc, p.created_at desc limit 12)
  select jsonb_build_object(
    'together', (select coalesce(jsonb_agg(mk.product_card(p, m) order by t.n desc), '[]') from together t
                   join mk.products p on p.id = t.pid and p.active join mk.merchants m on m.id = p.merchant_id where mk.merchant_public(m)),
    'similar', (select coalesce(jsonb_agg(mk.product_card(p, m)), '[]') from sim s
                   join mk.products p on p.id = s.pid join mk.merchants m on m.id = p.merchant_id
                  where mk.merchant_public(m) and p.id not in (select pid from together)))
$$;
grant execute on function public.mk_related(uuid) to anon, authenticated;

create or replace function public.mk_popular_in(p_gov text) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(mk.product_card(p, m) order by x.n desc, p.sold desc), '[]') from (
    select (it->>'product_id')::uuid pid, count(*) n
      from mk.orders o, jsonb_array_elements(o.items) it
     where o.governorate = p_gov and o.created_at > now() - interval '60 days' and o.status not in ('rejected', 'cancelled')
     group by 1 order by 2 desc limit 12) x
  join mk.products p on p.id = x.pid and p.active join mk.merchants m on m.id = p.merchant_id
  where mk.merchant_public(m)
$$;
grant execute on function public.mk_popular_in(text) to anon, authenticated;

-- ================================================================ 9. Vues produits + statistiques par semaine
create table if not exists mk.product_views (
  product_id uuid not null references mk.products(id) on delete cascade,
  day date not null default current_date,
  n int not null default 0,
  primary key (product_id, day)
);
alter table mk.product_views enable row level security;

create or replace function public.mk_product_view(p_product uuid) returns void language sql security definer set search_path = mk, public as $$
  insert into mk.product_views (product_id, day, n) select id, current_date, 1 from mk.products where id = p_product and active
  on conflict (product_id, day) do update set n = mk.product_views.n + 1
$$;
grant execute on function public.mk_product_view(uuid) to anon, authenticated;

create or replace function public.mk_merchant_weekly() returns jsonb language sql stable security definer set search_path = mk, public as $$
  with w as (select generate_series(date_trunc('week', current_date) - interval '7 weeks', date_trunc('week', current_date), interval '1 week')::date wk),
  me as (select mk.my_merchant() id)
  select jsonb_build_object(
    'weeks', (select coalesce(jsonb_agg(jsonb_build_object('week', w.wk,
        'views', (select coalesce(sum(v.n), 0) from mk.product_views v join mk.products p on p.id = v.product_id, me
                   where p.merchant_id = me.id and v.day >= w.wk and v.day < w.wk + 7),
        'orders', (select count(*) from mk.orders o, me where o.merchant_id = me.id and o.created_at >= w.wk and o.created_at < w.wk + 7),
        'delivered', (select count(*) from mk.orders o, me where o.merchant_id = me.id and o.status = 'delivered' and o.created_at >= w.wk and o.created_at < w.wk + 7),
        'refused', (select count(*) from mk.orders o, me where o.merchant_id = me.id and o.status in ('refused', 'failed', 'returning', 'returned') and o.created_at >= w.wk and o.created_at < w.wk + 7),
        'sales', (select coalesce(sum(o.subtotal - coalesce(o.discount, 0)), 0) from mk.orders o, me where o.merchant_id = me.id and o.status = 'delivered' and o.created_at >= w.wk and o.created_at < w.wk + 7))
        order by w.wk), '[]') from w),
    'top_viewed', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'views', x.v, 'sold', x.sold, 'image', x.img) order by x.v desc), '[]') from (
        select p.id, p.name, p.sold, p.images[1] img, sum(v.n) v from mk.product_views v join mk.products p on p.id = v.product_id, me
         where p.merchant_id = me.id and v.day > current_date - 30 group by p.id order by v desc limit 5) x))
$$;
grant execute on function public.mk_merchant_weekly() to authenticated;

-- Prix rapide depuis la liste
create or replace function public.mk_product_quick(p_id uuid, p_price numeric, p_stock int) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if p_price is not null and p_price <= 0 then raise exception 'Prix invalide.'; end if;
  if p_stock is not null and p_stock < 0 then raise exception 'Stock invalide.'; end if;
  update mk.products set price = coalesce(p_price, price), stock = coalesce(p_stock, stock), updated_at = now()
   where id = p_id and merchant_id = mk.my_merchant();
  if not found then raise exception 'Produit introuvable.'; end if;
end $$;
grant execute on function public.mk_product_quick(uuid, numeric, int) to authenticated;

-- ================================================================ 10. Résumé du jour (notification)
create or replace function mk.daily_summary() returns int language plpgsql security definer set search_path = mk, public as $$
declare r record; n int := 0;
begin
  for r in
    select m.owner_id, count(*) filter (where o.created_at::date = current_date) new_orders,
           count(*) filter (where o.status = 'pending_merchant') waiting,
           count(*) filter (where o.status in ('refused', 'failed', 'returning') and o.updated_at::date = current_date) returns,
           count(*) filter (where o.status = 'delivered' and o.updated_at::date = current_date) delivered
      from mk.merchants m join mk.orders o on o.merchant_id = m.id
     where o.updated_at > current_date - 1 or o.status = 'pending_merchant'
     group by m.owner_id
  loop
    if r.new_orders + r.waiting + r.returns + r.delivered > 0 then
      perform mk.notify(r.owner_id, 'daily_summary', jsonb_build_object('new', r.new_orders, 'waiting', r.waiting, 'returns', r.returns, 'delivered', r.delivered));
      n := n + 1;
    end if;
  end loop;
  return n;
end $$;
do $$ begin
  perform cron.unschedule('lena-mk-daily') where exists (select 1 from cron.job where jobname = 'lena-mk-daily');
  perform cron.schedule('lena-mk-daily', '43 18 * * *', 'select mk.daily_summary()');
end $$;

-- ================================================================ 11. Tournée du livreur (triée par zone, avec téléphone)
create or replace function public.mk_driver_tasks(p_filter text default 'current') returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', o.id, 'number', o.number, 'status', o.status, 'customer', o.customer_name,
      'phone', o.phone, 'address', o.address, 'city', o.city, 'governorate', o.governorate, 'cod', o.cod_expected,
      'merchant', m.name, 'merchant_phone', m.phone, 'instructions', o.instructions, 'updated_at', o.updated_at)
      order by case when p_filter = 'current' then coalesce(o.governorate, '') end, case when p_filter = 'current' then lower(coalesce(o.city, '')) end,
               case when p_filter = 'current' then lower(o.address) end, o.updated_at desc), '[]')
    from mk.orders o join mk.merchants m on m.id = o.merchant_id
   where o.driver_id = auth.uid()
     and ((p_filter = 'current' and o.status in ('assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery'))
          or (p_filter = 'done' and o.status = 'delivered')
          or (p_filter = 'returns' and o.status in ('refused', 'failed', 'returning', 'returned')))
$$;

-- ================================================================ 12. Caisse livreur : espèces du jour, confirmées par la société
create table if not exists mk.driver_cash (
  company_id uuid not null references mk.companies(id),
  driver_id uuid not null references auth.users(id),
  day date not null,
  amount numeric not null,
  expected numeric not null,
  confirmed_by uuid references auth.users(id),
  confirmed_at timestamptz not null default now(),
  primary key (company_id, driver_id, day)
);
alter table mk.driver_cash enable row level security;

create or replace function mk.cash_rows(p_company uuid, p_day date) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('driver_id', cm.user_id, 'name', cm.name, 'phone', cm.phone,
      'parcels', x.n, 'expected', coalesce(x.cod, 0),
      'handed', dc.amount, 'confirmed_at', dc.confirmed_at) order by cm.name), '[]')
    from mk.company_members cm
    left join lateral (select count(*) n, sum(o.cod_collected) cod from mk.orders o
                        where o.company_id = p_company and o.driver_id = cm.user_id and o.status = 'delivered'
                          and (o.cod_collected_at at time zone 'Africa/Tunis')::date = p_day) x on true
    left join mk.driver_cash dc on dc.company_id = p_company and dc.driver_id = cm.user_id and dc.day = p_day
   where cm.company_id = p_company and cm.role = 'driver' and (cm.active or x.n > 0)
$$;

create or replace function public.mk_company_cash(p_day date default null) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare c uuid := mk.my_company('manager');
begin
  if c is null then raise exception 'Réservé au responsable de la société.'; end if;
  return mk.cash_rows(c, coalesce(p_day, (now() at time zone 'Africa/Tunis')::date));
end $$;
grant execute on function public.mk_company_cash(date) to authenticated;

create or replace function public.mk_company_cash_confirm(p_driver uuid, p_day date, p_amount numeric) returns void language plpgsql security definer set search_path = mk, public as $$
declare c uuid := mk.my_company('manager'); exp numeric;
begin
  if c is null then raise exception 'Réservé au responsable de la société.'; end if;
  if p_amount is null or p_amount < 0 then raise exception 'Montant invalide.'; end if;
  if not exists (select 1 from mk.company_members where company_id = c and user_id = p_driver and role = 'driver') then raise exception 'Livreur introuvable.'; end if;
  select coalesce(sum(cod_collected), 0) into exp from mk.orders
   where company_id = c and driver_id = p_driver and status = 'delivered' and (cod_collected_at at time zone 'Africa/Tunis')::date = p_day;
  insert into mk.driver_cash (company_id, driver_id, day, amount, expected, confirmed_by)
  values (c, p_driver, p_day, p_amount, exp, auth.uid())
  on conflict (company_id, driver_id, day) do update set amount = excluded.amount, expected = excluded.expected, confirmed_by = excluded.confirmed_by, confirmed_at = now();
  perform mk.notify(p_driver, 'cash_confirmed', jsonb_build_object('day', p_day, 'amount', p_amount, 'expected', exp));
end $$;
grant execute on function public.mk_company_cash_confirm(uuid, date, numeric) to authenticated;

create or replace function public.mk_driver_cash_today() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'parcels', count(*), 'expected', coalesce(sum(o.cod_collected), 0),
    'handed', (select dc.amount from mk.driver_cash dc where dc.driver_id = auth.uid() and dc.day = (now() at time zone 'Africa/Tunis')::date limit 1))
  from mk.orders o where o.driver_id = auth.uid() and o.status = 'delivered'
   and (o.cod_collected_at at time zone 'Africa/Tunis')::date = (now() at time zone 'Africa/Tunis')::date
$$;
grant execute on function public.mk_driver_cash_today() to authenticated;

-- ================================================================ 13. Tableau de bord admin enrichi
create or replace function public.mk_admin_insights() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return jsonb_build_object(
    'days', (select coalesce(jsonb_agg(jsonb_build_object('day', d::date, 'orders', coalesce(x.n, 0), 'sales', coalesce(x.s, 0)) order by d), '[]')
               from generate_series(current_date - 13, current_date, interval '1 day') d
               left join (select created_at::date dd, count(*) n, sum(subtotal - coalesce(discount, 0)) filter (where status not in ('rejected', 'cancelled')) s
                            from mk.orders where created_at > current_date - 14 group by 1) x on x.dd = d::date),
    'commission_30d', (select coalesce(sum(commission), 0) from mk.orders where status = 'delivered' and created_at > now() - interval '30 days'),
    'commission_all', (select coalesce(sum(commission), 0) from mk.orders where status = 'delivered'),
    'disputes_open', (select count(*) from mk.disputes where status = 'open'),
    'requests_open', (select count(*) from mk.product_requests where status = 'open'),
    'waiting_assignment', (select count(*) from mk.orders where status = 'awaiting_assignment'),
    'most_refused', (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'refused', x.r, 'total', x.t) order by x.r desc), '[]') from (
        select m.id, m.name, count(*) filter (where o.status in ('refused', 'failed', 'returning', 'returned')) r, count(*) t
          from mk.orders o join mk.merchants m on m.id = o.merchant_id
         where o.created_at > now() - interval '60 days' group by m.id
        having count(*) filter (where o.status in ('refused', 'failed', 'returning', 'returned')) > 0
         order by 3 desc limit 5) x));
end $$;
grant execute on function public.mk_admin_insights() to authenticated;

-- ================================================================ 14. Exports comptables (CSV / Excel)
create or replace function public.mk_export_orders(p_from date, p_to date, p_all boolean default false) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare me uuid := mk.my_merchant(); adm boolean := mk.is_admin();
begin
  if not (adm and p_all) and me is null then raise exception 'Réservé.'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'numero', o.number, 'date', to_char(o.created_at at time zone 'Africa/Tunis', 'YYYY-MM-DD HH24:MI'), 'boutique', m.name,
      'client', o.customer_name, 'gouvernorat', o.governorate, 'statut', o.status,
      'sous_total', o.subtotal, 'remise', coalesce(o.discount, 0), 'livraison', o.delivery_fee, 'total', o.total,
      'commission', o.commission, 'encaisse', o.cod_collected, 'societe', c.name) order by o.created_at), '[]')
    from mk.orders o join mk.merchants m on m.id = o.merchant_id left join mk.companies c on c.id = o.company_id
   where ((adm and p_all) or o.merchant_id = me)
     and o.created_at >= p_from and o.created_at < p_to + 1);
end $$;
grant execute on function public.mk_export_orders(date, date, boolean) to authenticated;

-- Les nouvelles fonctions réservées aux comptes ne sont pas ouvertes aux visiteurs
revoke all on function public.mk_request_product(text, text, text, numeric, text) from public, anon;
revoke all on function public.mk_my_requests() from public, anon;
revoke all on function public.mk_admin_requests(text) from public, anon;
revoke all on function public.mk_admin_request_decide(uuid, text, uuid, text) from public, anon;
revoke all on function public.mk_merchant_weekly() from public, anon;
revoke all on function public.mk_product_quick(uuid, numeric, int) from public, anon;
revoke all on function public.mk_company_cash(date) from public, anon;
revoke all on function public.mk_company_cash_confirm(uuid, date, numeric) from public, anon;
revoke all on function public.mk_driver_cash_today() from public, anon;
revoke all on function public.mk_admin_insights() from public, anon;
revoke all on function public.mk_export_orders(date, date, boolean) from public, anon;
revoke all on function mk.daily_summary() from public, anon, authenticated;
revoke all on function mk.refresh_perf(uuid) from public, anon, authenticated;
revoke all on function mk.cash_rows(uuid, date) from public, anon, authenticated;
