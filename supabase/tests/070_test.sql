begin;
select pro_is_public_commerce('22222222-2222-2222-2222-222222222222') as boutique_visible;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
create temp table o as select create_commerce_order('22222222-2222-2222-2222-222222222222', 'pickup', null, null, 'Ali', '+21622111222',
  '[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]'::jsonb, null, 0) as id;
create temp table r as select recurring_order_from_order((select id from o), array[1,2,3,4,5,6,7]::smallint[], '07:00') as id;
select next_run_at > now() as prochaine_ok, extract(hour from next_run_at at time zone 'Africa/Tunis') as heure from recurring_orders where id=(select id from r);
-- forcer l'échéance et lancer la tâche (sans utilisateur connecté)
update recurring_orders set next_run_at = now() - interval '1 min' where id=(select id from r);
select set_config('request.jwt.claim.sub', '', true);
select recurring_orders_tick() as passees;
select last_order_id is not null as commande_creee, last_error from recurring_orders where id=(select id from r);
select count(*) as commandes_client from commerce_orders where client_id='11111111-1111-1111-1111-111111111111';
-- groupe
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
create temp table g as select group_order_create('22222222-2222-2222-2222-222222222222', 'Bureau', 60,
  '[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]'::jsonb) as code;
select length(code) from g;
select set_config('request.jwt.claim.sub', '730bb929-cdda-467b-be44-50e304901526', true);
select (group_order_join((select code from g)))->>'is_member';
select (group_order_set_items((select code from g), '[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":2}]'::jsonb))->>'total' as total;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select group_order_combined((select code from g));
create temp table o2 as select create_commerce_order('22222222-2222-2222-2222-222222222222', 'pickup', null, null, 'Ali', '+21622111222',
  group_order_combined((select code from g)), null, 0) as id;
select (group_order_attach((select code from g), (select id from o2)))->>'status';
select data from notifications where kind='group_order_placed' order by created_at desc limit 1;
rollback;
