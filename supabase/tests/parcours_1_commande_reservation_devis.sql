\set ON_ERROR_STOP 1
\pset tuples_only on
\pset format unaligned
reset role;
-- ===== Préparation : 1 client, 1 commerçant, 1 plombier =====
insert into auth.users(id, email, raw_user_meta_data) values
 ('11111111-1111-1111-1111-111111111111','client@t.tn','{"role":"client","first_name":"Ali","phone":"+21622123456"}'),
 ('22222222-2222-2222-2222-222222222222','shop@t.tn','{"role":"professional","first_name":"Sami"}'),
 ('33333333-3333-3333-3333-333333333333','plomb@t.tn','{"role":"professional","first_name":"Mehdi"}')
 on conflict do nothing;
select set_config('request.jwt.claim.sub','',false);
insert into public.professional_profiles(user_id, business_name, status, account_kind, accepts_bookings, booking_minutes, booking_capacity, governorate_id, delegation_id)
 values ('22222222-2222-2222-2222-222222222222','Lavage Sami','approved','commerce',true,30,2,(select id from governorates limit 1),(select id from delegations limit 1))
 on conflict (user_id) do update set status='approved';
insert into public.professional_profiles(user_id, business_name, status, account_kind, governorate_id, delegation_id)
 values ('33333333-3333-3333-3333-333333333333','Mehdi Plomberie','approved','service',(select id from governorates limit 1),(select id from delegations limit 1))
 on conflict (user_id) do update set status='approved';
insert into public.subscriptions(professional_id, plan_code, months, price, status, payment_method, starts_at, ends_at)
 select u, (select code from subscription_plans limit 1), 1, 0, 'active', 'trial', now()-interval '1 day', now()+interval '30 days'
 from unnest(array['22222222-2222-2222-2222-222222222222'::uuid,'33333333-3333-3333-3333-333333333333'::uuid]) u;
insert into public.commerce_products(id, commerce_id, title, price, stock, is_active)
 values ('44444444-4444-4444-4444-444444444444','22222222-2222-2222-2222-222222222222','Shampooing auto',12.5,10,true) on conflict do nothing;
select 'visible commerce = ' || public.pro_is_public_commerce('22222222-2222-2222-2222-222222222222');
select 'visible plombier = ' || public.pro_is_public('33333333-3333-3333-3333-333333333333');

-- ===== A. COMMANDE : client -> commerçant =====
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select public.create_commerce_order('22222222-2222-2222-2222-222222222222','pickup',null,null,'Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":2}]',null,0) as order_id \gset
reset role; select 'A1 commande créée, statut = ' || status from commerce_orders where id = :'order_id';
select 'A2 notif commerçant = ' || count(*) from notifications where user_id='22222222-2222-2222-2222-222222222222' and kind='commerce_order_new';
set role authenticated; select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
select 'A3 commerçant voit la commande = ' || count(*) from jsonb_array_elements(public.my_commerce_orders('merchant')) e where e->>'id' = :'order_id';
select public.commerce_order_action(:'order_id','accept',null,null,null);
reset role; select 'A4 acceptée, stock = ' || stock from commerce_products where id='44444444-4444-4444-4444-444444444444';
set role authenticated; select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
select public.commerce_order_action(:'order_id','preparing',null,null,null);
select public.commerce_order_action(:'order_id','ready',null,null,null);
select public.commerce_order_action(:'order_id','complete',null,null,null);
reset role; select 'A5 statut final = ' || status || ', points = ' || points_earned from commerce_orders where id = :'order_id';
select 'A6 notifs client = ' || count(*) from notifications where user_id='11111111-1111-1111-1111-111111111111' and kind='commerce_order_status';

