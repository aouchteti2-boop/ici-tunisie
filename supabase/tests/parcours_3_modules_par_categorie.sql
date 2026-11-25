\set ON_ERROR_STOP 0
\pset tuples_only on
\pset format unaligned
reset role;
insert into professional_categories(user_id, category_id) select '22222222-2222-2222-2222-222222222222', id from categories where slug='lavage-auto' on conflict do nothing;
update commerce_products set stock = 10;
select 'caps lavage = ' || public.commerce_capabilities('22222222-2222-2222-2222-222222222222')::text; -- ('22222222-2222-2222-2222-222222222222');
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select 'commande chez lavage : ' || coalesce(public.create_commerce_order('22222222-2222-2222-2222-222222222222','pickup',null,null,'Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]',null,0)::text,'');
select slot_start as s from public.commerce_slots('22222222-2222-2222-2222-222222222222', current_date + 5) where free > 0 order by 1 limit 1 \gset
select 'réservation chez lavage : ' || (public.create_commerce_booking('22222222-2222-2222-2222-222222222222', :'s', null, 1, null) is not null);
reset role;
delete from professional_categories where user_id='22222222-2222-2222-2222-222222222222';
insert into professional_categories(user_id, category_id) select '22222222-2222-2222-2222-222222222222', id from categories where slug='cafes';
set role authenticated; select set_config('request.jwt.claim.sub','11111111-1111-1111-1111-111111111111',false);
select 'livraison chez café : ' || coalesce(public.create_commerce_order('22222222-2222-2222-2222-222222222222','delivery','Menzah 6','Rue 1','Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]',null,0)::text,'');
select 'retrait chez café : ' || (public.create_commerce_order('22222222-2222-2222-2222-222222222222','pickup',null,null,'Ali','+21622123456','[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]',null,0) is not null);
reset role; delete from professional_categories where user_id='22222222-2222-2222-2222-222222222222';
