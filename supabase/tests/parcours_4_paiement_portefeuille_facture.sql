\set ON_ERROR_STOP 0
\pset tuples_only on
\pset format unaligned
\set CL '''11111111-1111-1111-1111-111111111111'''
\set SH '''22222222-2222-2222-2222-222222222222'''
reset role; select set_config('request.jwt.claim.sub','',false);
update commerce_products set stock = 10;
-- commande retrait
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.create_commerce_order(:SH,'pickup',null,null,'Ali Ben Salah','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":2}]',null,0) as o \gset
reset role; select 'P1 mode de paiement par défaut = ' || payment_method || ', statut = ' || payment_status from commerce_orders where id=:'o';
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.commerce_order_set_payment(:'o','online');
select public.commerce_order_set_payment(:'o','cash_on_delivery');
-- acceptation : facture automatique au nom du client
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.commerce_order_action(:'o','accept',null,null,null);
reset role; select 'P2 facture auto : ' || count(*) || ' · client = ' || max(customer_name) || ' · total = ' || max(total) from commerce_invoices where order_id=:'o';
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select 'P3 le client voit sa facture : ' || count(*) from commerce_invoices where order_id=:'o';
select 'P4 invoice_id dans la commande : ' || ((e->>'invoice_id') is not null) || ', paiement = ' || (e->>'payment_status') from jsonb_array_elements(public.my_commerce_orders('client')) e where e->>'id' = :'o';
select 'P5 portefeuille avant : à payer = ' || (public.my_wallet()->>'to_pay');
-- encaissement
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select (select total from public.my_revenue()) as rev_avant \gset
select public.commerce_order_mark_paid(:'o');
select 'P6 revenus : avant ' || :'rev_avant' || ' → après ' || (select total from public.my_revenue());
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select 'P7 portefeuille après : payé = ' || (public.my_wallet()->>'total_paid') || ', notif paiement = ' || (select count(*) from notifications where user_id=:CL and kind='commerce_order_paid');
-- commande terminée sans encaissement manuel = payée automatiquement
select public.create_commerce_order(:SH,'pickup',null,null,'Ali Ben Salah','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]',null,0) as o2 \gset
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.commerce_order_action(:'o2','accept',null,null,null);
select public.commerce_order_action(:'o2','preparing',null,null,null);
select public.commerce_order_action(:'o2','ready',null,null,null);
select public.commerce_order_action(:'o2','complete',null,null,null);
reset role; select 'P8 terminée → paiement = ' || payment_status from commerce_orders where id=:'o2';
-- annulation → facture annulée
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.create_commerce_order(:SH,'pickup',null,null,'Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]',null,0) as o3 \gset
set role authenticated; select set_config('request.jwt.claim.sub',:SH,false);
select public.commerce_order_action(:'o3','accept',null,null,null);
select public.commerce_order_action(:'o3','cancel','Produit abîmé, désolé',null,null);
reset role; select 'P9 facture de la commande annulée : ' || status from commerce_invoices where order_id=:'o3';
-- message trop long
set role authenticated; select set_config('request.jwt.claim.sub',:CL,false);
select public.open_commerce_conversation(:SH, :'o') as cc \gset
select 'M1 message 1000 car. : ' || (public.send_commerce_message(:'cc', repeat('a',1000), null) is not null);
select 'M2 message 1001 car. : ' || (public.send_commerce_message(:'cc', repeat('a',1001), null) is not null);
