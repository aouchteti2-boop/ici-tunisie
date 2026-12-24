-- Modèles Pro restaurant / café / produit unique : sections carte (menu), horaires, produit en vedette,
-- avantages, description et caractéristiques ; option de barre d'achat collée en bas (sticky_buy).
do $do$
declare d text;
begin
  select pg_get_functiondef('mk.site_clean(jsonb, uuid, uuid)'::regprocedure) into d;
  if position('''product_hero''' in d) = 0 then
    d := replace(d, '''gallery'', ''newsletter'']', '''gallery'', ''newsletter'', ''menu'', ''hours'', ''product_hero'', ''benefits'', ''specs'']');
    d := replace(d, 'array[''anim'', ''marquee'', ''quick_add'']', 'array[''anim'', ''marquee'', ''quick_add'', ''sticky_buy'']');
    execute d;
  end if;
end $do$;