-- ===== B. RÉSERVATION chez le commerce =====
reset role; select set_config('request.jwt.claim.sub','',false);
insert into availability_rules(user_id, weekday, start_time, end_time)
 select u, d, '08:00', '18:00' from unnest(array['22222222-2222-2222-2222-222222222222'::uuid,'33333333-3333-3333-3333-333333333333'::uuid]) u, generate_series(1,7) d
 where not exists (select 1 from availability_rules r where r.user_id = u and r.weekday = d);
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select slot_start as slot from public.commerce_slots('22222222-2222-2222-2222-222222222222', current_date + 1) where free > 0 order by 1 limit 1 \gset
select 'B1 premier créneau libre = ' || :'slot';
select public.create_commerce_booking('22222222-2222-2222-2222-222222222222', :'slot', null, 2, 'Lavage complet') as cb \gset
reset role; select 'B2 réservation créée, statut = ' || status from commerce_bookings where id = :'cb';
select 'B3 notif commerçant = ' || count(*) from notifications where user_id='22222222-2222-2222-2222-222222222222' and kind like 'cbooking%';
set role authenticated; select set_config('request.jwt.claim.sub','22222222-2222-2222-2222-222222222222',false);
select public.commerce_booking_action(:'cb','confirm');
reset role; select 'B4 confirmée, statut = ' || status from commerce_bookings where id = :'cb';
select 'B5 notif client = ' || count(*) from notifications where user_id='11111111-1111-1111-1111-111111111111' and kind like 'cbooking%';

-- ===== C. DEMANDE DE DEVIS : client -> plombier -> devis -> rendez-vous =====
reset role; select set_config('request.jwt.claim.sub','',false);
select id as cat from categories where slug='plomberie' \gset
insert into professional_categories(user_id, category_id) values ('33333333-3333-3333-3333-333333333333', :'cat') on conflict do nothing;
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select public.create_quote_request(:'cat', null, 'repair', 'Fuite sous l''évier de la cuisine', 'soon',
  (select id from governorates limit 1), (select id from delegations limit 1), 'Centre', 'Rue de Marseille 10', null, null, current_date + 2, 'morning',
  array['33333333-3333-3333-3333-333333333333'::uuid], '[]'::jsonb) as req \gset
reset role; select 'C1 demande créée, statut = ' || status from requests where id = :'req';
select 'C2 notif plombier = ' || count(*) from notifications where user_id='33333333-3333-3333-3333-333333333333';
set role authenticated; select set_config('request.jwt.claim.sub','33333333-3333-3333-3333-333333333333',false);
select public.submit_offer(:'req', '[{"label":"Main d''oeuvre","amount":"60"},{"label":"Joint","amount":"15"}]', 1, 7, 'Je passe demain', null) as offer \gset
reset role; select 'C3 devis envoyé : ' || total_price || ' TND, statut = ' || status from offers where request_id = :'req';
select 'C4 notif client (devis) = ' || count(*) from notifications where user_id='11111111-1111-1111-1111-111111111111' and kind like '%offer%';
select id as offer_id from offers where request_id = :'req' \gset
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select public.accept_offer(:'offer_id');
select slot_start as pslot from public.available_slots('33333333-3333-3333-3333-333333333333', current_date + 2, 3, 60) order by 1 limit 1 \gset
select public.create_booking(:'req', :'pslot') as bk \gset
reset role; select 'C5 rendez-vous créé, statut = ' || status from bookings where id = :'bk';
set role authenticated; select set_config('request.jwt.claim.sub','33333333-3333-3333-3333-333333333333',false);
select public.booking_action(:'bk','on_way',null); select public.booking_action(:'bk','start',null); select public.booking_action(:'bk','finish',null);
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select public.booking_action(:'bk','confirm',null);
reset role; select 'C6 statut final = ' || status from bookings where id = :'bk';
select 'C7 notifs : client ' || (select count(*) from notifications where user_id='11111111-1111-1111-1111-111111111111') || ', plombier ' || (select count(*) from notifications where user_id='33333333-3333-3333-3333-333333333333');

-- ===== D. ÉCRAN DE COMMANDE : premier passage d'un client dans une boutique (fidélité + points) =====
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select 'D1 profil fidélité (crée le code parrainage) : ' || (public.my_commerce_loyalty_profile('22222222-2222-2222-2222-222222222222') ? 'referral_code');
