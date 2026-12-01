begin;
insert into auth.users (id, email, raw_user_meta_data) values
 ('d2000000-0000-0000-0000-000000000001', 'l1@t.tn', '{"role":"driver","first_name":"Ali","phone":"+21622111222"}'),
 ('c2000000-0000-0000-0000-000000000001', 'c@t.tn', '{"role":"client","first_name":"Mouna","phone":"+21622444555"}');
update driver_profiles set status='approved', governorate_id=1, is_online=true where user_id='d2000000-0000-0000-0000-000000000001';
select set_config('request.jwt.claim.sub', 'c2000000-0000-0000-0000-000000000001', true);
create temp table j as select delivery_create(null, 1::smallint, null, 'Rue A', 'Rue B', null, 8, null, null, 36.80, 10.18, 36.84, 10.20, null) as id;
select distance_km, length(delivery_code) from delivery_jobs where id=(select id from j);
select (delivery_get((select id from j))->>'delivery_code') is not null as code_visible_client;
create temp table j2 as select delivery_create(null, 1::smallint, null, 'Rue C', 'Rue D', null, 5, null, null, null, null, null, null, now() + interval '2 hours') as id;
select scheduled_at is not null as planifiee, expires_at > now() + interval '2 hours' as expire_apres from delivery_jobs where id=(select id from j2);
select set_config('request.jwt.claim.sub', 'd2000000-0000-0000-0000-000000000001', true);
select count(*) as ouvertes from driver_open_jobs();
select (x->>'delivery_code') is null as code_cache_livreur from driver_open_jobs() x limit 1;
select delivery_respond((select id from j), true);
select delivery_update_location(36.81, 10.19);
do $$ begin perform delivery_advance((select id from j), 'delivered', '0000x', null); exception when others then raise notice 'mauvais code: %', sqlerrm; end $$;
select delivery_advance((select id from j), 'delivered', (select delivery_code from delivery_jobs where id=(select id from j)), null);
select requester_review((select id from j), 4, 'ok');
select set_config('request.jwt.claim.sub', 'c2000000-0000-0000-0000-000000000001', true);
select x->>'driver_lat' as pos_apres_livraison, x->'requester_rating'->>'rating' as note_client from my_deliveries() x where x->>'id'=(select id::text from j);
rollback;
