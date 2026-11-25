\set ON_ERROR_STOP 1
\pset tuples_only on
\pset format unaligned
\set CL '''11111111-1111-1111-1111-111111111111'''
\set SH '''22222222-2222-2222-2222-222222222222'''
\set PL '''33333333-3333-3333-3333-333333333333'''
\set AD '''55555555-5555-5555-5555-555555555555'''
\set P2 '''66666666-6666-6666-6666-666666666666'''
reset role;
select set_config('request.jwt.claim.sub','',false); select set_config('request.jwt.claims','',false);
insert into auth.users(id, email, raw_user_meta_data) values
 (:AD,'admin@t.tn','{"first_name":"Admin"}'),
 (:P2,'plomb2@t.tn','{"role":"professional","first_name":"Karim"}') on conflict do nothing;
update profiles set role='admin_main' where id=:AD;
insert into professional_profiles(user_id, business_name, status, account_kind, governorate_id, delegation_id)
 values (:P2,'Karim Services','approved','service',(select id from governorates limit 1),(select id from delegations limit 1)) on conflict (user_id) do nothing;
insert into professional_categories(user_id, category_id) select :P2, id from categories where slug='plomberie' on conflict do nothing;
insert into subscriptions(professional_id, plan_code, months, price, status, payment_method, starts_at, ends_at)
 select :P2, 'monthly', 1, 0, 'active', 'trial', now()-interval '1 day', now()+interval '10 days'
 where not exists (select 1 from subscriptions where professional_id=:P2);
update commerce_products set stock = 10;

-- ===== D. LIVRAISON + COUPON =====
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.set_commerce_delivery_settings(true, 3, 10, array['Menzah 6','Ennasr']);
select public.save_commerce_coupon(null,'BIENVENUE','percent',10,0,100,now()+interval '30 days',true) is not null as coupon_ok \gset
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.create_commerce_order(:SH,'delivery','Menzah 6','Rue 12, Menzah 6','Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":2}]','BIENVENUE',0) as o2 \gset
reset role; select 'D1 livraison : sous-total ' || subtotal || ', remise ' || discount || ', frais ' || delivery_fee || ', total ' || total from commerce_orders where id=:'o2';
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.commerce_order_action(:'o2','accept',null,null,null);
select public.commerce_order_action(:'o2','preparing',null,null,null);
select public.commerce_order_action(:'o2','ready',null,null,null);
select public.commerce_order_action(:'o2','assign_driver',null,'Hamza','+21698123456');
select public.commerce_order_action(:'o2','picked_up',null,null,null);
select public.commerce_order_action(:'o2','on_the_way',null,null,null);
select public.commerce_order_action(:'o2','complete',null,null,null);
reset role; select 'D2 statut ' || status || ', livreur ' || driver_name || ', points ' || points_earned from commerce_orders where id=:'o2';

-- ===== E. REFUS / ANNULATION / ANNULATION CLIENT =====
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.create_commerce_order(:SH,'pickup',null,null,'Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]',null,0) as o3 \gset
select public.create_commerce_order(:SH,'pickup',null,null,'Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":3}]',null,0) as o4 \gset
select public.create_commerce_order(:SH,'pickup',null,null,'Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]',null,0) as o5 \gset
reset role; select stock as stock_avant from commerce_products where id='44444444-4444-4444-4444-444444444444' \gset
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.commerce_order_action(:'o3','reject','Rupture de stock',null,null);
select public.commerce_order_action(:'o4','accept',null,null,null);
select public.commerce_order_action(:'o4','cancel','Client injoignable',null,null);
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.commerce_order_action(:'o5','cancel','Je me suis trompé',null,null);
reset role; select 'E1 refusée=' || (select status from commerce_orders where id=:'o3') || ', annulée commerçant=' || (select status from commerce_orders where id=:'o4') || ', annulée client=' || (select status from commerce_orders where id=:'o5');
select 'E2 stock avant=' || :'stock_avant' || ' après=' || stock || ' (doit être égal)' from commerce_products where id='44444444-4444-4444-4444-444444444444';

-- ===== F. AVIS SUR COMMANDE =====
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.submit_commerce_review(:'o2', null, 5, 'Livraison rapide, merci') is not null as rv \gset
reset role; select 'F1 avis commerce enregistrés = ' || count(*) from commerce_reviews where order_id=:'o2';

-- ===== G. RÉSERVATION refusée et annulée par le client =====
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select slot_start as s2 from public.commerce_slots(:SH, current_date + 2) where free > 0 order by 1 limit 1 \gset
select public.create_commerce_booking(:SH, :'s2', null, 1, null) as cb2 \gset
select slot_start as s3 from public.commerce_slots(:SH, current_date + 3) where free > 0 order by 1 limit 1 \gset
select public.create_commerce_booking(:SH, :'s3', null, 1, null) as cb3 \gset
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.commerce_booking_action(:'cb2','decline');
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.commerce_booking_action(:'cb3','cancel');
reset role; select 'G1 refusée=' || (select status from commerce_bookings where id=:'cb2') || ', annulée client=' || (select status from commerce_bookings where id=:'cb3');

