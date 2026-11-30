\pset tuples_only on
\pset format unaligned
begin;
insert into app_settings(key, value) values ('require_subscription', 'false'::jsonb) on conflict (key) do update set value = 'false'::jsonb;
update commerce_products set availability='available', stock=10 where id='44444444-4444-4444-4444-444444444444';
set local role authenticated;
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select public.create_commerce_order('22222222-2222-2222-2222-222222222222', 'pickup', null, null, 'Ali', '+21650000000', '[{"product_id":"44444444-4444-4444-4444-444444444444","quantity":1}]'::jsonb, null, 0) as oid \gset
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
select public.commerce_order_action(:'oid', 'accept');
select public.commerce_order_action(:'oid', 'ready');
select public.commerce_order_action(:'oid', 'complete');
reset role;
select 'final', status from commerce_orders where id = :'oid';
rollback;
