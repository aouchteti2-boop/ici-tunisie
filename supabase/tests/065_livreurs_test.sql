-- Test des livreurs (base locale). Crée un livreur, un client, un commerçant ; course directe et course diffusée.
begin;
insert into auth.users (id, email, raw_user_meta_data) values
 ('d1000000-0000-0000-0000-000000000001', 'liv1@test.tn', '{"role":"driver","first_name":"Ali","last_name":"Ben","phone":"+21622111222"}'),
 ('d1000000-0000-0000-0000-000000000002', 'liv2@test.tn', '{"role":"driver","first_name":"Sami","last_name":"Tr","phone":"+21622111333"}'),
 ('c1000000-0000-0000-0000-000000000001', 'cli@test.tn', '{"role":"client","first_name":"Mouna","last_name":"K","phone":"+21622444555"}');
select role from profiles where id = 'd1000000-0000-0000-0000-000000000001';
select count(*) as fiches_creees from driver_profiles where user_id::text like 'd1%';

-- le livreur remplit sa fiche (Tunis)
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000001', true);
select driver_save_profile('moto', 1::smallint, null, 5, 'Rapide');
select driver_set_documents('d1000000-0000-0000-0000-000000000001/cin.jpg', null);
do $$ begin perform driver_set_online(true); raise exception 'devait refuser'; exception when others then raise notice 'en ligne refusé avant validation: %', sqlerrm; end $$;
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000002', true);
select driver_save_profile('voiture', 1::smallint, null, 7, null);

-- validation (directement, sans passer par admin)
update driver_profiles set status = 'approved' where user_id::text like 'd1%';
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000001', true);
select driver_set_online(true);
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000002', true);
select driver_set_online(true);

-- le client voit les livreurs de Tunis
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select count(*) as livreurs_tunis from drivers_near(1::smallint, null);
select count(*) as livreurs_ariana from drivers_near(2::smallint, null);
-- course diffusée
create temp table j as select delivery_create(null, 1::smallint, null, 'Rue A', 'Rue B', 'Colis', 6, null) as id;
select count(*) as notifs_livreurs from notifications where kind = 'delivery_new' and user_id::text like 'd1%';

-- livreur 2 refuse, livreur 1 accepte
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000002', true);
select count(*) as ouvertes_l2 from driver_open_jobs();
select delivery_respond((select id from j), false);
select count(*) as ouvertes_l2_apres_refus from driver_open_jobs();
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000001', true);
select (x->>'requester_phone') is null as tel_cache_avant from driver_open_jobs() x;
select delivery_respond((select id from j), true);
select x->>'requester_phone' as tel_apres from my_deliveries() x;
select delivery_advance((select id from j), 'picked_up');
select delivery_advance((select id from j), 'delivered');
select driver_stats();
-- le client note
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select x->>'shown_status' as statut, x->'driver'->>'name' as livreur from my_deliveries() x;
select delivery_review((select id from j), 5, 'Top');
do $$ begin perform delivery_review((select id from j), 4, null); exception when others then raise notice 'double note: %', sqlerrm; end $$;
select driver_public('d1000000-0000-0000-0000-000000000001')->>'rating' as note;
-- course directe refusée
create temp table j2 as select delivery_create('d1000000-0000-0000-0000-000000000002', null, null, 'Rue C', 'Rue D', null, null, null) as id;
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000002', true);
select delivery_respond((select id from j2), false);
select set_config('request.jwt.claim.sub', 'c1000000-0000-0000-0000-000000000001', true);
select x->>'shown_status' from my_deliveries() x where x->>'id' = (select id::text from j2);
-- annulation par le client
create temp table j3 as select delivery_create(null, 1::smallint, null, 'Rue E', 'Rue F', null, 3, null) as id;
select delivery_cancel((select id from j3), 'plus besoin');
-- un livreur ne peut pas demander de course
select set_config('request.jwt.claim.sub', 'd1000000-0000-0000-0000-000000000001', true);
do $$ begin perform delivery_create(null, 1::smallint, null, 'x x', 'y y', null, null, null); exception when others then raise notice 'livreur demandeur: %', sqlerrm; end $$;
select kind, count(*) from notifications where kind like 'deliver%' or kind like 'driver%' group by 1 order by 1;
rollback;
