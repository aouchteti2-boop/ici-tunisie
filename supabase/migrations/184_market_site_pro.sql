-- Modèles « Pro » : nouvelles sections (diaporama, atouts, catégories, onglets, offre, avis, galerie, WhatsApp),
-- en-tête « boutique » avec menu, grand pied de page, carte produit « pro ».
do $do$
declare d text;
begin
  select pg_get_functiondef('mk.site_clean(jsonb, uuid, uuid)'::regprocedure) into d;
  if position('''slides''' in d) = 0 then
    d := replace(d, '''video'', ''about'']', '''video'', ''about'', ''slides'', ''features'', ''cats'', ''tabs'', ''deal'', ''reviews'', ''gallery'', ''newsletter'']');
    d := replace(d, '^(classic|center|minimal|color|dark)$', '^(store|classic|center|minimal|color|dark)$');
    d := replace(d, '^(classic|minimal|overlay|shadow|outline|glass)$', '^(pro|classic|minimal|overlay|shadow|outline|glass)$');
    d := replace(d, '(''price'', ''^(plain|tag)$''),', '(''price'', ''^(plain|tag)$''), (''footer'', ''^(simple|big)$''),');
    execute d;
  end if;
end $do$;
