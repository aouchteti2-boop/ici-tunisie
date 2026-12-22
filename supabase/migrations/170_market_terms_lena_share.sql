-- Conditions mises à jour : plus de commission pour le commerçant (0 %), LENA se paie sur la livraison
-- (10 DT payés par le client, dont 3 DT reversés à LENA par la société de livraison). Nouvelle version = nouvelle acceptation.
update mk.settings set value = jsonb_set(jsonb_set(value,
    '{text}', to_jsonb(replace(value->>'text', 'payer la commission LENA ;',
      'vendre sans commission (0 %) : LENA se rémunère sur les frais de livraison payés par le client, sans frais pour le commerçant ;'))),
    '{conditions}', (select jsonb_agg(case when c #>> '{}' = 'Accepte la commission LENA'
                                           then to_jsonb('Accepte les frais de livraison LENA payés par le client'::text) else c end)
                       from jsonb_array_elements(value->'conditions') c))
  || jsonb_build_object('version', coalesce((value->>'version')::int, 0) + 1)
where key = 'merchant_terms' and value->>'text' like '%payer la commission LENA ;%';

update mk.settings set value = jsonb_set(jsonb_set(value,
    '{text}', to_jsonb(replace(value->>'text', 'remettre l''argent encaissé au commerçant avec un reçu ;',
      'remettre l''argent encaissé au commerçant avec un reçu ; reverser à LENA sa part sur chaque colis livré (3 DT par colis, sur des frais de livraison de 10 DT) dans les 15 jours ;'))),
    '{conditions}', (value->'conditions') || '["Reverse la part LENA sur chaque colis livré"]'::jsonb)
  || jsonb_build_object('version', coalesce((value->>'version')::int, 0) + 1)
where key = 'company_terms' and value->>'text' not like '%part sur chaque colis%';
