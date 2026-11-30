\set ON_ERROR_STOP 0
\pset tuples_only on
\pset format unaligned
begin;
grant select on all tables in schema public to authenticated;
insert into app_settings(key, value) values ('require_subscription', 'false'::jsonb) on conflict (key) do update set value = 'false'::jsonb;
insert into commerce_loyalty_accounts (commerce_id, client_id, points, lifetime_points) values ('22222222-2222-2222-2222-222222222222','11111111-1111-1111-1111-111111111111', 600, 600)
  on conflict (commerce_id, client_id) do update set points = 600;
insert into commerce_conversations (id, commerce_id, client_id) values ('99999999-9999-9999-9999-999999999999','22222222-2222-2222-2222-222222222222','11111111-1111-1111-1111-111111111111') on conflict do nothing;
set local role authenticated;
-- commerçant : récompense + produit du jour
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
select 'reward', public.save_commerce_reward(null, 'Lavage offert', 500, true) is not null;
select 'daily', public.set_product_of_day('44444444-4444-4444-4444-444444444444', true);
-- client
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select 'rewards', title, points_cost, my_points from public.shop_rewards('22222222-2222-2222-2222-222222222222');
select 'redeem', (public.redeem_reward((select id from commerce_rewards limit 1))->>'code') is not null;
select 'after', my_points from public.shop_rewards('22222222-2222-2222-2222-222222222222');
select 'myred', status from public.my_redemptions();
select 'msg', public.send_commerce_message('99999999-9999-9999-9999-999999999999', 'Salam', null) is not null;
select 'convs', kind, other_name from public.my_all_conversations();
select 'block', public.toggle_block_conversation('99999999-9999-9999-9999-999999999999', 'shop');
savepoint a; select 'blocked_send', public.send_commerce_message('99999999-9999-9999-9999-999999999999', 'x', null); rollback to a;
select 'unblock', public.toggle_block_conversation('99999999-9999-9999-9999-999999999999', 'shop');
select 'ask', public.create_product_ask('Gaz butane', 1::smallint, 1)->>'sent_to';
select 'interests', public.set_my_interests(array(select id from categories limit 2));
select 'privacy', public.set_my_privacy(true, true);
select 'daily2', jsonb_array_length(public.my_daily()->'daily_products');
select 'touch', public.touch_activity();
-- commerçant : code + réponse
reset role;
select code as rcode from reward_redemptions limit 1 \gset
select id as askid from product_asks limit 1 \gset
set local role authenticated;
select set_config('request.jwt.claim.sub', '22222222-2222-2222-2222-222222222222', true);
select 'use', public.use_reward_code(:'rcode')->>'title';
select 'asks', jsonb_array_length(public.shop_product_asks());
select 'reply', public.reply_product_ask(:'askid', true, 25, 'Bouteille 13 kg');
select set_config('request.jwt.claim.sub', '11111111-1111-1111-1111-111111111111', true);
select 'myasks', public.my_product_asks()->0->'replies'->0->>'business_name';
reset role;
select 'notifs', kind, count(*) from notifications where kind in ('reward_redeemed','reward_used','product_ask','product_ask_reply') group by kind;
select 'housekeeping', public.loyalty_housekeeping();
update commerce_products set availability = 'unknown' where id = '44444444-4444-4444-4444-444444444444';
select 'unknown', availability from commerce_products where id = '44444444-4444-4444-4444-444444444444';
set local role authenticated;
select set_config('request.jwt.claim.sub', '55555555-5555-5555-5555-555555555555', true), set_config('request.jwt.claims', '{"sub":"55555555-5555-5555-5555-555555555555","aal":"aal2"}', true);
select 'activity', public.admin_activity(7)->>'dau';
select 'loyalty', public.admin_loyalty_overview()->>'redemptions_30d';
rollback;
