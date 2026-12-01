begin;
insert into auth.users (id, email, raw_user_meta_data) values
 ('d3000000-0000-0000-0000-000000000001', 'l3@t.tn', '{"role":"driver","first_name":"Ali"}'),
 ('c3000000-0000-0000-0000-000000000001', 'c3@t.tn', '{"role":"client","first_name":"M"}');
update driver_profiles set status='approved', governorate_id=1, is_online=true where user_id='d3000000-0000-0000-0000-000000000001';
select set_config('request.jwt.claim.sub', 'c3000000-0000-0000-0000-000000000001', true);
create temp table j as select delivery_create(null, 1::smallint, 999, 'Rue A', 'Rue B', null, 8, null) as id;
select delegation_id is null as deleg_corrigee from delivery_jobs where id=(select id from j);
select set_config('request.jwt.claim.sub', 'd3000000-0000-0000-0000-000000000001', true);
select delivery_respond((select id from j), true);
select delivery_advance((select id from j), 'delivered', '9999x') from generate_series(1,6);
select status, code_attempts from delivery_jobs where id=(select id from j);
select delivery_advance((select id from j), 'delivered', null, (select id::text from j) || '/p.jpg');
-- expiration
select set_config('request.jwt.claim.sub', 'c3000000-0000-0000-0000-000000000001', true);
create temp table j2 as select delivery_create(null, 1::smallint, null, 'Rue C', 'Rue D', null, 8, null) as id;
update delivery_jobs set expires_at = now() - interval '1 minute' where id=(select id from j2);
reset role;
select deliveries_tick() >= 1 as tick;
select count(*) from notifications where kind='delivery_expired' and user_id='c3000000-0000-0000-0000-000000000001';
select deliveries_tick();
select count(*) as pas_de_doublon from notifications where kind='delivery_expired' and user_id='c3000000-0000-0000-0000-000000000001';
rollback;
