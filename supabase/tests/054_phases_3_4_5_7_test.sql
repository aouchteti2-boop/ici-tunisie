-- Tests locaux de la migration 054 (base de test, jamais en production). Tout est annulé (rollback).
\set ON_ERROR_STOP 0
\pset tuples_only on
\pset format unaligned
begin;
insert into app_settings(key, value) values ('require_subscription', 'false'::jsonb) on conflict (key) do update set value = 'false'::jsonb;
-- produit concurrent pour la comparaison
insert into commerce_products (id, commerce_id, title, price, stock) values ('77777777-7777-7777-7777-777777777777','66666666-6666-6666-6666-666666666666','Shampooing auto premium', 11, 5);
-- commerçant : vente flash 2 unités
set local role authenticated;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
select 'flash', public.create_flash_offer('', null, 3, '44444444-4444-4444-4444-444444444444', 9.9, 2) is not null;
select 'info', public.product_flash_info('44444444-4444-4444-4444-444444444444')->>'left';
select 'trust', public.pro_trust('22222222-2222-2222-2222-222222222222')->'badges';
-- client
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select 'near', count(*), max(left_count) from public.flash_offers_near(36.8, 10.18, 20);
select 'cmp', business_name, price from public.compare_prices('44444444-4444-4444-4444-444444444444');
select 'alert', public.toggle_stock_alert('44444444-4444-4444-4444-444444444444');
select 'points', count(*) from public.my_points();
select 'daily', jsonb_array_length(public.my_daily()->'flash'), public.my_daily()->'points';
select 'sos_cand', count(*) from public.sos_candidates('880ac17d-75cc-451c-a2cb-5aa315d19f78', 1::smallint, 1);
select 'sos', public.create_sos_request('880ac17d-75cc-451c-a2cb-5aa315d19f78', 'Fuite d''eau importante sous l''évier', 1::smallint, 1, 'Centre', 'Rue 1');
reset role;
-- retour en stock
update commerce_products set availability='out', stock=0 where id='44444444-4444-4444-4444-444444444444';
update commerce_products set availability='available', stock=5 where id='44444444-4444-4444-4444-444444444444';
select 'bis', count(*) from notifications where kind='back_in_stock' and user_id='11111111-1111-1111-1111-111111111111';
select 'sosnotif', count(*) from notifications where kind='sos_request';
-- commande : 3 unités au prix flash -> refus, 2 -> ok
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
savepoint s1;
select 'order3', public.create_commerce_order('22222222-2222-2222-2222-222222222222', 'pickup', null, null, 'Ali', '+21650000000', '[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":3}]'::jsonb, null, 0) is not null;
rollback to s1;
select 'order2', public.create_commerce_order('22222222-2222-2222-2222-222222222222', 'pickup', null, null, 'Ali', '+21650000000', '[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":2}]'::jsonb, null, 0) is not null;
select 'after', public.product_flash_price('44444444-4444-4444-4444-444444444444');
-- admin
select set_config('request.jwt.claim.sub', '55555555-5555-5555-5555-555555555555', true), set_config('request.jwt.claims', '{"sub":"55555555-5555-5555-5555-555555555555","aal":"aal2"}', true);
select 'stats', jsonb_array_length(public.admin_stats(7)->'series'), public.admin_stats(7)->'totals'->>'sos';
select 'camp', public.admin_send_campaign('Bienvenue', 'Découvrez Houmti Live dans votre 7ouma', 'client', null);
select 'camps', jsonb_array_length(public.admin_list_campaigns());
rollback;
