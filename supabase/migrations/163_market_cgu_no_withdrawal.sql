-- CGU v2 : retrait de l'article « Droit de retour » (demande du propriétaire), renumérotation.
with c as (select value->>'cgu' t from mk.settings where key='legal_pages'),
n as (select regexp_replace(t, E'5\\. Droit de retour\\n[^\\n]*\\n\\n', '') t from c),
r as (select replace(replace(replace(replace(replace(t, E'\n6. Garantie', E'\n5. Garantie'), E'\n7. Produits', E'\n6. Produits'), E'\n8. Responsabilité', E'\n7. Responsabilité'), E'\n9. Données', E'\n8. Données'), E'\n10. Droit applicable', E'\n9. Droit applicable') t from n)
update mk.settings s set value = s.value || jsonb_build_object('cgu', r.t, 'version', coalesce((s.value->>'version')::int,1)+1)
from r where s.key='legal_pages' and position('Droit de retour' in s.value->>'cgu') > 0;
