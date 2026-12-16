-- 117 : livraison « acheter depuis un post » à prix fixe (10 DT par défaut, modifiable dans app_settings.social_orders.delivery_fee)
-- (appliquée en production le 2026-12-17 ; voir aussi social_estimate dans 116)
update app_settings set value = value || '{"delivery_fee": 10}'::jsonb
 where key = 'social_orders' and not (value ? 'delivery_fee');
