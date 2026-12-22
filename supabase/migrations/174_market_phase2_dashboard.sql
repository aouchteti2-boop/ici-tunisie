-- Phase 2 : espace commerçant en deux modes (Simple, Pro), écran des clients, statistiques par produit.

alter table mk.merchants add column if not exists mode text not null default 'pro';
do $$ begin
  alter table mk.merchants add constraint merchants_mode_check check (mode in ('simple', 'pro'));
exception when duplicate_object then null; end $$;

create or replace function public.mk_merchant_mode_set(p_mode text) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if p_mode not in ('simple', 'pro') then raise exception 'Mode inconnu.'; end if;
  update mk.merchants set mode = p_mode, updated_at = now() where owner_id = auth.uid();
  if not found then raise exception 'Réservé aux commerçants.'; end if;
end $$;

-- Clients du commerçant : regroupés par numéro de téléphone (avec ou sans compte)
create or replace function public.mk_merchant_customers(p_q text default null, p_sort text default 'recent', p_limit int default 50, p_offset int default 0)
returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid; q text := nullif(lower(btrim(coalesce(p_q, ''))), '');
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  return jsonb_build_object(
    'total', (select count(distinct coalesce(o.phone8, o.client_id::text)) from mk.orders o where o.merchant_id = m),
    'items', coalesce((select jsonb_agg(to_jsonb(c)) from (
      select coalesce(o.phone8, o.client_id::text) as key,
             (array_agg(o.customer_name order by o.created_at desc))[1] as name,
             (array_agg(o.phone order by o.created_at desc))[1] as phone,
             (array_agg(o.governorate order by o.created_at desc))[1] as governorate,
             count(*) as orders,
             count(*) filter (where o.status = 'delivered') as delivered,
             count(*) filter (where o.status in ('refused', 'failed', 'returned', 'returning')) as refused,
             coalesce(sum(o.total) filter (where o.status = 'delivered'), 0) as spent,
             max(o.created_at) as last_order,
             (array_agg(o.id order by o.created_at desc))[1] as last_order_id,
             (select count(*) from mk.refusals r where r.status = 'counted' and r.phone8 = max(o.phone8)) as refusals_all_shops
        from mk.orders o
       where o.merchant_id = m
         and (q is null or lower(coalesce(o.customer_name, '')) like '%' || q || '%' or coalesce(o.phone, '') like '%' || q || '%')
       group by coalesce(o.phone8, o.client_id::text)
       order by case when p_sort = 'spent' then coalesce(sum(o.total) filter (where o.status = 'delivered'), 0) end desc nulls last,
                case when p_sort = 'orders' then count(*) end desc nulls last,
                max(o.created_at) desc
       offset greatest(coalesce(p_offset, 0), 0) limit least(greatest(coalesce(p_limit, 50), 1), 100)) c), '[]'));
end $$;

-- Statistiques par produit : vues, commandes, quantités, chiffre d'affaires, taux de conversion
create or replace function public.mk_merchant_product_stats(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare m uuid; n int := least(greatest(coalesce(p_days, 30), 7), 365); since date := (now() at time zone 'Africa/Tunis')::date - n + 1;
begin
  select id into m from mk.merchants where owner_id = auth.uid() order by created_at limit 1;
  if m is null then raise exception 'Réservé aux commerçants.'; end if;
  return jsonb_build_object('days', n, 'items', coalesce((select jsonb_agg(to_jsonb(x) order by x.revenue desc, x.views desc) from (
    select p.id, p.name, p.price, p.stock, p.active, p.images[1] as image,
           coalesce((select sum(v.n) from mk.product_views v where v.product_id = p.id and v.day >= since), 0) as views,
           coalesce(s.orders, 0) as orders, coalesce(s.qty, 0) as qty, coalesce(s.revenue, 0) as revenue,
           coalesce(s.delivered, 0) as delivered, coalesce(s.refused, 0) as refused
      from mk.products p
      left join (
        select (it->>'product_id')::uuid as pid, count(distinct o.id) as orders, sum(coalesce((it->>'qty')::int, 1)) as qty,
               sum(coalesce((it->>'total')::numeric, 0)) filter (where o.status = 'delivered') as revenue,
               count(distinct o.id) filter (where o.status = 'delivered') as delivered,
               count(distinct o.id) filter (where o.status in ('refused', 'failed', 'returned', 'returning')) as refused
          from mk.orders o cross join lateral jsonb_array_elements(o.items) it
         where o.merchant_id = m and o.created_at >= since and it ? 'product_id'
         group by 1) s on s.pid = p.id
     where p.merchant_id = m) x), '[]'));
end $$;

revoke all on function public.mk_merchant_mode_set(text), public.mk_merchant_customers(text, text, int, int), public.mk_merchant_product_stats(int) from public, anon;
grant execute on function public.mk_merchant_mode_set(text), public.mk_merchant_customers(text, text, int, int), public.mk_merchant_product_stats(int) to authenticated;

create index if not exists mk_orders_merchant_phone on mk.orders (merchant_id, phone8);
