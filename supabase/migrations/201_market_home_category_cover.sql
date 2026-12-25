-- 201 : accueil client (C2) : chaque catégorie reçoit une photo (produit le plus vendu de la catégorie)
do $p$ declare d text; begin
  d := pg_get_functiondef('public.mk_home()'::regprocedure);
  if position('''cover''' in d) = 0 then
    d := replace(d, 'select coalesce(jsonb_agg(to_jsonb(c) order by c.sort), ''[]'') from mk.categories c',
      'select coalesce(jsonb_agg(to_jsonb(c) || jsonb_build_object(''cover'', (select p.images[1] from mk.products p join mk.merchants m on m.id = p.merchant_id where p.category_id = c.id and p.active and not coalesce(p.admin_hidden, false) and mk.merchant_public(m) and coalesce(array_length(p.images, 1), 0) > 0 order by p.sold desc, p.created_at desc limit 1)) order by c.sort), ''[]'') from mk.categories c');
    if position('''cover''' in d) = 0 then raise exception 'patch mk_home impossible'; end if;
    execute d;
  end if;
end $p$;
