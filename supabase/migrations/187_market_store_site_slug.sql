-- Page boutique de l'app : renvoie aussi l'adresse du site de la boutique (/b/<nom>) quand il est publié,
-- pour afficher le bouton « Voir le site de la boutique » aux clients.
create or replace function public.mk_store(p_id uuid)
 returns jsonb language sql stable security definer set search_path to 'mk', 'public'
as $$
  select mk.merchant_card(m) || jsonb_build_object('terms', mk.terms_for(m),
    'site_slug', case when m.slug is not null and m.site is not null then m.slug end,
    'products_total', (select count(*) from mk.products p where p.merchant_id = m.id and p.active),
    'products', (select coalesce(jsonb_agg(mk.product_card(p, m) order by p.created_at desc, p.id), '[]')
                   from mk.products p where p.id in (select q.id from mk.products q where q.merchant_id = m.id and q.active order by q.created_at desc, q.id limit 60)))
    from mk.merchants m where m.id = p_id and (mk.merchant_public(m) or m.owner_id = auth.uid() or mk.is_admin())
$$;
