begin;
insert into auth.users (id, email, raw_user_meta_data) values
 ('d4000000-0000-0000-0000-000000000001', 'l4@t.tn', '{"role":"driver","first_name":"Ali"}'),
 ('c4000000-0000-0000-0000-000000000001', 'c4@t.tn', '{"role":"client","first_name":"M"}');
update driver_profiles set status='approved', governorate_id=1, is_online=true, vehicle='moto' where user_id='d4000000-0000-0000-0000-000000000001';
select set_config('request.jwt.claim.sub', 'c4000000-0000-0000-0000-000000000001', true);
do $$ begin perform delivery_create(null, 1::smallint, null, 'Rue A', 'Rue B', null, 500, null, null, 36.80, 10.18, 36.81, 10.19); exception when others then raise notice 'plafond: %', sqlerrm; end $$;
create temp table j as select delivery_create(null, 1::smallint, null, 'Rue A', 'Rue B', null, 8, null) as id;
do $$ begin perform delivery_chat_send((select id from j), 'salut'); exception when others then raise notice 'chat avant: %', sqlerrm; end $$;
select set_config('request.jwt.claim.sub', 'd4000000-0000-0000-0000-000000000001', true);
select delivery_respond((select id from j), true);
select delivery_chat_send((select id from j), 'Je suis en route') > 0 as envoye;
select set_config('request.jwt.claim.sub', 'c4000000-0000-0000-0000-000000000001', true);
select count(*) as messages from delivery_chat((select id from j));
select delivery_report_issue((select id from j), 'late', 'retard') is not null as signale;
-- livreur : permis expiré -> hors ligne refusé
select set_config('request.jwt.claim.sub', 'd4000000-0000-0000-0000-000000000001', true);
update driver_profiles set license_expires = current_date - 3 where user_id='d4000000-0000-0000-0000-000000000001';
do $$ begin perform driver_set_online(true); exception when others then raise notice 'permis: %', sqlerrm; end $$;
-- compte supprimé -> course annulée
update profiles set deleted_at = now() where id='d4000000-0000-0000-0000-000000000001';
select status, cancel_reason from delivery_jobs where id=(select id from j);
rollback;