-- ===== H. DEVIS à 2 pros : un refuse, l'autre envoie, client compare/refuse/accepte, avis, reprogrammation =====
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.create_quote_request((select id from categories where slug='plomberie'), null, 'repair', 'Chauffe-eau en panne depuis hier', 'urgent',
  (select id from governorates limit 1), (select id from delegations limit 1), 'Centre', 'Rue de Rome 5', null, null, current_date + 3, 'afternoon',
  array[:PL::uuid, :P2::uuid], '[]'::jsonb) as rq \gset
set role authenticated; select set_config('request.jwt.claim.sub',:P2,false);
select public.decline_request(:'rq','Pas disponible cette semaine');
set role authenticated; select set_config('request.jwt.claim.sub',:PL,false);
select public.submit_offer(:'rq','[{"label":"Réparation","amount":"90"}]',1,7,'OK',null) as of1 \gset
reset role; select 'H1 statuts assignations : ' || string_agg(status, ', ' order by status) from request_assignments where request_id=:'rq';
-- conversation client <-> pro
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.open_conversation(:'rq', :PL) as conv \gset
select public.send_message(:'conv','Bonjour, vous pouvez venir à 15h ?', null) is not null as m1 \gset
set role authenticated; select set_config('request.jwt.claim.sub',:PL,false);
select 'H2 messages non lus pour le pro = ' || unread from public.my_conversations() where id=:'conv';
select public.send_message(:'conv','Oui, à 15h c''est bon.', null) is not null as m2 \gset
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.accept_offer(:'of1');
select slot_start as ps from public.available_slots(:PL, current_date + 3, 3, 60) order by 1 limit 1 \gset
select public.create_booking(:'rq', :'ps') as bk2 \gset
select slot_start as ps2 from public.available_slots(:PL, current_date + 4, 3, 60) order by 1 limit 1 \gset
select public.request_booking_reschedule(:'bk2', :'ps2') as rs \gset
set role authenticated; select set_config('request.jwt.claim.sub',:PL,false);
select public.booking_reschedule_action(:'rs','accept');
reset role; select 'H3 rendez-vous reprogrammé : ' || (starts_at = :'ps2'::timestamptz) from bookings where id=:'bk2';
set role authenticated; select set_config('request.jwt.claim.sub',:PL,false);
select public.booking_action(:'bk2','start',null); select public.booking_action(:'bk2','finish',null);
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.booking_action(:'bk2','confirm',null);
select public.submit_review(:'bk2', 4, 'Travail propre') is not null as rv2 \gset
reset role; select 'H4 rendez-vous=' || (select status from bookings where id=:'bk2') || ', avis=' || (select rating from reviews where booking_id=:'bk2');
-- demande annulée par le client
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.create_quote_request((select id from categories where slug='plomberie'), null, 'repair', 'Petite fuite au lavabo de la salle de bain', 'flexible',
  (select id from governorates limit 1), (select id from delegations limit 1), 'Centre', 'Rue de Rome 5', null, null, null, null,
  array[:PL::uuid], '[]'::jsonb) as rq2 \gset
select public.cancel_request(:'rq2');
reset role; select 'H5 demande annulée : ' || status from requests where id=:'rq2';

-- ===== I. CHAT COMMERCE =====
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.open_commerce_conversation(:SH, :'o2') as cc \gset
select public.send_commerce_message(:'cc','Merci pour la livraison !', null) is not null as cm \gset
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select 'I1 messages commerce vus par le commerçant = ' || jsonb_array_length(public.my_commerce_messages(:'cc'));

-- ===== J. PROMO : commerçant -> admin -> visible client =====
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.save_promotion(null,'-20% sur le lavage complet','Tout le mois de décembre',null,current_date + 20) as promo \gset
reset role; select 'J1 promo créée, statut = ' || status from promotions where id=:'promo';
set role authenticated; select set_config('request.jwt.claim.sub',:AD,false); select set_config('request.jwt.claims','{"aal":"aal2"}',false);
select public.admin_review_promotion(:'promo','approve',null);
select set_config('request.jwt.claims','',false);
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select 'J2 promos visibles par le client = ' || jsonb_array_length(public.promotions_near(null,null,null,(select id from governorates limit 1),null,20));

-- ===== K. ABONNEMENT : pro demande -> admin confirme =====
set role authenticated; select set_config('request.jwt.claim.sub',:P2,false);
select public.request_subscription('quarterly') as sub \gset
reset role; select 'K1 demande abonnement : ' || status from subscriptions where id=:'sub';
set role authenticated; select set_config('request.jwt.claim.sub',:AD,false); select set_config('request.jwt.claims','{"aal":"aal2"}',false);
select 'K2 admin : ' || public.admin_confirm_sub(:'sub','cash');
select set_config('request.jwt.claims','',false);
reset role; select 'K3 abonnement : ' || status || ', visible=' || public.pro_is_public(:P2) from subscriptions where id=:'sub';

-- ===== L. FACTURE, FAVORIS, NOTIFICATIONS LUES =====
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.create_commerce_invoice('Client comptoir', null, '[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]') as inv \gset
reset role; select 'L1 facture ' || number || ' total ' || total from commerce_invoices where id=:'inv';
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
insert into favorites(user_id, professional_id) values (:CL, :SH) on conflict do nothing;
select 'L2 favoris client = ' || count(*) from favorites where user_id=:CL;
select public.mark_notifications_read(array(select id from notifications where user_id=:CL));
select 'L3 notifications non lues = ' || count(*) from notifications where user_id=:CL and not is_read;
