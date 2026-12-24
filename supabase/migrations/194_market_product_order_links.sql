-- Lien de commande par produit (lena.tn/p/<id>) : il ouvre directement le produit sur le site de la boutique, prêt à commander.
-- mk_share_index donne l'adresse du site (pages de partage générées) ; mk_product_link sert aux produits ajoutés depuis.
create or replace function public.mk_share_index() returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object(
    'products', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'price', p.price, 'image', p.images[1],
                   'description', left(coalesce(p.description, ''), 200), 'store', m.name, 'slug', case when mk.site_visible(m) then m.slug end)), '[]')
                 from mk.products p join mk.merchants m on m.id = p.merchant_id where p.active and mk.merchant_public(m)),
    'stores', (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'name', m.name, 'image', coalesce(m.logo_path, m.cover_path),
                 'description', left(coalesce(m.description, ''), 200), 'verified', m.verification = 'approved', 'slug', case when mk.site_visible(m) then m.slug end)), '[]')
               from mk.merchants m where mk.merchant_public(m)))
$$;

-- Où ouvrir un produit : l'adresse du site de sa boutique (rien d'autre que le nom, le prix et la photo, déjà publics)
create or replace function public.mk_product_link(p_id uuid) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('slug', m.slug, 'name', p.name, 'price', p.price, 'image', p.images[1], 'store', m.name)
    from mk.products p join mk.merchants m on m.id = p.merchant_id
   where p.id = p_id and p.active and m.slug is not null and mk.site_visible(m)
$$;
grant execute on function public.mk_product_link(uuid) to anon, authenticated;

do $$
declare d text;
begin
  d := pg_get_functiondef('mk.selftest_body()'::regprocedure);
  if position('mk_product_link' in d) = 0 then
    d := replace(d, '''mk_product'', ''mk_product_view'',', '''mk_product'', ''mk_product_link'', ''mk_product_view'',');
    execute d;
  end if;
end $$;
