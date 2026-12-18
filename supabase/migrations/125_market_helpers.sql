-- Nouvelle app LENA — aides en lecture : frais de livraison réels, vérification du panier, statistiques commerçant.
create or replace function public.mk_delivery_fee(p_merchant uuid, p_governorate text) returns numeric
language sql stable security definer set search_path = mk, public as $$
  select coalesce(
    (select coalesce((c.prices->>p_governorate)::numeric, (c.prices->>'default')::numeric)
       from mk.merchants m join mk.companies c on c.id = m.preferred_company and c.status = 'approved' where m.id = p_merchant),
    ((select value from mk.settings where key = 'platform')->>'default_delivery_fee')::numeric, 7)
$$;
grant execute on function public.mk_delivery_fee(uuid, text) to anon, authenticated;

-- Prix, stock et vente flash actuels des produits du panier
create or replace function public.mk_cart_check(p_ids uuid[]) returns jsonb
language sql stable security definer set search_path = mk, public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'stock', p.stock, 'variants', p.variants,
      'available', p.active and mk.merchant_public(m), 'flash', mk.flash_for(p.id))), '[]')
    from mk.products p join mk.merchants m on m.id = p.merchant_id where p.id = any(p_ids)
$$;
grant execute on function public.mk_cart_check(uuid[]) to anon, authenticated;

create or replace function public.mk_merchant_stats() returns jsonb
language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'days', (select coalesce(jsonb_agg(jsonb_build_object('day', d::date, 'orders', coalesce(x.n, 0), 'sales', coalesce(x.s, 0)) order by d), '[]')
               from generate_series(current_date - 13, current_date, interval '1 day') d
               left join (select created_at::date dd, count(*) n, sum(subtotal) filter (where status not in ('rejected', 'cancelled')) s
                            from mk.orders where merchant_id = mk.my_merchant() and created_at > current_date - 14 group by 1) x on x.dd = d::date),
    'low_stock', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'stock', stock, 'image', images[1]) order by stock), '[]')
                    from (select * from mk.products where merchant_id = mk.my_merchant() and active and stock <= 3 order by stock limit 10) p),
    'top', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name, 'sold', sold, 'image', images[1]) order by sold desc), '[]')
              from (select * from mk.products where merchant_id = mk.my_merchant() and sold > 0 order by sold desc limit 5) p),
    'acceptance', (select round(100.0 * count(*) filter (where status not in ('pending_merchant', 'rejected')) / nullif(count(*) filter (where status <> 'pending_merchant'), 0))
                     from mk.orders where merchant_id = mk.my_merchant()))
$$;
grant execute on function public.mk_merchant_stats() to authenticated;
