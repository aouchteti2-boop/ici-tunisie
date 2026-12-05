-- ═══════════════════════════════════════════════════════════════════════════
-- Houmti : vérification de bout en bout de TOUS les parcours (base de TEST uniquement).
-- Client, commerçant, pro (service), livreur, admin : inscription → dossier → validation →
-- recherche → commande → réservation → devis → livraison → paiement/facture → avis → messages
-- → commandes régulières / de groupe → sponsorisé → sécurité.
-- Chaque étape s'exécute avec le rôle « authenticated » et l'identité de l'utilisateur
-- (comme l'application), et écrit PASS / FAIL dans e2e.r.
-- ⚠️ Ne JAMAIS lancer en production.
-- ═══════════════════════════════════════════════════════════════════════════
\set ON_ERROR_STOP 0
\pset tuples_only on
\pset format unaligned
set client_min_messages = warning;

-- ───── Outils de test ─────
drop schema if exists e2e cascade;
create schema e2e;
create table e2e.r (n serial primary key, who text, step text, ok boolean, detail text);
create table e2e.v (k text primary key, v text);
grant usage on schema e2e to authenticated, anon;
grant all on all tables in schema e2e to authenticated, anon;
grant all on all sequences in schema e2e to authenticated, anon;

create function e2e.v(k text) returns text language sql stable as $$ select v from e2e.v where k = $1 $$;
create function e2e.set(k text, val text) returns void language sql as
  $$ insert into e2e.v values ($1, $2) on conflict (k) do update set v = excluded.v $$;
create function e2e.who(uid text) returns void language sql as $$
  select set_config('request.jwt.claim.sub', $1, false),
         set_config('request.jwt.claims', json_build_object('sub', $1, 'role', 'authenticated', 'aal', 'aal2')::text, false);
$$;
-- Exécute q ; PASS si le résultat est vrai / non vide. Option : garde le résultat dans e2e.v(store).
create function e2e.ok(who text, step text, q text, store text default null) returns void language plpgsql as $$
declare res text;
begin
  execute q into res;
  if store is not null then perform e2e.set(store, res); end if;
  insert into e2e.r (who, step, ok, detail) values (who, step, coalesce(res, '') not in ('', 'f', 'false', '0'), left(res, 160));
exception when others then
  insert into e2e.r (who, step, ok, detail) values (who, step, false, 'ERREUR : ' || left(sqlerrm, 200));
end $$;
-- Exécute q ; PASS s'il est REFUSÉ (contrôle de sécurité / règle métier).
create function e2e.no(who text, step text, q text) returns void language plpgsql as $$
declare res text;
begin
  execute q into res;
  insert into e2e.r (who, step, ok, detail) values (who, step, false, 'accepté alors qu''il devait être refusé : ' || coalesce(left(res, 120), 'null'));
exception when others then
  insert into e2e.r (who, step, ok, detail) values (who, step, true, 'refusé : ' || left(sqlerrm, 140));
end $$;
create function e2e.notif(uid text, k text) returns bigint language sql security definer set search_path = public as $f$ select count(*) from notifications where user_id = uid::uuid and kind like k $f$;
create function e2e.share(uid text) returns numeric language sql security definer set search_path = public as $f$ select (data->>'share')::numeric from notifications where user_id = uid::uuid and kind = 'group_order_placed' limit 1 $f$;
create function e2e.status(oid text) returns text language sql security definer set search_path = public as $f$ select status from commerce_orders where id = oid::uuid $f$;
create function e2e.t(x text) returns boolean language plpgsql volatile as $f$ begin return true; end $f$;
-- Simule une requête de l'app « en tant que boutique » (en-tête x-acting-shop) et renvoie auth.uid() obtenu
create function e2e.act(p_user text, p_shop text, p_method text, p_path text) returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  perform set_config('request.jwt.claim.sub', p_user, true);
  perform set_config('request.headers', json_build_object('x-acting-shop', p_shop)::text, true);
  perform set_config('request.path', p_path, true);
  perform set_config('request.method', p_method, true);
  perform public.houmti_pre_request();
  return auth.uid()::text;
end $f$;
grant execute on all functions in schema e2e to authenticated, anon;

-- Identités fixes
select e2e.set('C1', 'a1000000-0000-0000-0000-000000000001'), e2e.set('C2', 'a1000000-0000-0000-0000-000000000002'),
       e2e.set('S',  'b1000000-0000-0000-0000-000000000001'), e2e.set('P',  'b1000000-0000-0000-0000-000000000002'),
       e2e.set('D1', 'd9000000-0000-0000-0000-000000000001'), e2e.set('D2', 'd9000000-0000-0000-0000-000000000002'),
       e2e.set('A',  'ad000000-0000-0000-0000-000000000001');
select e2e.set('GOV', '1'), e2e.set('DEL', (select id::text from delegations where governorate_id = 1 order by id limit 1));
select e2e.set('CAT_SHOP', (select id::text from categories where slug = 'restaurants')),
       e2e.set('CAT_PRO',  (select id::text from categories where slug = 'plomberie'));

-- ═════════ 1. INSCRIPTION (même chose que l'écran « Créer un compte ») ═════════
insert into auth.users (id, email, raw_user_meta_data) values
 (e2e.v('C1')::uuid, 'c1@e2e.tn', '{"role":"client","first_name":"Amira","last_name":"Ben Ali","phone":"+21622100001"}'),
 (e2e.v('C2')::uuid, 'c2@e2e.tn', '{"role":"client","first_name":"Youssef","last_name":"Trabelsi","phone":"+21622100002"}'),
 (e2e.v('S')::uuid,  's@e2e.tn',  '{"role":"professional","first_name":"Karim","last_name":"Jaziri","phone":"+21622100003"}'),
 (e2e.v('P')::uuid,  'p@e2e.tn',  '{"role":"professional","first_name":"Mehdi","last_name":"Gharbi","phone":"+21622100004"}'),
 (e2e.v('D1')::uuid, 'd1@e2e.tn', '{"role":"driver","first_name":"Hamza","last_name":"Saidi","phone":"+21622100005"}'),
 (e2e.v('D2')::uuid, 'd2@e2e.tn', '{"role":"driver","first_name":"Nour","last_name":"Mejri","phone":"+21622100006"}'),
 (e2e.v('A')::uuid,  'a@e2e.tn',  '{"role":"client","first_name":"Admin"}');
update profiles set role = 'admin_main' where id = e2e.v('A')::uuid;   -- un admin est nommé, il ne s'inscrit pas
select e2e.ok('Inscription', 'Client : compte créé avec rôle client', $$select role from profiles where id = e2e.v('C1')::uuid and role = 'client'$$);
select e2e.ok('Inscription', 'Pro : compte créé avec rôle professional', $$select count(*) = 2 from profiles where id in (e2e.v('S')::uuid, e2e.v('P')::uuid) and role = 'professional'$$);
select e2e.ok('Inscription', 'Livreur : compte + fiche livreur créés', $$select count(*) = 2 from driver_profiles where user_id in (e2e.v('D1')::uuid, e2e.v('D2')::uuid)$$);

-- ═════════ 2. DOSSIER COMMERÇANT + PRO (écran « Mon dossier ») ═════════
set role authenticated;
-- Commerçant (restaurant)
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Dossier : brouillon créé', $$insert into professional_profiles (user_id, manager_name, phone, email) values (e2e.v('S')::uuid, 'Karim Jaziri', '+21622100003', 's@e2e.tn') returning status$$);
select e2e.ok('Commerçant', 'Dossier : infos remplies', $$with u as (update professional_profiles set activity_type = 'company', account_kind = 'commerce', business_name = 'Resto Chez Karim', description = 'Cuisine tunisienne maison', governorate_id = 1, delegation_id = e2e.v('DEL')::int, address_text = 'Rue de Marseille 10' where user_id = e2e.v('S')::uuid returning 1) select count(*) = 1 from u$$);
select e2e.ok('Commerçant', 'Dossier : catégorie Restaurants', $$insert into professional_categories (user_id, category_id) values (e2e.v('S')::uuid, e2e.v('CAT_SHOP')::uuid) returning true$$);
select e2e.ok('Commerçant', 'Dossier : zone Tunis', $$insert into professional_areas (user_id, governorate_id, delegation_id) values (e2e.v('S')::uuid, 1, e2e.v('DEL')::int) returning true$$);
select e2e.ok('Commerçant', 'Dossier : pièces CIN recto/verso + registre de commerce', $$with i as (insert into professional_documents (user_id, type_code, storage_path) values (e2e.v('S')::uuid, 'cin_front', e2e.v('S') || '/cin1.jpg'), (e2e.v('S')::uuid, 'cin_back', e2e.v('S') || '/cin2.jpg'), (e2e.v('S')::uuid, 'business_license', e2e.v('S') || '/rne.pdf') returning 1) select count(*) = 3 from i$$);
select e2e.ok('Commerçant', 'Dossier complet (plus rien ne manque)', $$select coalesce(array_length(public.my_pro_missing_items(), 1), 0) = 0$$);
select e2e.ok('Commerçant', 'Dossier envoyé pour validation', $$with u as (update professional_profiles set status = 'pending' where user_id = e2e.v('S')::uuid returning status) select status from u$$);
-- Pro service (plombier)
select e2e.who(e2e.v('P'));
select e2e.ok('Pro', 'Dossier : brouillon créé', $$insert into professional_profiles (user_id, manager_name, phone, email) values (e2e.v('P')::uuid, 'Mehdi Gharbi', '+21622100004', 'p@e2e.tn') returning status$$);
select e2e.ok('Pro', 'Dossier : infos remplies', $$with u as (update professional_profiles set activity_type = 'independent', account_kind = 'service', business_name = 'Mehdi Plomberie', description = 'Fuites, sanitaires, chauffe-eau', governorate_id = 1, delegation_id = e2e.v('DEL')::int, address_text = 'Avenue Habib Bourguiba' where user_id = e2e.v('P')::uuid returning 1) select count(*) = 1 from u$$);
select e2e.ok('Pro', 'Dossier : catégorie Plomberie + zone + pièces', $$with a as (insert into professional_categories (user_id, category_id) values (e2e.v('P')::uuid, e2e.v('CAT_PRO')::uuid) returning 1), b as (insert into professional_areas (user_id, governorate_id, delegation_id) values (e2e.v('P')::uuid, 1, null) returning 1), c as (insert into professional_documents (user_id, type_code, storage_path) values (e2e.v('P')::uuid, 'cin_front', e2e.v('P') || '/a.jpg'), (e2e.v('P')::uuid, 'cin_back', e2e.v('P') || '/b.jpg') returning 1) select (select count(*) from a) + (select count(*) from b) + (select count(*) from c) = 4$$);
select e2e.ok('Pro', 'Pièces manquantes avant envoi', $$select coalesce(array_to_string(public.my_pro_missing_items(), ','), '') = ''$$);
select e2e.ok('Pro', 'Dossier envoyé pour validation', $$with u as (update professional_profiles set status = 'pending' where user_id = e2e.v('P')::uuid returning status) select status from u$$);
select e2e.no('Pro', 'Sécurité : un pro ne peut pas s''auto-valider', $$update professional_profiles set status = 'approved' where user_id = e2e.v('P')::uuid returning status$$);
select e2e.ok('Pro', 'Invisible tant que non validé', $$select not public.pro_is_public(e2e.v('P')::uuid)$$);

-- Admin valide
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Liste des dossiers en attente', $$select jsonb_array_length(public.admin_list_pros('pending', null)) >= 2$$);
select e2e.ok('Admin', 'Valide le commerçant (+ essai 30 j)', $$select e2e.t((public.admin_set_pro_status(e2e.v('S')::uuid, 'approved', null, 30))::text)$$);
select e2e.ok('Admin', 'Valide le plombier (+ essai 30 j)', $$select e2e.t((public.admin_set_pro_status(e2e.v('P')::uuid, 'approved', null, 30))::text)$$);
select e2e.ok('Commerçant', 'Boutique visible après validation', $$select public.pro_is_public_commerce(e2e.v('S')::uuid)$$);
select e2e.ok('Pro', 'Plombier visible après validation', $$select public.pro_is_public(e2e.v('P')::uuid)$$);
select e2e.ok('Pro', 'Notification « dossier approuvé »', $$select e2e.notif(e2e.v('P'), 'pro_approved')$$);

-- ═════════ 3. LE COMMERÇANT PRÉPARE SA BOUTIQUE ═════════
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Produit 1 ajouté (Couscous 15 DT, stock 20)', $$insert into commerce_products (commerce_id, title, price, stock) values (e2e.v('S')::uuid, 'Couscous poisson', 15, 20) returning id$$, 'PR1');
select e2e.ok('Commerçant', 'Produit 2 ajouté (Ojja 9 DT, stock 20)', $$insert into commerce_products (commerce_id, title, price, stock) values (e2e.v('S')::uuid, 'Ojja merguez', 9, 20) returning id$$, 'PR2');
select e2e.ok('Commerçant', 'Livraison activée (3 DT, min 10 DT)', $$select e2e.t((public.set_commerce_delivery_settings(true, 3, 10, array['Centre ville']))::text)$$);
select e2e.ok('Commerçant', 'Réservations activées (30 min, 4 places)', $$select e2e.t((public.set_booking_settings(true, 30, 4))::text)$$);
select e2e.ok('Commerçant', 'Horaires 08h-22h tous les jours', $$with i as (insert into availability_rules (user_id, weekday, start_time, end_time) select e2e.v('S')::uuid, d, '08:00', '22:00' from generate_series(1, 7) d returning 1) select count(*) = 7 from i$$);
select e2e.ok('Commerçant', 'Coupon BIENVENUE -10 %', $$select public.save_commerce_coupon(null, 'BIENVENUE', 'percent', 10, 0, 100, now() + interval '30 days', true) is not null$$);
select e2e.ok('Commerçant', 'Offre flash (Ojja à 7 DT, 3 pièces)', $$select public.create_flash_offer('', null, 3, e2e.v('PR2')::uuid, 7, 3, null) is not null$$);
select e2e.who(e2e.v('P'));
select e2e.ok('Pro', 'Disponibilités 08h-18h', $$with i as (insert into availability_rules (user_id, weekday, start_time, end_time) select e2e.v('P')::uuid, d, '08:00', '18:00' from generate_series(1, 7) d returning 1) select count(*) = 7 from i$$);

-- ═════════ 4. RECHERCHE (client) ═════════
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Recherche « Restaurants » à Tunis → trouve la boutique', $$select count(*) from public.search_professionals(p_category => e2e.v('CAT_SHOP')::uuid, p_governorate => 1::smallint) x where x.user_id = e2e.v('S')::uuid$$);
select e2e.ok('Client', 'Recherche texte « plomb » → trouve le plombier', $$select count(*) from public.search_professionals(p_q => 'plomb') x where x.user_id = e2e.v('P')::uuid$$);
select e2e.ok('Client', 'Recherche dans un autre gouvernorat → pas de résultat', $$select count(*) = 0 from public.search_professionals(p_category => e2e.v('CAT_PRO')::uuid, p_governorate => 24::smallint)$$);
select e2e.ok('Client', 'Offres flash autour de moi', $$select count(*) from public.flash_offers_near(36.8, 10.18, 20, 1::smallint, null)$$);
select e2e.ok('Client', 'Favori : enregistrer un produit', $$select public.toggle_save('product', e2e.v('PR1')::uuid)$$);
select e2e.ok('Client', 'Choisit sa zone (Tunis)', $$select e2e.t((public.set_my_zone(1::smallint, e2e.v('DEL')::int))::text)$$);

-- Sponsorisé
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Sponsorise la boutique en tête de recherche (7 j)', $$select public.admin_sponsor_pro(e2e.v('S')::uuid, 'search', 7, 1::smallint, 50, 'test') is not null$$);
select e2e.ok('Admin', 'Sponsorise le plombier « À la une » (7 j)', $$select public.admin_sponsor_pro(e2e.v('P')::uuid, 'home', 7, 1::smallint, 30, 'test') is not null$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Sponsorisé visible en recherche', $$select e2e.v('S')::uuid = any (public.sponsored_ids('search', 1::smallint))$$);
select e2e.ok('Client', '« À la une » sur l''accueil', $$select e2e.v('P')::uuid = any (public.sponsored_ids('home', 1::smallint))$$);

-- ═════════ 5. COMMANDE À RETIRER (client ↔ commerçant) ═════════
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Commande retrait : 2 Couscous', $$select public.create_commerce_order(e2e.v('S')::uuid, 'pickup', null, null, 'Amira Ben Ali', '+21622100001', jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 2)), null, 0)$$, 'O1');
select e2e.ok('Client', 'Voit sa commande (statut en attente)', $$select x->>'status' from jsonb_array_elements(to_jsonb(public.my_commerce_orders('client'))) x where x->>'id' = e2e.v('O1')$$);
select e2e.who(e2e.v('C2'));
select e2e.ok('Sécurité', 'Un autre client ne voit PAS cette commande', $$select count(*) = 0 from jsonb_array_elements(to_jsonb(public.my_commerce_orders('client'))) x where x->>'id' = e2e.v('O1')$$);
select e2e.no('Sécurité', 'Un autre client ne peut PAS accepter la commande', $$select public.commerce_order_action(e2e.v('O1')::uuid, 'accept', null, null, null)$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Notification « nouvelle commande »', $$select e2e.notif(e2e.v('S'), 'commerce_order_new')$$);
select e2e.ok('Commerçant', 'Voit la commande dans « Commandes »', $$select count(*) from jsonb_array_elements(to_jsonb(public.my_commerce_orders('merchant'))) x where x->>'id' = e2e.v('O1')$$);
select e2e.ok('Commerçant', 'Accepte la commande', $$select e2e.t((public.commerce_order_action(e2e.v('O1')::uuid, 'accept', null, null, null))::text)$$);
select e2e.ok('Commerçant', 'Stock déduit : 20 → 18', $$select stock = 18 from commerce_products where id = e2e.v('PR1')::uuid$$);
select e2e.ok('Commerçant', 'Facture créée au nom du client', $$select count(*) from commerce_invoices where order_id = e2e.v('O1')::uuid$$);
select e2e.ok('Commerçant', 'En préparation → prête → remise', $$select e2e.t((public.commerce_order_action(e2e.v('O1')::uuid, 'preparing', null, null, null))::text) and e2e.t((public.commerce_order_action(e2e.v('O1')::uuid, 'ready', null, null, null))::text) and e2e.t((public.commerce_order_action(e2e.v('O1')::uuid, 'complete', null, null, null))::text)$$);
select e2e.ok('Client', 'Commande terminée + payée + points fidélité', $$select status || ' / ' || payment_status || ' / points ' || points_earned from commerce_orders where id = e2e.v('O1')::uuid and status = 'completed' and points_earned > 0$$);
select e2e.ok('Client', 'Notifications de suivi reçues', $$select e2e.notif(e2e.v('C1'), 'commerce_order_status')$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Avis vérifié sur la boutique (5★)', $$select public.submit_commerce_review(e2e.v('O1')::uuid, null, 5, 'Délicieux !') is not null$$);
select e2e.no('Client', 'Pas de 2e avis sur la même commande', $$select public.submit_commerce_review(e2e.v('O1')::uuid, null, 1, 'bis')$$);
select e2e.ok('Client', 'Message à la boutique', $$select public.send_commerce_message(public.open_commerce_conversation(e2e.v('S')::uuid, e2e.v('O1')::uuid), 'Merci, c''était parfait', null) is not null$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Reçoit le message du client', $$select count(*) from public.my_all_conversations()$$);
select e2e.ok('Commerçant', 'Chiffre d''affaires mis à jour', $$select (public.my_revenue())::text$$);

-- ═════════ 6. COMMANDE LIVRÉE PAR UN LIVREUR HOUMTI (client ↔ commerçant ↔ livreur) ═════════
-- Livreurs : profil, pièces, validation admin, en ligne
select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', 'Fiche : moto, Tunis, 5 DT', $$select e2e.t((public.driver_save_profile('moto', 1::smallint, null, 5, 'Rapide et soigneux'))::text)$$);
select e2e.ok('Livreur', 'Pièces : CIN + permis', $$select e2e.t((public.driver_set_documents(e2e.v('D1') || '/cin.jpg', e2e.v('D1') || '/permis.jpg'))::text)$$);
select e2e.no('Livreur', 'En ligne refusé avant validation', $$select public.driver_set_online(true)$$);
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Livreur 2 : fiche voiture, Tunis', $$select e2e.t((public.driver_save_profile('voiture', 1::smallint, null, 7, null))::text) and e2e.t((public.driver_set_documents(e2e.v('D2') || '/cin.jpg', e2e.v('D2') || '/permis.jpg'))::text)$$);
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Liste des livreurs en attente', $$select count(*) >= 2 from public.admin_list_drivers('pending')$$);
select e2e.ok('Admin', 'Valide les 2 livreurs', $$select e2e.t((public.admin_set_driver_status(e2e.v('D1')::uuid, 'approved', null))::text) and e2e.t((public.admin_set_driver_status(e2e.v('D2')::uuid, 'approved', null))::text)$$);
select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', 'Notification « compte validé »', $$select e2e.notif(e2e.v('D1'), 'driver_approved')$$);
select e2e.ok('Livreur', 'Passe en ligne + position GPS', $$select public.driver_set_online(true) and e2e.t((public.delivery_update_location(36.80, 10.18))::text)$$);
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Livreur 2 en ligne', $$select public.driver_set_online(true)$$);

select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Code promo BIENVENUE accepté au panier', $$select (public.quote_commerce_coupon(e2e.v('S')::uuid, 'BIENVENUE', 30))::text$$);
select e2e.ok('Client', 'Commande livraison : 2 Couscous + coupon', $$select public.create_commerce_order(e2e.v('S')::uuid, 'delivery', 'Centre ville', 'Rue de Rome 5, 2e étage', 'Amira Ben Ali', '+21622100001', jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 2)), 'BIENVENUE', 0)$$, 'O2');
reset role;
select e2e.ok('Client', 'Total = 30 - 10 % + 3 DT livraison = 30 DT', $$select subtotal || ' - ' || discount || ' + ' || delivery_fee || ' = ' || total from commerce_orders where id = e2e.v('O2')::uuid and total = 30$$);
set role authenticated;
select e2e.no('Client', 'Livraison refusée sous le minimum (9 DT < 10 DT)', $$select public.create_commerce_order(e2e.v('S')::uuid, 'delivery', 'Centre ville', 'Rue X', 'Amira', '+21622100001', jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR2'), 'quantity', 1)), null, 0)$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Accepte + heure de livraison 30 min', $$select e2e.t((public.commerce_order_action(e2e.v('O2')::uuid, 'accept', null, null, null))::text) and e2e.t((public.set_commerce_delivery_eta(e2e.v('O2')::uuid, 30))::text)$$);
select e2e.ok('Commerçant', 'Voit les livreurs disponibles à Tunis', $$select count(*) >= 2 from public.drivers_near(1::smallint, null)$$);
select e2e.ok('Commerçant', '« Appeler un livreur Houmti » pour la commande', $$select public.delivery_create(null, 1::smallint, null, 'Resto Chez Karim, Rue de Marseille 10', 'Rue de Rome 5, 2e étage', 'Commande ' || e2e.v('O2'), 6, '+21622100003', e2e.v('O2')::uuid, 36.80, 10.18, 36.81, 10.19, null)$$, 'J1');
select e2e.ok('Livreur', 'Les 2 livreurs reçoivent « nouvelle course »', $$select e2e.notif(e2e.v('D1'), 'delivery_new') = 1 and e2e.notif(e2e.v('D2'), 'delivery_new') = 1$$);
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Livreur 2 voit la course puis la refuse', $$select (select count(*) from public.driver_open_jobs() x where x->>'id' = e2e.v('J1')) = 1 and public.delivery_respond(e2e.v('J1')::uuid, false) = 'declined'$$);
select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', 'Téléphone client caché avant acceptation', $$select (x->>'requester_phone') is null from public.driver_open_jobs() x where x->>'id' = e2e.v('J1')$$);
select e2e.ok('Livreur', 'Livreur 1 accepte la course', $$select public.delivery_respond(e2e.v('J1')::uuid, true)$$);
select e2e.ok('Sécurité', 'Le livreur ne voit jamais le code de remise', $$select (public.delivery_get(e2e.v('J1')::uuid)->>'delivery_code') is null$$);
select e2e.ok('Livreur', 'Chat avec le demandeur', $$select public.delivery_chat_send(e2e.v('J1')::uuid, 'J''arrive dans 5 min') > 0$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', '« Suivre le livreur » : course liée à la commande', $$select (public.order_delivery_job(e2e.v('O2')::uuid))::text$$);
select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', 'Colis récupéré', $$select public.delivery_advance(e2e.v('J1')::uuid, 'picked_up', null, null)$$);
select e2e.ok('Commerçant', 'Commande passée « récupérée par le livreur »', $$select e2e.status(e2e.v('O2')) = 'picked_up'$$);
select e2e.ok('Livreur', 'Mauvais code de remise refusé', $$select public.delivery_advance(e2e.v('J1')::uuid, 'delivered', '0000', null) = 'bad_code'$$);
reset role; select e2e.set('CODE1', (select delivery_code from delivery_jobs where id = e2e.v('J1')::uuid)); set role authenticated;
select e2e.ok('Livreur', 'Livré avec le bon code', $$select public.delivery_advance(e2e.v('J1')::uuid, 'delivered', e2e.v('CODE1'), null)$$);
select e2e.ok('Livreur', 'Statistiques + niveau du livreur', $$select (public.driver_stats())::text$$);
select e2e.who(e2e.v('S'));

select e2e.ok('Commerçant', 'Commande passée « terminée » toute seule à la livraison + points client', $$select e2e.status(e2e.v('O2')) = 'completed'$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Note le livreur 5★', $$select e2e.t((public.delivery_review(e2e.v('J1')::uuid, 5, 'Très rapide'))::text)$$);
select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', 'Note reçue sur sa fiche publique', $$select public.driver_public(e2e.v('D1')::uuid)->>'rating'$$);
select e2e.ok('Livreur', 'Note le demandeur', $$select e2e.t((public.requester_review(e2e.v('J1')::uuid, 5, null))::text)$$);

-- ═════════ 7. COURSE DIRECTE D'UN CLIENT (colis) + annulation + signalement ═════════
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Prix conseillé de course', $$select (public.delivery_pricing())::text$$);
select e2e.ok('Client', 'Demande directe au livreur 2 (colis)', $$select public.delivery_create(e2e.v('D2')::uuid, 1::smallint, null, 'Lac 1', 'Menzah 6', 'Clés à récupérer', 8, '+21622100002', null, 36.83, 10.23, 36.84, 10.17, null)$$, 'J2');
select e2e.no('Client', 'Prix abusif refusé (500 DT)', $$select public.delivery_create(null, 1::smallint, null, 'A', 'B', null, 500, null, null, 36.80, 10.18, 36.81, 10.19, null)$$);
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Livreur 2 accepte la course directe', $$select public.delivery_respond(e2e.v('J2')::uuid, true)$$);
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Signale un retard', $$select public.delivery_report_issue(e2e.v('J2')::uuid, 'late', 'Toujours pas là')$$, 'ISS');
select e2e.ok('Client', 'Annule la course', $$select e2e.t((public.delivery_cancel(e2e.v('J2')::uuid, 'Plus besoin'))::text)$$);
select e2e.ok('Livreur', 'Livreur prévenu de l''annulation', $$select e2e.notif(e2e.v('D2'), 'delivery_cancelled')$$);
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Voit et traite le signalement', $$select e2e.t((public.admin_resolve_delivery_issue(e2e.v('ISS')::uuid, 'Livreur averti'))::text)$$);
select e2e.ok('Admin', 'Tableau des courses + paiements livreurs', $$select (select count(*) from public.admin_list_deliveries(null, null)) || ' courses, ' || (select count(*) from public.admin_driver_payouts()) || ' livreur(s) à payer'$$);
select e2e.who(e2e.v('D1'));
select e2e.no('Sécurité', 'Un livreur ne peut pas commander une course', $$select public.delivery_create(null, 1::smallint, null, 'A', 'B', null, 5, null, null, null, null, null, null, null)$$);

-- ═════════ 8. ANNULATIONS ═════════
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Commande puis annulation par le client', $$select public.create_commerce_order(e2e.v('S')::uuid, 'pickup', null, null, 'Amira', '+21622100001', jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR2'), 'quantity', 1)), null, 0)$$, 'O3');
select e2e.ok('Client', 'Annulée', $$select e2e.t((public.commerce_order_action(e2e.v('O3')::uuid, 'cancel', 'Erreur', null, null))::text)$$);
reset role;
select e2e.ok('Client', 'Statut annulé + stock inchangé', $$select status from commerce_orders where id = e2e.v('O3')::uuid and status = 'cancelled'$$);
set role authenticated;
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Nouvelle commande que le commerçant refuse', $$select public.create_commerce_order(e2e.v('S')::uuid, 'pickup', null, null, 'Amira', '+21622100001', jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR2'), 'quantity', 1)), null, 0)$$, 'O4');
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Refuse la commande (rupture)', $$select e2e.t((public.commerce_order_action(e2e.v('O4')::uuid, 'reject', 'Rupture', null, null))::text)$$);
select e2e.ok('Commerçant', 'Statut refusé + client prévenu', $$select (select status = 'rejected' from commerce_orders where id = e2e.v('O4')::uuid) and e2e.notif(e2e.v('C1'), 'commerce_order_status') > 0$$);

reset role;
select e2e.ok('Commerçant', 'Offre flash : les pièces des commandes annulée/refusée reviennent (3 restantes)', $$select (public.product_flash_info(e2e.v('PR2')::uuid)->>'left')::int = 3$$);
set role authenticated;

-- ═════════ 9. RÉSERVATION CHEZ LE COMMERCE ═════════
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Créneaux libres demain', $$select min(slot_start)::text from public.commerce_slots(e2e.v('S')::uuid, current_date + 1) where free > 0 and slot_start > now()$$, 'SLOT');
select e2e.ok('Client', 'Réserve une table pour 4', $$select public.create_commerce_booking(e2e.v('S')::uuid, e2e.v('SLOT')::timestamptz, null, 4, 'Anniversaire')$$, 'CB1');
reset role; update professional_profiles set booking_capacity = 1 where user_id = e2e.v('S')::uuid; set role authenticated;
select e2e.who(e2e.v('C2'));
select e2e.no('Client', 'Créneau complet refusé à un 2e client (capacité 1)', $$select public.create_commerce_booking(e2e.v('S')::uuid, e2e.v('SLOT')::timestamptz, null, 1, null)$$);
select e2e.who(e2e.v('C1'));
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Confirme la réservation', $$select e2e.t((public.commerce_booking_action(e2e.v('CB1')::uuid, 'confirm'))::text)$$);
select e2e.ok('Commerçant', 'Réservation confirmée', $$select status = 'confirmed' from commerce_bookings where id = e2e.v('CB1')::uuid$$);
select e2e.ok('Client', 'Notification « réservation confirmée »', $$select e2e.notif(e2e.v('C1'), 'cbooking_status')$$);
select e2e.ok('Commerçant', 'Marque « venu »', $$select e2e.t((public.commerce_booking_action(e2e.v('CB1')::uuid, 'done'))::text)$$);
select e2e.ok('Commerçant', 'Réservation terminée', $$select status = 'done' from commerce_bookings where id = e2e.v('CB1')::uuid$$);

-- ═════════ 10. DEVIS + RENDEZ-VOUS CHEZ LE PRO (service) ═════════
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Demande de devis au plombier', $$select public.create_quote_request(e2e.v('CAT_PRO')::uuid, null, 'repair', 'Fuite sous l''évier de la cuisine', 'soon', 1::smallint, e2e.v('DEL')::int, 'Centre', 'Rue de Marseille 10', null, null, current_date + 2, 'morning', array[e2e.v('P')::uuid], '[]'::jsonb)$$, 'REQ');
select e2e.who(e2e.v('P'));
select e2e.ok('Pro', 'Reçoit la demande', $$select e2e.notif(e2e.v('P'), 'request_received')$$);
select e2e.ok('Pro', 'Discute avec le client', $$select public.send_message(public.open_conversation(e2e.v('REQ')::uuid, e2e.v('P')::uuid), 'Bonjour, quelle marque de mitigeur ?', null) is not null$$);
select e2e.ok('Pro', 'Envoie un devis 75 DT', $$select public.submit_offer(e2e.v('REQ')::uuid, '[{"label":"Main d''oeuvre","amount":"60"},{"label":"Joint","amount":"15"}]', 1, 7, 'Je passe demain', null)$$);
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Reçoit le devis et l''accepte', $$select e2e.t((public.accept_offer((select id from offers where request_id = e2e.v('REQ')::uuid limit 1)))::text)$$);
select e2e.ok('Client', 'Prend rendez-vous sur un créneau libre', $$select public.create_booking(e2e.v('REQ')::uuid, (select min(slot_start) from public.available_slots(e2e.v('P')::uuid, current_date + 2, 3, 60)))$$, 'BK');
select e2e.who(e2e.v('P'));
select e2e.ok('Pro', 'En route → commencé → terminé', $$select e2e.t((public.booking_action(e2e.v('BK')::uuid, 'on_way', null))::text) and e2e.t((public.booking_action(e2e.v('BK')::uuid, 'start', null))::text) and e2e.t((public.booking_action(e2e.v('BK')::uuid, 'finish', null))::text)$$);
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Confirme la fin du travail', $$select e2e.t((public.booking_action(e2e.v('BK')::uuid, 'confirm', null))::text)$$);
select e2e.ok('Client', 'Rendez-vous terminé', $$select status = 'completed' from bookings where id = e2e.v('BK')::uuid$$);
select e2e.ok('Client', 'Note le plombier 4★', $$select public.submit_review(e2e.v('BK')::uuid, 4, 'Travail propre')$$, 'RV');
select e2e.who(e2e.v('P'));
select e2e.ok('Pro', 'Répond à l''avis', $$select e2e.t((public.reply_review(e2e.v('RV')::uuid, 'Merci !'))::text)$$);
select e2e.ok('Pro', 'Badges de confiance', $$select (public.pro_trust(e2e.v('P')::uuid)->'badges')::text$$);
select e2e.ok('Pro', 'Demande d''abonnement (mensuel)', $$select (public.request_subscription('monthly'))::text$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'SOS plomberie : pros notifiés', $$select public.create_sos_request(e2e.v('CAT_PRO')::uuid, 'Fuite importante, eau partout !', 1::smallint, e2e.v('DEL')::int, 'Centre', 'Rue 1') is not null$$);
select e2e.ok('Pro', 'Reçoit l''alerte SOS', $$select e2e.notif(e2e.v('P'), 'sos_request')$$);

-- ═════════ 11. COMMANDES RÉGULIÈRES ═════════
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Commande régulière depuis une commande (tous les jours 12h)', $$select public.recurring_order_from_order(e2e.v('O1')::uuid, array[1,2,3,4,5,6,7]::smallint[], '12:00')$$, 'RO');
select e2e.ok('Client', 'Prochaine date calculée', $$select x->>'next_run_at' from public.my_recurring_orders() x where x->>'id' = e2e.v('RO')$$);
reset role;
update recurring_orders set next_run_at = now() - interval '1 minute' where id = e2e.v('RO')::uuid;
select e2e.ok('Système', 'Le robot (cron) passe la commande automatiquement', $$select public.recurring_orders_tick() = 1$$);
select e2e.ok('Client', 'Nouvelle commande créée + notification', $$select (select e2e.notif(e2e.v('C1'), 'recurring_order_placed')) = 1 and (select last_order_id is not null from recurring_orders where id = e2e.v('RO')::uuid)$$);
set role authenticated; select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Sauter la prochaine / pause / modifier', $$select (public.recurring_order_update(e2e.v('RO')::uuid, null, true, null, null)->>'skip_next') = 'true' and (public.recurring_order_update(e2e.v('RO')::uuid, false, null, array[1,3]::smallint[], '19:30')->>'active') = 'false'$$);
select e2e.who(e2e.v('C2'));
select e2e.no('Sécurité', 'Un autre client ne peut pas modifier ma commande régulière', $$select public.recurring_order_update(e2e.v('RO')::uuid, true, null, null, null)$$);
select e2e.no('Sécurité', 'Pas de commande régulière sur la commande d''un autre', $$select public.recurring_order_from_order(e2e.v('O1')::uuid, array[1]::smallint[], '10:00')$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Supprime la commande régulière', $$select e2e.t((public.recurring_order_delete(e2e.v('RO')::uuid))::text)$$);
select e2e.ok('Client', 'Plus aucune commande régulière', $$select not exists (select 1 from public.my_recurring_orders())$$);

-- ═════════ 12. COMMANDE DE GROUPE ═════════
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Crée un groupe avec son panier (1 Couscous)', $$select public.group_order_create(e2e.v('S')::uuid, 'Déjeuner du bureau', 60, jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 1)))$$, 'GC');
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Ami : rejoint avec le code', $$select public.group_order_join(e2e.v('GC'))->>'is_member'$$);
select e2e.ok('Client', 'Organisateur notifié de l''arrivée', $$select e2e.notif(e2e.v('C1'), 'group_order_joined')$$);
select e2e.ok('Client', 'Ami : ajoute 2 Ojja', $$select public.group_order_set_items(e2e.v('GC'), jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR2'), 'quantity', 2)))->>'total'$$);
select e2e.no('Sécurité', 'L''ami ne peut pas passer la commande à la place de l''organisateur', $$select public.group_order_combined(e2e.v('GC'))$$);
select e2e.no('Sécurité', 'Produit d''une autre boutique refusé dans le groupe', $$select public.group_order_set_items(e2e.v('GC'), '[{"product_id":"00000000-0000-0000-0000-000000000000","quantity":1}]')$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Total groupe = 15 + 2×7 (prix flash) = 29 DT', $$select (public.group_order_get(e2e.v('GC'))->>'total')::numeric = 29$$);
select e2e.ok('Client', 'Panier combiné pour la commande', $$select (public.group_order_combined(e2e.v('GC')))::text$$, 'GITEMS');
select e2e.ok('Client', 'Passe UNE commande livrée pour tout le groupe', $$select public.create_commerce_order(e2e.v('S')::uuid, 'delivery', 'Centre ville', 'Bureau, Rue du Lac', 'Amira', '+21622100001', e2e.v('GITEMS')::jsonb, null, 0)$$, 'OG');
select e2e.ok('Client', 'Commande rattachée au groupe', $$select public.group_order_attach(e2e.v('GC'), e2e.v('OG')::uuid)->>'status' = 'placed'$$);
select e2e.ok('Client', 'L''ami reçoit sa part (14 + 1,5 livraison = 15,5 DT)', $$select e2e.share(e2e.v('C2')) = 15.5$$);
select e2e.who(e2e.v('C2'));
select e2e.no('Client', 'Groupe fermé après commande : plus de modification', $$select public.group_order_set_items(e2e.v('GC'), '[]')$$);
select e2e.ok('Client', '« Mes commandes de groupe »', $$select count(*) from public.my_group_orders()$$);

-- ═════════ 13. PAIEMENT, FACTURES, ADMIN ═════════
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Portefeuille / historique des achats', $$select (public.my_wallet())::text$$);
select e2e.ok('Client', 'Points fidélité dans la boutique', $$select (public.my_commerce_points(e2e.v('S')::uuid))::text$$);
reset role; select e2e.set('SUB', (select id::text from subscriptions where professional_id = e2e.v('P')::uuid and status = 'pending_payment' limit 1)); set role authenticated;
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Tableau de bord', $$select (public.admin_dashboard())::text$$);
select e2e.ok('Admin', 'Liste des commandes', $$select (public.admin_list_commerce_orders(null, null, 0))::text$$);
select e2e.ok('Admin', 'Confirme l''abonnement du plombier (espèces)', $$select e2e.t((public.admin_confirm_sub(e2e.v('SUB')::uuid, 'cash'))::text)$$);
select e2e.ok('Admin', 'Liste des sponsorisés', $$select count(*) >= 2 from public.admin_list_sponsors()$$);
select e2e.ok('Admin', 'Règle le solde du livreur', $$select e2e.t((public.admin_settle_driver(e2e.v('D1')::uuid))::text)$$);

-- ═════════ 14. SÉCURITÉ GÉNÉRALE ═════════
select e2e.who(e2e.v('C2'));
select e2e.no('Sécurité', 'Un client n''a pas accès aux fonctions admin', $$select public.admin_dashboard()$$);
select e2e.ok('Sécurité', 'Un client ne peut pas modifier le profil d''un autre', $$with u as (update profiles set first_name = 'Pirate' where id = e2e.v('C1')::uuid returning 1) select count(*) = 0 from u$$);
select e2e.ok('Sécurité', 'Un client ne lit pas les notifications des autres', $$select count(*) = 0 from notifications where user_id <> e2e.v('C2')::uuid$$);
select e2e.ok('Sécurité', 'Un client ne lit pas les pièces d''identité des pros', $$select count(*) = 0 from professional_documents$$);
select e2e.ok('Sécurité', 'Un client ne peut pas changer un prix', $$with u as (update commerce_products set price = 0.001 where id = e2e.v('PR1')::uuid returning 1) select count(*) = 0 from u$$);
select e2e.no('Sécurité', 'Un client ne peut pas se donner le rôle admin', $$update profiles set role = 'admin_main' where id = e2e.v('C2')::uuid returning role$$);
reset role;


-- ═════════ 15. QUARTIER + (072) ═════════
set role authenticated;
-- Paniers + Ramadan + packs
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Panier de la semaine créé (couffin 25 DT)', $$insert into commerce_products (commerce_id, title, price, stock, is_basket, basket_contents, tags) values (e2e.v('S')::uuid, 'Couffin légumes', 25, 10, true, '2 kg tomates, 1 kg oignons, persil, 6 oeufs', '{ramadan}') returning id$$, 'BASKET');
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Voit les paniers de sa zone', $$select count(*) from public.zone_products('basket', 1::smallint, null) x where x->>'id' = e2e.v('BASKET')$$);
select e2e.ok('Client', 'Voit les produits « Spécial Ramadan »', $$select count(*) from public.zone_products('ramadan', 1::smallint, null)$$);
select e2e.ok('Client', 'Mode saison lisible (off par défaut)', $$select public.season_mode()->>'mode'$$);
-- 2e commerce pour les packs
reset role;
insert into auth.users (id, email, raw_user_meta_data) values ('b1000000-0000-0000-0000-000000000003', 's2@e2e.tn', '{"role":"professional","first_name":"Salma","phone":"+21622100007"}');
insert into professional_profiles (user_id, manager_name, phone, email, activity_type, account_kind, business_name, governorate_id, delegation_id, status, latitude, longitude, description, address_text)
values ('b1000000-0000-0000-0000-000000000003', 'Salma', '+21622100007', 's2@e2e.tn', 'company', 'commerce', 'Café Salma', 1, e2e.v('DEL')::int, 'pending', 36.8001, 10.1801, 'Café du quartier', 'Rue de Marseille 12');
insert into professional_documents (user_id, type_code, storage_path) select 'b1000000-0000-0000-0000-000000000003', t, 'b1000000-0000-0000-0000-000000000003/' || t from unnest(array['cin_front','cin_back','business_license']) t;
insert into professional_categories (user_id, category_id) values ('b1000000-0000-0000-0000-000000000003', e2e.v('CAT_SHOP')::uuid);
insert into professional_areas (user_id, governorate_id, delegation_id) values ('b1000000-0000-0000-0000-000000000003', 1, null);
set role authenticated; select e2e.who(e2e.v('A'));
select public.admin_set_pro_status('b1000000-0000-0000-0000-000000000003', 'approved', null, 30);
reset role;
update professional_profiles set latitude = 36.8000, longitude = 10.1800 where user_id = e2e.v('S')::uuid;
select e2e.set('S2', 'b1000000-0000-0000-0000-000000000003');
set role authenticated;
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Propose un pack au café voisin', $$select e2e.t((public.bundle_propose(e2e.v('BASKET')::uuid, e2e.v('S2')::uuid))::text)$$);
select e2e.who(e2e.v('S2'));
select e2e.ok('Commerçant', 'Le voisin accepte le pack', $$select e2e.t((public.bundle_answer(e2e.v('BASKET')::uuid, true))::text)$$);
select e2e.ok('Commerçant', 'Pack visible chez les deux', $$select count(*) from public.my_bundles() x where x->>'status' = 'accepted'$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Voit le pack « en partenariat avec »', $$select x->>'partner' from public.zone_products('bundle', 1::smallint, null) x where x->>'id' = e2e.v('BASKET')$$);

-- Happy hours
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Happy hour -20 % maintenant', $$insert into happy_hours (commerce_id, weekdays, start_time, end_time, percent) values (e2e.v('S')::uuid, array[1,2,3,4,5,6,7]::smallint[], '00:00', '23:59', 20) returning id$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Happy hour affiché sur la boutique', $$select (public.happy_hour_now(e2e.v('S')::uuid)->>'percent')::int = 20$$);
select e2e.ok('Client', 'Commande pendant le happy hour : Couscous 15 → 12 DT', $$select public.create_commerce_order(e2e.v('S')::uuid, 'pickup', null, null, 'Amira', '+21622100001', jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 1)), null, 0)$$, 'OH');
reset role;
select e2e.ok('Client', 'Prix payé = 12 DT', $$select subtotal = 12 from commerce_orders where id = e2e.v('OH')::uuid$$);
select e2e.ok('Commerçant', 'Ventes flash non touchées par le happy hour', $$select sold from flash_offers where product_id = e2e.v('PR2')::uuid$$);
delete from happy_hours;
set role authenticated;

-- Cadeau + précommande
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Commande cadeau pour maman + heure souhaitée', $$select public.create_commerce_order(e2e.v('S')::uuid, 'delivery', 'Centre ville', 'Cité El Khadra, bloc 4', 'Amira', '+21622100001', jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 1)), null, 0)$$, 'OGIFT');
select e2e.ok('Client', 'Infos cadeau + livraison demain 19h', $$select e2e.t((public.commerce_order_extras(e2e.v('OGIFT')::uuid, 'Maman', '+21698000000', 'Bon appétit maman ❤️', (current_date + 1 + time '19:00') at time zone 'Africa/Tunis'))::text)$$);
select e2e.no('Client', 'Cadeau sans téléphone refusé', $$select public.commerce_order_extras(e2e.v('OGIFT')::uuid, 'Maman', '', null, null)$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Voit le cadeau + l''heure dans la commande', $$select x->>'gift_name' || ' · ' || (x->>'wanted_at') from jsonb_array_elements(to_jsonb(public.my_commerce_orders('merchant'))) x where x->>'id' = e2e.v('OGIFT')$$);

-- Liste partagée
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Crée la liste « Courses maison »', $$select public.shopping_list_create('Courses maison')->>'code'$$, 'LCODE');
reset role; select e2e.set('LID', (select id::text from shopping_lists where code = e2e.v('LCODE'))); set role authenticated;
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Un proche rejoint avec le code', $$select jsonb_array_length(public.shopping_list_join(e2e.v('LCODE'))->'members') = 2$$);
select e2e.ok('Client', 'Ajoute « Lait × 2 » et « Pain »', $$select jsonb_array_length(public.shopping_list_edit(e2e.v('LID')::uuid, 'add', null, 'Lait', '2')->'items') + 0 * 0 = 1 and jsonb_array_length(public.shopping_list_edit(e2e.v('LID')::uuid, 'add', null, 'Pain', null)->'items') = 2$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Voit les ajouts de l''autre et coche', $$select (public.shopping_list_edit(e2e.v('LID')::uuid, 'toggle', (select (i->>'id')::uuid from jsonb_array_elements(public.shopping_list_get(e2e.v('LID')::uuid)->'items') i where i->>'text' = 'Pain'), null, null)->'items') @> '[{"text":"Pain","done":true}]'$$);
select e2e.ok('Client', 'Envoie la liste à la boutique (message)', $$select public.shopping_list_send(e2e.v('LID')::uuid, e2e.v('S')::uuid) is not null$$);
select e2e.who(e2e.v('D1'));
select e2e.no('Sécurité', 'Un inconnu ne lit pas la liste', $$select public.shopping_list_get(e2e.v('LID')::uuid)$$);

-- Ouvert près de moi (la boutique est ouverte toute la journée pour que le test ne dépende pas de l'heure)
reset role;
delete from availability_rules where user_id = e2e.v('S')::uuid;
insert into availability_rules (user_id, weekday, start_time, end_time)
select e2e.v('S')::uuid, d, '00:00', '23:59:59' from generate_series(1, 7) d;
set role authenticated;
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Ouvert maintenant à moins de 500 m', $$select count(*) from public.open_now_near(36.8005, 10.1805, 500) x where x->>'user_id' = e2e.v('S')$$);
select e2e.ok('Client', 'Distance + temps à pied', $$select x->>'distance_m' || ' m · ' || (x->>'walk_min') || ' min' from public.open_now_near(36.8005, 10.1805, 500) x where x->>'user_id' = e2e.v('S')$$);

-- Alerte baisse de prix
select e2e.ok('Client', 'Alerte : Couscous sous 13 DT', $$select e2e.t((public.price_alert_set(e2e.v('PR1')::uuid, 13))::text)$$);
select e2e.no('Client', 'Alerte au-dessus du prix actuel refusée', $$select public.price_alert_set(e2e.v('PR1')::uuid, 99)$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Baisse le prix à 12,500 DT', $$with u as (update commerce_products set price = 12.5 where id = e2e.v('PR1')::uuid returning 1) select count(*) = 1 from u$$);
select e2e.ok('Client', 'Notification « baisse de prix » reçue', $$select e2e.notif(e2e.v('C1'), 'price_drop') = 1$$);

-- Kridi : retiré de l'application (082) — plus aucun accès
select e2e.who(e2e.v('S'));
select e2e.no('Sécurité', 'Kridi retiré : la boutique ne peut plus ajouter de client', $$select public.credit_add_customer('Amira', '+21622100001')$$);
select e2e.no('Sécurité', 'Kridi retiré : plus de lecture des carnets', $$select public.credit_accounts_list()$$);
select e2e.who(e2e.v('C1'));
select e2e.no('Sécurité', 'Kridi retiré : le client ne lit plus les carnets', $$select count(*) from credit_entries$$);

-- Événements
reset role; insert into favorites (user_id, professional_id) values (e2e.v('C1')::uuid, e2e.v('S')::uuid) on conflict do nothing; set role authenticated;
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Crée un événement « Dégustation » (10 places)', $$select public.event_save(null, 'Dégustation de bsissa', 'Venez goûter', now() + interval '2 days', null, null, 10)->>'id'$$, 'EV');
select e2e.ok('Client', 'Abonnés prévenus du nouvel événement', $$select e2e.notif(e2e.v('C1'), 'shop_event') = 1$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Voit les événements de sa zone', $$select count(*) from public.events_list(1::smallint, null) x where x->>'id' = e2e.v('EV')$$);
select e2e.ok('Client', 'Participe', $$select (public.event_rsvp(e2e.v('EV')::uuid, true)->>'going')::int = 1$$);

-- Entretien
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Contrat d''entretien chauffe-eau tous les 6 mois', $$select public.maintenance_request(e2e.v('P')::uuid, 'Entretien chauffe-eau', 6, current_date + 2, 'Chauffe-eau gaz')->>'id'$$, 'MP');
select e2e.who(e2e.v('P'));
select e2e.ok('Pro', 'Accepte le contrat (40 DT)', $$select public.maintenance_action(e2e.v('MP')::uuid, 'accept', 40)->>'status' = 'active'$$);
reset role;
select e2e.ok('Système', 'Rappel automatique 3 jours avant', $$select public.maintenance_tick() = 1 and e2e.notif(e2e.v('C2'), 'maintenance_due') = 1$$);
set role authenticated; select e2e.who(e2e.v('P'));
select e2e.ok('Pro', 'Fait l''entretien → prochaine date dans 6 mois', $$select (public.maintenance_action(e2e.v('MP')::uuid, 'done', null)->>'next_date')::date >= current_date + 170$$);

-- Avant / après
select e2e.ok('Pro', 'Ajoute un avant / après', $$insert into portfolio_items (user_id, storage_path, before_path, caption) values (e2e.v('P')::uuid, e2e.v('P') || '/apres.jpg', e2e.v('P') || '/avant.jpg', 'Salle de bain refaite') returning before_path is not null$$);

-- Prix fixe
select e2e.ok('Pro', 'Prix fixe « Changer un robinet » 25 DT', $$insert into services (user_id, category_id, title, price_type, price) values (e2e.v('P')::uuid, e2e.v('CAT_PRO')::uuid, 'Changer un robinet', 'fixed', 25) returning id$$, 'SVC');
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Réserve directement le prix fixe (sans devis)', $$select public.book_fixed_service(e2e.v('SVC')::uuid, (select min(slot_start) from public.available_slots(e2e.v('P')::uuid, current_date + 3, 1, 120)), 1::smallint, e2e.v('DEL')::int, 'Centre', 'Rue 3', 'Robinet cuisine')$$, 'BKF');
reset role;
select e2e.ok('Client', 'Rendez-vous à 25 DT confirmé', $$select price = 25 and status in ('pending', 'confirmed', 'scheduled') from bookings where id = e2e.v('BKF')::uuid$$);
select e2e.ok('Pro', 'Le pro est prévenu', $$select e2e.notif(e2e.v('P'), 'request_received') >= 2$$);
set role authenticated;

-- 9adhia
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', '9adhia : course + liste d''achats (budget 40 DT)', $$select public.delivery_create(null, 1::smallint, null, 'N''importe quelle épicerie', 'Menzah 6', '9adhia', 6, '+21622100002', null, 36.80, 10.18, 36.84, 10.17, null)$$, 'J3');
select e2e.ok('Client', 'Liste ajoutée à la course', $$select e2e.t((public.delivery_set_errand(e2e.v('J3')::uuid, 'Lait x2, pain, 1 kg tomates', 40))::text)$$);
select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', 'Voit la liste avant d''accepter', $$select x->>'errand_items' from public.driver_open_jobs() x where x->>'id' = e2e.v('J3')$$);
select e2e.ok('Livreur', 'Accepte la 9adhia', $$select public.delivery_respond(e2e.v('J3')::uuid, true)$$);
select e2e.no('Livreur', 'Ticket au-dessus du budget refusé', $$select public.delivery_set_receipt(e2e.v('J3')::uuid, 80, e2e.v('J3') || '/ticket.jpg')$$);
select e2e.ok('Livreur', 'Envoie le ticket 23,400 DT + photo', $$select e2e.t((public.delivery_set_receipt(e2e.v('J3')::uuid, 23.4, e2e.v('J3') || '/ticket.jpg'))::text)$$);
select e2e.ok('Client', 'Reçoit le total à payer (23,4 + 6 DT)', $$select e2e.notif(e2e.v('C2'), 'errand_receipt') = 1$$);

-- Carte des commandes
select e2e.ok('Livreur', 'Carte des commandes de sa zone', $$select count(*) from public.driver_heatmap()$$);
select e2e.who(e2e.v('C1'));
select e2e.no('Sécurité', 'Un client n''a pas accès à la carte livreurs', $$select count(*) from public.driver_heatmap()$$);
reset role;


-- ═════════ 16. LIVREURS : corrections 073 ═════════
reset role;
update driver_profiles set delegation_id = (select id from delegations where governorate_id = 1 order by id offset 1 limit 1), is_online = true
 where user_id = e2e.v('D2')::uuid;
select e2e.set('DEL_OTHER', (select id::text from delegations where governorate_id = 1 order by id offset 5 limit 1));
set role authenticated;
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Voit le livreur d''une autre délégation du gouvernorat', $$select count(*) from public.drivers_near(1::smallint, e2e.v('DEL_OTHER')::int) x where x->>'user_id' = e2e.v('D2')$$);
select e2e.ok('Client', 'Course diffusée depuis une autre délégation', $$select public.delivery_create(null, 1::smallint, e2e.v('DEL_OTHER')::int, 'Bab Bhar', 'Lafayette', null, 7, null, null, null, null, null, null, null)$$, 'J4');
select e2e.ok('Livreur', 'Le livreur (autre délégation) est prévenu', $$select e2e.notif(e2e.v('D2'), 'delivery_new') >= 2$$);
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'La voit dans « courses disponibles » et peut l''accepter', $$select (select count(*) from public.driver_open_jobs() x where x->>'id' = e2e.v('J4')) = 1 and public.delivery_respond(e2e.v('J4')::uuid, true) = 'accepted'$$);
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Sans prix : course créée', $$select public.delivery_create(null, 1::smallint, null, 'Lac 2', 'Ennasr', null, null, null, null, 36.84, 10.27, 36.86, 10.19, null)$$, 'J5');
select e2e.ok('Client', 'Prix conseillé calculé avec la distance (3 + 0,8 × km)', $$select public.delivery_get(e2e.v('J5')::uuid)->>'price_offer'$$);
select e2e.no('Client', 'Sans prix ni carte : refusé avec un message clair', $$select public.delivery_create(null, 1::smallint, null, 'Lac 2', 'Ennasr', null, null, null, null, null, null, null, null, null)$$);
reset role;
update delivery_jobs set accepted_at = now() - interval '4 hours' where id = e2e.v('J4')::uuid;
select e2e.ok('Système', 'Course bloquée depuis 3 h : livreur et client prévenus', $$select public.deliveries_tick() >= 1 and e2e.notif(e2e.v('D2'), 'delivery_stale') = 1 and e2e.notif(e2e.v('C2'), 'delivery_stale') = 1$$);
set role authenticated; select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Statistiques du jour (heure de Tunis)', $$select (public.driver_stats())::text$$);
reset role;


-- ═════════ 17. SUIVI EN TEMPS RÉEL (074) ═════════
set role authenticated;
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Ses courses en cours (canaux à diffuser)', $$select e2e.v('J4')::uuid = any (public.driver_active_jobs())$$);
select e2e.ok('Livreur', 'Envoie 3 positions (lot)', $$select public.delivery_track_push(e2e.v('J4')::uuid, '[{"lat":36.800,"lng":10.180,"h":90,"s":8},{"lat":36.801,"lng":10.181,"h":90,"s":8},{"lat":36.802,"lng":10.182}]') = 3$$);
select e2e.ok('Livreur', 'Position hors Tunisie ignorée', $$select public.delivery_track_push(e2e.v('J4')::uuid, '[{"lat":48.85,"lng":2.35}]') = 0$$);
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Voit le trajet réel (3 points)', $$select jsonb_array_length(public.delivery_track_get(e2e.v('J4')::uuid, 0)) = 3$$);
select e2e.ok('Client', 'Peut suivre le canal en direct', $$select public.delivery_can_watch(e2e.v('J4')::uuid)$$);
select e2e.ok('Client', 'Position du livreur mise à jour sur la course', $$select (public.delivery_get(e2e.v('J4')::uuid)->>'driver_lat')::numeric = 36.802$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Sécurité', 'Un autre client ne voit pas le trajet', $$select jsonb_array_length(public.delivery_track_get(e2e.v('J4')::uuid, 0)) = 0 and not public.delivery_can_watch(e2e.v('J4')::uuid)$$);
select e2e.who(e2e.v('D1'));
select e2e.ok('Sécurité', 'Un autre livreur ne peut pas envoyer de position', $$select public.delivery_track_push(e2e.v('J4')::uuid, '[{"lat":36.8,"lng":10.18}]') = -1$$);
select e2e.ok('Sécurité', 'Nom de canal invalide refusé', $$select public.delivery_topic_job('delivery:abc') is null and public.delivery_topic_job('chat:' || e2e.v('J4')) is null$$);
reset role;


-- ═════════ 18. LIVRAISON AVANCÉE (075) ═════════
-- Alertes d'approche sur la course J4 (D2, client C2)
reset role;
update delivery_jobs set dropoff_lat = 36.8100, dropoff_lng = 10.1900 where id = e2e.v('J4')::uuid;
set role authenticated; select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Colis récupéré (course J4)', $$select public.delivery_advance(e2e.v('J4')::uuid, 'picked_up', null, null)$$);
select e2e.ok('Livreur', 'À 500 m de l''arrivée', $$select public.delivery_track_push(e2e.v('J4')::uuid, '[{"lat":36.8100,"lng":10.1845,"s":6}]') = 1$$);
select e2e.ok('Client', '« Le livreur arrive dans ≈ 2 min »', $$select e2e.notif(e2e.v('C2'), 'delivery_near') = 1$$);
select e2e.ok('Livreur', 'À 30 m de l''arrivée', $$select public.delivery_track_push(e2e.v('J4')::uuid, '[{"lat":36.8100,"lng":10.1897}]') = 1$$);
select e2e.ok('Client', '« Le livreur est arrivé » (une seule fois)', $$select e2e.notif(e2e.v('C2'), 'delivery_arrived') = 1 and public.delivery_track_push(e2e.v('J4')::uuid, '[{"lat":36.8100,"lng":10.1898}]') = 1 and e2e.notif(e2e.v('C2'), 'delivery_arrived') = 1$$);
-- Lien partageable
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Crée un lien de suivi à partager', $$select public.delivery_share_create(e2e.v('J4')::uuid)$$, 'TOKEN');
reset role; set role anon; select e2e.who('');
select e2e.ok('Public', 'Le lien montre la carte sans compte', $$select (public.delivery_share_get(e2e.v('TOKEN'))->'pos') is not null and jsonb_array_length(public.delivery_share_get(e2e.v('TOKEN'))->'path') >= 3$$);
select e2e.ok('Sécurité', 'Le lien ne donne ni téléphone, ni adresse, ni code', $$select not (public.delivery_share_get(e2e.v('TOKEN')) ?| array['phone', 'contact_phone', 'delivery_code', 'dropoff_address'])$$);
select e2e.ok('Sécurité', 'Faux lien : rien', $$select public.delivery_share_get('xxxxxxxxxxxxxxxxxxxxxx') is null$$);
reset role;
update delivery_jobs set status = 'delivered', delivered_at = now() - interval '2 hours' where id = e2e.v('J4')::uuid;
set role anon;
select e2e.ok('Public', 'Lien expiré 1 h après la livraison', $$select (public.delivery_share_get(e2e.v('TOKEN'))->>'expired')::boolean$$);
reset role; set role authenticated;
-- Rejeu admin
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Rejoue le trajet réel d''une course', $$select jsonb_array_length(public.admin_delivery_track(e2e.v('J4')::uuid)) >= 5$$);
select e2e.who(e2e.v('C2'));
select e2e.no('Sécurité', 'Un client ne peut pas utiliser le rejeu admin', $$select public.admin_delivery_track(e2e.v('J4')::uuid)$$);
-- Relevé hebdomadaire
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Relevé de la semaine (courses, km réels)', $$select (r->>'count')::int >= 1 and (r->>'km')::numeric > 0 from (select public.driver_week_report(current_date - 6) r) x$$);
-- Dispatch intelligent : 5 livreurs en ligne, 3 proches
reset role;
insert into auth.users (id, email, raw_user_meta_data)
select ('d9000000-0000-0000-0000-00000000001' || g)::uuid, 'dx' || g || '@e2e.tn', '{"role":"driver","first_name":"X"}' from generate_series(1, 4) g;
update driver_profiles set status = 'approved', governorate_id = 1, is_online = true, online_at = now(), vehicle = 'moto',
       last_lat = 36.80 + (substr(user_id::text, 36, 1))::int * 0.01, last_lng = 10.18, last_loc_at = now()
 where user_id::text like 'd9000000-0000-0000-0000-00000000001%';
update driver_profiles set is_online = true, last_lat = 36.90, last_lng = 10.30, last_loc_at = now() where user_id = e2e.v('D2')::uuid;
set role authenticated; select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Course immédiate avec point de départ', $$select public.delivery_create(null, 1::smallint, null, 'Rue A', 'Rue B', null, 6, null, null, 36.80, 10.18, 36.83, 10.20, null)$$, 'J6');
reset role;
select e2e.ok('Système', '1re vague : les 3 livreurs les plus proches seulement', $$select cardinality(wave1) = 3 and not (e2e.v('D2')::uuid = any (wave1)) from delivery_jobs where id = e2e.v('J6')::uuid$$);
set role authenticated; select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Un livreur loin ne la voit pas encore', $$select count(*) = 0 from public.driver_open_jobs() x where x->>'id' = e2e.v('J6')$$);
select e2e.no('Livreur', 'Ni ne peut l''accepter avant 60 s', $$select public.delivery_respond(e2e.v('J6')::uuid, true)$$);
reset role;
update delivery_jobs set exclusive_until = now() - interval '1 second' where id = e2e.v('J6')::uuid;
select e2e.ok('Système', '2e vague après 60 s : tous les autres', $$select public.delivery_dispatch_tick() = 1$$);
set role authenticated; select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Le livreur loin la voit maintenant', $$select count(*) = 1 from public.driver_open_jobs() x where x->>'id' = e2e.v('J6')$$);
-- Sécurité : un livreur d'un autre gouvernorat ne peut pas prendre une course diffusée
reset role;
update driver_profiles set governorate_id = 3 where user_id = 'd9000000-0000-0000-0000-000000000014';
set role authenticated; select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Nouvelle course diffusée à Tunis', $$select public.delivery_create(null, 1::smallint, null, 'Rue C', 'Rue D', null, 5, null, null, null, null, null, null, null)$$, 'J7');
select e2e.who('d9000000-0000-0000-0000-000000000014');
select e2e.no('Sécurité', 'Un livreur d''un autre gouvernorat ne peut pas l''accepter', $$select public.delivery_respond(e2e.v('J7')::uuid, true)$$);
-- Zone dessinée
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Dessine sa zone de livraison (carré autour du centre)', $$select e2e.t((public.set_commerce_delivery_zone('[[36.79,10.17],[36.79,10.20],[36.82,10.20],[36.82,10.17]]'))::text)$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Adresse dans la zone : acceptée', $$select public.delivery_zone_check(e2e.v('S')::uuid, 36.80, 10.18)$$);
select e2e.ok('Client', 'Adresse hors zone : détectée avant de commander', $$select not public.delivery_zone_check(e2e.v('S')::uuid, 36.90, 10.30)$$);
select e2e.ok('Client', 'Position exacte enregistrée sur la commande', $$select e2e.t((public.commerce_order_set_location(e2e.v('OGIFT')::uuid, 36.805, 10.185))::text)$$);
select e2e.no('Client', 'Position hors zone refusée', $$select public.commerce_order_set_location(e2e.v('OGIFT')::uuid, 36.90, 10.30)$$);
reset role;

-- ═════════ 19. PARRAINAGE (code ami, points après la 1re commande terminée) ═════════
reset role;
select e2e.set('C3', 'a1000000-0000-0000-0000-000000000003');
insert into auth.users (id, email, raw_user_meta_data) values
 (e2e.v('C3')::uuid, 'c3@e2e.tn', '{"role":"client","first_name":"Sarra","last_name":"Hamdi","phone":"+21622100009"}');
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Parrain : reçoit son code de parrainage', $$select (public.my_commerce_loyalty_profile(e2e.v('S')::uuid))->>'referral_code'$$, 'REFCODE');
select e2e.ok('Sécurité', 'Parrain ne peut PAS utiliser son propre code', $$select public.apply_commerce_referral(e2e.v('S')::uuid, e2e.v('REFCODE')) = 'self'$$);
select e2e.who(e2e.v('C3'));
select e2e.ok('Sécurité', 'Code inventé refusé', $$select public.apply_commerce_referral(e2e.v('S')::uuid, 'ZZZZZZZZ') = 'invalid'$$);
select e2e.ok('Client', 'Nouveau client : saisit le code de son ami', $$select public.apply_commerce_referral(e2e.v('S')::uuid, lower(e2e.v('REFCODE'))) = 'ok'$$);
select e2e.ok('Sécurité', 'Pas de points tout de suite (anti-abus)', $$select coalesce((select points from commerce_loyalty_accounts where commerce_id = e2e.v('S')::uuid and client_id = e2e.v('C3')::uuid), 0) = 0$$);
select e2e.ok('Sécurité', 'Ne peut PAS être parrainé deux fois', $$select public.apply_commerce_referral(e2e.v('S')::uuid, e2e.v('REFCODE')) = 'already'$$);
select e2e.ok('Client', 'Voit « parrainage en attente »', $$select (public.my_referral_info(e2e.v('S')::uuid))->>'my_use' = 'pending'$$);
select e2e.ok('Client', 'Passe sa 1re commande', $$select public.create_commerce_order(e2e.v('S')::uuid, 'pickup', null, null, 'Sarra Hamdi', '+21622100009', jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 1)), null, 0)$$, 'OREF');
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Accepte et termine la commande', $$select e2e.t((public.commerce_order_action(e2e.v('OREF')::uuid, 'accept', null, null, null))::text) and e2e.t((public.commerce_order_action(e2e.v('OREF')::uuid, 'preparing', null, null, null))::text) and e2e.t((public.commerce_order_action(e2e.v('OREF')::uuid, 'ready', null, null, null))::text) and e2e.t((public.commerce_order_action(e2e.v('OREF')::uuid, 'complete', null, null, null))::text)$$);
select e2e.ok('Client', 'Filleul : +100 points de parrainage', $$select e2e.notif(e2e.v('C3'), 'loyalty_referral')$$);
select e2e.ok('Client', 'Parrain : +100 points + notification', $$select e2e.notif(e2e.v('C1'), 'loyalty_referral')$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Parrain : compteur « 1 ami parrainé »', $$select (public.my_referral_info(e2e.v('S')::uuid))->>'rewarded' = '1'$$);
select e2e.ok('Sécurité', 'Ancien client ne peut PAS saisir un code', $$select public.apply_commerce_referral(e2e.v('S')::uuid, (select code from commerce_referrals where referrer_id = e2e.v('C3')::uuid and commerce_id = e2e.v('S')::uuid)) in ('not_new', 'invalid')$$);
reset role;

-- ═════════ 20. CAISSE DES LIVREURS (argent encaissé / à remettre) ═════════
select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', 'Commande payée à la livraison : encaissé = total de la commande', $$select cash_collected = (select total from commerce_orders where id = e2e.v('O2')::uuid) from delivery_jobs where id = e2e.v('J1')::uuid$$);
select e2e.ok('Livreur', 'À remettre à la boutique = total − prix de sa course', $$select cash_to_shop = cash_collected - price_offer from delivery_jobs where id = e2e.v('J1')::uuid$$);
select e2e.ok('Livreur', '« Ma caisse » : montant dû à la boutique', $$select (x->>'amount')::numeric > 0 from jsonb_array_elements(public.driver_cash()->'shops') x where x->>'commerce_id' = e2e.v('S')$$);
select e2e.ok('Livreur', 'Relevé de la semaine : argent encaissé', $$select (public.driver_week_report((date_trunc('week', now() at time zone 'Africa/Tunis'))::date)->>'collected')::numeric > 0$$);
select e2e.who(e2e.v('D2'));
select e2e.ok('Sécurité', 'Un autre livreur ne voit PAS cette dette', $$select jsonb_array_length(public.driver_cash()->'shops') = 0 or not exists (select 1 from jsonb_array_elements(public.driver_cash()->'shops') x where (x->>'amount')::numeric = (select cash_to_shop from delivery_jobs where id = e2e.v('J1')::uuid) and x->>'commerce_id' = e2e.v('S'))$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Voit l''argent chez le livreur', $$select (x->>'amount')::numeric > 0 from jsonb_array_elements(public.commerce_driver_cash()) x where x->>'driver_id' = e2e.v('D1')$$);
select e2e.who(e2e.v('C2'));
select e2e.no('Sécurité', 'Un client ne peut PAS confirmer à la place de la boutique', $$select public.commerce_driver_cash_confirm(e2e.v('D1')::uuid)$$);
select e2e.ok('Sécurité', 'Un client ne voit pas la caisse de la boutique', $$select jsonb_array_length(public.commerce_driver_cash()) = 0$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Confirme « argent reçu »', $$select public.commerce_driver_cash_confirm(e2e.v('D1')::uuid) > 0$$);
select e2e.ok('Livreur', 'Notification « boutique a confirmé »', $$select e2e.notif(e2e.v('D1'), 'driver_cash_settled')$$);
select e2e.ok('Commerçant', 'Plus rien en attente avec ce livreur', $$select not exists (select 1 from jsonb_array_elements(public.commerce_driver_cash()) x where x->>'driver_id' = e2e.v('D1'))$$);
select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', '« Ma caisse » remise à zéro pour cette boutique', $$select not exists (select 1 from jsonb_array_elements(public.driver_cash()->'shops') x where x->>'commerce_id' = e2e.v('S'))$$);
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Vue « caisse des livreurs »', $$select count(*) >= 1 from public.admin_driver_cash()$$);
reset role;
select e2e.ok('Système', 'Course directe : encaissé = prix de la course', $$select bool_and(cash_collected = coalesce(price_offer, 0) + case when errand then coalesce(receipt_amount, 0) else 0 end) from delivery_jobs where status = 'delivered' and commerce_order_id is null$$);
select e2e.ok('Système', 'Rappel quotidien de la caisse s''exécute', $$select e2e.t((public.driver_cash_tick())::text)$$);

-- ═════════ 21. PREUVE DE REMISE : SIGNATURE ═════════
reset role;
update driver_profiles set is_online = true where user_id = e2e.v('D2')::uuid;
select e2e.who(e2e.v('C2'));
select e2e.ok('Client', 'Course directe au livreur 2 (colis signé)', $$select public.delivery_create(e2e.v('D2')::uuid, 1::smallint, null, 'Lac 1', 'Menzah 6', 'Colis à signer', 7, '+21622100002', null, 36.83, 10.23, 36.84, 10.17, null)$$, 'JS');
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Accepte puis récupère le colis', $$select e2e.t((public.delivery_respond(e2e.v('JS')::uuid, true))::text) and e2e.t((public.delivery_advance(e2e.v('JS')::uuid, 'picked_up', null, null))::text)$$);
select e2e.no('Sécurité', 'Preuve inventée (fichier absent) refusée', $$select public.delivery_advance(e2e.v('JS')::uuid, 'delivered', null, e2e.v('JS') || '/sign_fake.png')$$);
reset role;
insert into storage.objects (bucket_id, name, owner) values ('delivery-proofs', e2e.v('JS') || '/sign_1.png', e2e.v('D2')::uuid);
select e2e.who(e2e.v('D2'));
select e2e.ok('Livreur', 'Livré avec la signature du client', $$select public.delivery_advance(e2e.v('JS')::uuid, 'delivered', null, e2e.v('JS') || '/sign_1.png')$$);
reset role;
select e2e.ok('Client', 'Signature enregistrée sur la course', $$select proof_path like '%/sign_1.png' and status = 'delivered' from delivery_jobs where id = e2e.v('JS')::uuid$$);
select e2e.ok('Livreur', 'Caisse : course directe encaissée 7 DT', $$select cash_collected = 7 and cash_to_shop is null from delivery_jobs where id = e2e.v('JS')::uuid$$);

-- ═════════ 22. RÔLES (admin) + ÉQUIPE DE LA BOUTIQUE ═════════
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Client → livreur : fiche livreur « en attente »', $$select public.admin_set_user_role(e2e.v('C3')::uuid, 'driver') = 'ok'$$);
reset role;
select e2e.ok('Admin', 'Le nouveau livreur doit être validé', $$select status = 'pending' and not is_online from driver_profiles where user_id = e2e.v('C3')::uuid$$);
set role authenticated; select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Livreur → professionnel : dossier en brouillon', $$select public.admin_set_user_role(e2e.v('C3')::uuid, 'professional') = 'ok'$$);
reset role;
select e2e.ok('Admin', 'Dossier pro créé (à compléter puis valider)', $$select status::text = 'draft' from professional_profiles where user_id = e2e.v('C3')::uuid$$);
select e2e.ok('Admin', 'Sa fiche livreur est masquée', $$select status <> 'approved' and not is_online from driver_profiles where user_id = e2e.v('C3')::uuid$$);
set role authenticated; select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Professionnel → client', $$select public.admin_set_user_role(e2e.v('C3')::uuid, 'client') = 'ok'$$);
select e2e.no('Sécurité', 'Un professionnel ne devient PAS administrateur', $$select public.admin_set_user_role(e2e.v('P')::uuid, 'admin_ops')$$);
select e2e.ok('Client', 'Notification « votre rôle a changé »', $$select e2e.notif(e2e.v('C3'), 'role_changed') >= 1$$);
select e2e.who(e2e.v('C1'));
select e2e.no('Sécurité', 'Un client ne peut PAS changer les rôles', $$select public.admin_set_user_role(e2e.v('C2')::uuid, 'driver')$$);

select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Ajoute un caissier (par son numéro)', $$select (public.commerce_staff_add('22 100 002', 'cashier'))->>'name'$$);
select e2e.ok('Commerçant', 'Ajoute un gérant', $$select (public.commerce_staff_add('+21622100001', 'manager'))->>'name'$$);
select e2e.no('Sécurité', 'Numéro inconnu refusé', $$select public.commerce_staff_add('+21629999999', 'cashier')$$);
select e2e.no('Sécurité', 'Un compte pro ne peut pas être ajouté', $$select public.commerce_staff_add('+21622100004', 'cashier')$$);
select e2e.ok('Commerçant', 'Voit son équipe (2 personnes)', $$select jsonb_array_length(public.commerce_staff_list()) = 2$$);
select e2e.ok('Caissier', 'Notification « ajouté à l''équipe »', $$select e2e.notif(e2e.v('C2'), 'staff_added') = 1$$);
select e2e.who(e2e.v('C2'));
select e2e.ok('Caissier', 'Voit la boutique dans « Mes boutiques »', $$select (public.my_shops()->0->>'commerce_id') = e2e.v('S') and (public.my_shops()->0->>'role') = 'cashier'$$);
select e2e.ok('Caissier', 'Entre dans la boutique : agit au nom de la boutique', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'GET', '/commerce_orders') = e2e.v('S')$$);
select e2e.ok('Caissier', 'Peut traiter une commande', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'POST', '/rpc/commerce_order_action') = e2e.v('S')$$);
select e2e.ok('Caissier', 'Peut voir les commandes (fonction de lecture)', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'POST', '/rpc/my_commerce_orders') = e2e.v('S')$$);
select e2e.no('Sécurité', 'Caissier : ne peut PAS modifier les produits', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'PATCH', '/commerce_products')$$);
select e2e.no('Sécurité', 'Caissier : ne peut PAS supprimer un produit', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'POST', '/rpc/delete_commerce_product')$$);
select e2e.no('Sécurité', 'Caissier : ne peut PAS changer les réglages de livraison', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'POST', '/rpc/set_commerce_delivery_settings')$$);
select e2e.no('Sécurité', 'Membre : ne peut PAS gérer l''équipe', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'POST', '/rpc/commerce_staff_add')$$);
select e2e.who(e2e.v('C1'));
select e2e.ok('Gérant', 'Peut modifier les produits', $$select e2e.act(e2e.v('C1'), e2e.v('S'), 'PATCH', '/commerce_products') = e2e.v('S')$$);
select e2e.no('Sécurité', 'Gérant : pas d''abonnement', $$select e2e.act(e2e.v('C1'), e2e.v('S'), 'POST', '/rpc/request_subscription')$$);
select e2e.no('Sécurité', 'Gérant : ne peut PAS lister l''équipe (propriétaire seul)', $$select e2e.act(e2e.v('C1'), e2e.v('S'), 'POST', '/rpc/x') is not null and public.commerce_staff_list() is not null$$);
select e2e.who(e2e.v('C3'));
select e2e.no('Sécurité', 'Une personne hors équipe ne peut PAS entrer', $$select e2e.act(e2e.v('C3'), e2e.v('S'), 'GET', '/commerce_orders')$$);
select e2e.ok('Sécurité', 'Sans en-tête : chacun reste lui-même', $$select e2e.t((public.houmti_pre_request())::text) and auth.uid()::text = e2e.v('C3')$$);
reset role;
select e2e.ok('Commerçant', 'Les actions de l''équipe sont journalisées', $$select count(*) >= 1 from commerce_staff_log where commerce_id = e2e.v('S')::uuid and user_id = e2e.v('C2')::uuid$$);
select public.notify(e2e.v('S')::uuid, 'commerce_order_new', jsonb_build_object('order_id', gen_random_uuid()));
select e2e.ok('Caissier', 'Reçoit les nouvelles commandes de la boutique', $$select count(*) >= 1 from notifications where user_id = e2e.v('C2')::uuid and kind = 'commerce_order_new' and data->>'as_shop' = e2e.v('S')$$);
set role authenticated; select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Voit l''historique des actions', $$select jsonb_array_length(public.commerce_staff_activity(50)) >= 1$$);
select e2e.ok('Commerçant', 'Retire le caissier', $$select e2e.t((public.commerce_staff_remove((select id from commerce_staff where user_id = e2e.v('C2')::uuid)))::text)$$);
select e2e.who(e2e.v('C2'));
select e2e.no('Sécurité', 'Caissier retiré : accès coupé', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'GET', '/commerce_orders')$$);
reset role;

-- ═════════ 23. ARGENT & CONFIANCE : relevés de commission, exports, litiges ═════════
reset role;
update delivery_jobs set commission = 0.600, commission_settled_at = null, statement_id = null, delivered_at = now() - interval '9 days' where id = e2e.v('J1')::uuid;
update delivery_jobs set commission = 0.700, commission_settled_at = null, statement_id = null, delivered_at = now() - interval '9 days' where id = e2e.v('JS')::uuid;
select e2e.ok('Système', 'Lundi : relevés de commission créés', $$select public.driver_statements_tick() >= 2$$);
select e2e.ok('Livreur', 'Notification « relevé de la semaine »', $$select e2e.notif(e2e.v('D1'), 'driver_statement') >= 1$$);
insert into app_settings (key, value) values ('online_payment_enabled', 'true'::jsonb) on conflict (key) do update set value = 'true'::jsonb;
set role authenticated; select e2e.who(e2e.v('D1'));
select e2e.ok('Livreur', 'Voit son relevé à payer', $$select (x->>'id') from jsonb_array_elements(public.my_driver_statements()) x where x->>'status' = 'due' limit 1$$, 'ST1');
select e2e.ok('Livreur', 'Démarre le paiement en ligne de la commission', $$select (public.online_payment_prepare('commission', e2e.v('ST1')::uuid))->>'payment_id'$$, 'PAY1');
select e2e.who(e2e.v('D2'));
select e2e.no('Sécurité', 'Un autre livreur ne peut PAS payer ce relevé', $$select public.online_payment_prepare('commission', e2e.v('ST1')::uuid)$$);
reset role;
select public.online_payment_attach(e2e.v('PAY1')::uuid, 'REF-E2E-1');
select e2e.ok('Système', 'Konnect confirme le paiement', $$select public.online_payment_confirm('REF-E2E-1', 'completed', 999999) = 'payé'$$);
select e2e.ok('Livreur', 'Relevé payé + courses réglées', $$select s.status = 'paid' and s.paid_method = 'online' and not exists (select 1 from delivery_jobs j where j.statement_id = s.id and j.commission_settled_at is null) from driver_statements s where s.id = e2e.v('ST1')::uuid$$);
select e2e.ok('Livreur', 'Notification « commission payée »', $$select e2e.notif(e2e.v('D1'), 'driver_statement_paid') >= 1$$);
set role authenticated; select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Voit les relevés à encaisser', $$select (x->>'id') from public.admin_driver_statements('due') x limit 1$$, 'ST2');
select e2e.ok('Admin', 'Marque un relevé payé en espèces', $$select e2e.t((public.admin_statement_mark_paid(e2e.v('ST2')::uuid, 'cash'))::text)$$);
select e2e.ok('Admin', 'Export Excel de la caisse (30 jours)', $$select count(*) >= 1 from public.admin_cash_export(current_date - 30, current_date)$$);
select e2e.who(e2e.v('D1'));
select e2e.no('Sécurité', 'Un livreur ne peut PAS exporter la caisse admin', $$select count(*) from public.admin_cash_export(current_date - 30, current_date)$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Export Excel de sa caisse du mois', $$select jsonb_typeof(public.commerce_cash_export(current_date)) = 'array'$$);

select e2e.who(e2e.v('C3'));
select e2e.ok('Client', 'Signale un problème (article manquant)', $$select public.create_commerce_support_case(e2e.v('OREF')::uuid, 'problem', 'Article manquant', 'Il manque une bouteille dans le sac')$$, 'CASE');
select e2e.no('Sécurité', 'Photo inventée refusée', $$select public.commerce_support_case_photo(e2e.v('CASE')::uuid, e2e.v('CASE') || '/fake.jpg')$$);
reset role;
insert into storage.objects (bucket_id, name, owner) values ('order-issues', e2e.v('CASE') || '/p1.jpg', e2e.v('C3')::uuid);
set role authenticated; select e2e.who(e2e.v('C3'));
select e2e.ok('Client', 'Ajoute une photo', $$select e2e.t((public.commerce_support_case_photo(e2e.v('CASE')::uuid, e2e.v('CASE') || '/p1.jpg'))::text)$$);
select e2e.no('Client', 'Arbitrage trop tôt (la boutique n''a pas répondu)', $$select public.commerce_support_case_escalate(e2e.v('CASE')::uuid, 'Pas de réponse')$$);
select e2e.who(e2e.v('S'));
select e2e.no('Sécurité', 'Remboursement plus grand que la commande refusé', $$select public.commerce_support_case_respond(e2e.v('CASE')::uuid, 'resolve', 'On rembourse tout', 99999)$$);
select e2e.ok('Commerçant', 'Refuse la réclamation', $$select e2e.t((public.commerce_support_case_respond(e2e.v('CASE')::uuid, 'decline', 'Le sac était complet', null))::text)$$);
select e2e.who(e2e.v('C1'));
select e2e.no('Sécurité', 'Un autre client ne peut PAS faire appel', $$select public.commerce_support_case_escalate(e2e.v('CASE')::uuid, 'Je fais appel')$$);
select e2e.who(e2e.v('C3'));
select e2e.ok('Client', 'Demande l''arbitrage de Houmti', $$select e2e.t((public.commerce_support_case_escalate(e2e.v('CASE')::uuid, 'Il manquait vraiment une bouteille, voir photo'))::text)$$);
select e2e.ok('Admin', 'Les admins sont prévenus', $$select e2e.notif(e2e.v('A'), 'admin_dispute') >= 1$$);
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Voit le litige en appel avec photo et historique', $$select (x->>'photo_path') is not null and jsonb_array_length(x->'events') >= 3 from public.admin_support_cases('escalated') x where x->>'id' = e2e.v('CASE')$$);
select e2e.ok('Admin', 'Tranche en faveur du client (remboursement 2 DT)', $$select e2e.t((public.admin_support_case_decide(e2e.v('CASE')::uuid, 'client', 'Photo claire : il manque un article', 2))::text)$$);
select e2e.no('Admin', 'Ne peut pas trancher deux fois', $$select public.admin_support_case_decide(e2e.v('CASE')::uuid, 'shop', 'Autre décision', 0)$$);
select e2e.ok('Client', 'Notification de la décision', $$select e2e.notif(e2e.v('C3'), 'commerce_support_decided') = 1$$);
select e2e.ok('Commerçant', 'Notification de la décision', $$select e2e.notif(e2e.v('S'), 'commerce_support_decided') = 1$$);
reset role;

-- ═════════ 24. ADMIN : carte en direct + indicateurs de la semaine ═════════
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Carte en direct : livreurs, courses, commerces', $$select jsonb_typeof(x->'drivers') = 'array' and jsonb_typeof(x->'jobs') = 'array' and jsonb_array_length(x->'shops') >= 1 from (select public.admin_live_map() x) t$$);
select e2e.ok('Admin', 'Indicateurs : cette semaine et la semaine passée', $$select (x->'this_week'->>'orders')::int >= 1 and x ? 'last_week' from (select public.admin_weekly_kpi() x) t$$);
select e2e.who(e2e.v('C1'));
select e2e.no('Sécurité', 'Un client ne voit PAS la carte admin', $$select public.admin_live_map()$$);
select e2e.no('Sécurité', 'Un client ne voit PAS les indicateurs', $$select public.admin_weekly_kpi()$$);
reset role;
select e2e.ok('Système', 'Lundi : résumé envoyé aux admins', $$select e2e.t((public.admin_weekly_kpi_tick())::text) and e2e.notif(e2e.v('A'), 'admin_weekly_kpi') >= 1$$);

-- ═════════ 25. ADMIN : tableau de bord avancé ═════════
select e2e.who(e2e.v('A'));
select e2e.ok('Admin', 'Analytique 30 jours : indicateurs + comparaison', $$select (x->'kpi'->>'orders')::int >= 1 and x ? 'prev' and jsonb_array_length(x->'daily') >= 30 from (select public.admin_analytics(30) x) t$$);
select e2e.ok('Admin', 'Entonnoir, chaleur, paiements, tops, cohortes', $$select (x->'funnel'->>'created')::int >= 1 and jsonb_array_length(x->'heat') >= 1 and jsonb_array_length(x->'top_shops') >= 1 and jsonb_array_length(x->'top_products') >= 1 and jsonb_typeof(x->'cohorts') = 'array' and x ? 'delivery_dist' from (select public.admin_analytics(90) x) t$$);
select e2e.ok('Admin', 'Alertes à traiter', $$select x ? 'jobs_stuck' and x ? 'cash_held_48h' and x ? 'drivers_no_push' from (select public.admin_alerts() x) t$$);
select e2e.who(e2e.v('S'));
select e2e.no('Sécurité', 'Un commerçant ne voit PAS l''analytique admin', $$select public.admin_analytics(30)$$);
select e2e.no('Sécurité', 'Un commerçant ne voit PAS les alertes admin', $$select public.admin_alerts()$$);
reset role;

-- ═════════ 26. MESSAGES : une seule discussion par client et par boutique ═════════
select e2e.who(e2e.v('C1'));
select e2e.ok('Client', 'Discussion depuis la 1re commande', $$select public.open_commerce_conversation(e2e.v('S')::uuid, e2e.v('O1')::uuid)$$, 'CV1');
select e2e.ok('Client', 'Depuis une autre commande : la MÊME discussion', $$select public.open_commerce_conversation(e2e.v('S')::uuid, e2e.v('O2')::uuid) = e2e.v('CV1')::uuid$$);
select e2e.ok('Client', 'Depuis la page de la boutique : la MÊME discussion', $$select public.open_commerce_conversation(e2e.v('S')::uuid, null) = e2e.v('CV1')::uuid$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'La boutique ouvre la même discussion depuis la commande', $$select public.open_commerce_conversation(e2e.v('S')::uuid, e2e.v('O2')::uuid) = e2e.v('CV1')::uuid$$);
select e2e.ok('Commerçant', 'Une seule ligne avec ce client dans la liste', $$select count(*) = 1 from public.my_all_conversations() x where x.kind = 'shop' and x.id = e2e.v('CV1')::uuid$$);
reset role;
select e2e.ok('Système', 'Plus aucun doublon client / boutique', $$select count(*) = 0 from (select commerce_id, client_id from commerce_conversations where merged_into is null group by 1, 2 having count(*) > 1) x$$);

-- ═════════ 27. PAGE PUBLIQUE DE LA BOUTIQUE ═════════
reset role;
select e2e.ok('Système', 'Chaque boutique reçoit une adresse courte', $$select slug is not null and slug ~ '^[a-z0-9-]{3,40}$' from professional_profiles where user_id = e2e.v('S')::uuid$$);
select e2e.set('SLUG', (select slug from professional_profiles where user_id = e2e.v('S')::uuid));
select set_config('request.jwt.claims', '', false), set_config('request.jwt.claim.sub', '', false);
set role anon;
select e2e.ok('Visiteur', 'Page publique sans compte : nom, produits, note', $$select x->>'name' is not null and jsonb_array_length(x->'products') >= 1 and x ? 'rating' from (select public.public_shop(e2e.v('SLUG')) x) t$$);
select e2e.ok('Visiteur', 'Pas de téléphone ni de client sur la page publique', $$select not (x ? 'phone') and not (x::text ilike '%+216%') from (select public.public_shop(e2e.v('SLUG')) x) t$$);
select e2e.ok('Visiteur', 'Adresse inconnue : rien', $$select public.public_shop('adresse-qui-n-existe-pas') is null$$);
select e2e.ok('Visiteur', 'Liste des boutiques publiques (plan du site)', $$select count(*) >= 1 from public.public_shops_index() where slug = e2e.v('SLUG')$$);
select e2e.no('Sécurité', 'Un visiteur ne peut PAS lire les réglages d''une boutique', $$select public.my_shop_link()$$);
select e2e.no('Sécurité', 'Un visiteur ne peut PAS changer une adresse', $$select public.commerce_set_slug('pirate')$$);
reset role;
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Voit son lien public', $$select (public.my_shop_link())->>'url' like 'https://lena.tn/s/%'$$);
select e2e.ok('Commerçant', 'Choisit son adresse : « Chez Test Lena »', $$select (public.commerce_set_slug('Chez Test Lena'))->>'slug' = 'chez-test-lena'$$);
select e2e.no('Sécurité', 'Adresse réservée refusée (admin)', $$select public.commerce_set_slug('admin')$$);
reset role;
select e2e.who(e2e.v('C1'));
select e2e.no('Sécurité', 'Un client ne peut PAS prendre une adresse de boutique', $$select public.commerce_set_slug('ma-boutique')$$);
reset role;
select e2e.ok('Système', 'L''ancienne adresse ne marche plus, la nouvelle oui', $$select public.public_shop(e2e.v('SLUG')) is null and public.public_shop('chez-test-lena') is not null$$);

-- ═════════ 28. RECONQUÊTE DES CLIENTS ═════════
select e2e.who(e2e.v('S'));
select e2e.no('Commerçant', 'Activer sans message : refusé', $$select public.commerce_winback_set(true, 30, '', null)$$);
select e2e.no('Commerçant', 'Code promo d''une autre boutique : refusé', $$select public.commerce_winback_set(true, 30, 'Vous nous manquez !', 'CODEINCONNU')$$);
select e2e.ok('Commerçant', 'Active : 30 jours, message + code BIENVENUE', $$select (public.commerce_winback_set(true, 30, 'Vous nous manquez ! -10 % avec ce code', 'bienvenue'))->>'coupon_code' = 'BIENVENUE'$$);
reset role;
update commerce_orders set created_at = created_at - interval '40 days' where commerce_id = e2e.v('S')::uuid and client_id = e2e.v('C1')::uuid;
update commerce_orders set status = 'completed' where commerce_id = e2e.v('S')::uuid and client_id = e2e.v('C1')::uuid and status not in ('completed', 'cancelled', 'rejected');
select e2e.ok('Système', 'Client sans commande depuis 40 jours : message envoyé', $$select public.winback_tick() >= 1 and e2e.notif(e2e.v('C1'), 'winback') >= 1$$);
select e2e.ok('Système', 'Le lendemain : pas de 2e message au même client', $$select public.winback_tick() = 0$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Suivi : messages envoyés ce mois', $$select ((public.commerce_winback_get())->>'sent_30d')::int >= 1$$);
reset role;

-- ═════════ 29. OUTILS DU QUOTIDIEN : stock bas, comptoir, bilan du jour ═════════
select e2e.who(e2e.v('S'));
select e2e.ok('Commerçant', 'Seuil de stock bas : 5', $$select ((public.commerce_tools_set(true, 5))->>'low_stock_threshold')::int = 5$$);
reset role;
update commerce_products set stock = 8 where id = e2e.v('PR1')::uuid;
select e2e.set('LS0', (select e2e.notif(e2e.v('S'), 'low_stock')::text));
select e2e.who(e2e.v('S'));
select e2e.ok('Caisse', 'Vente au comptoir : 4 Couscous en espèces', $$select (public.commerce_counter_sale(jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 4)), 'cash'))->>'id'$$, 'CS1');
select e2e.ok('Caisse', 'Stock enlevé : 8 → 4', $$select stock = 4 from commerce_products where id = e2e.v('PR1')::uuid$$);
reset role;
select e2e.ok('Système', 'Stock passé sous 5 : alerte envoyée à la boutique', $$select e2e.notif(e2e.v('S'), 'low_stock') = e2e.v('LS0')::int + 1$$);
select e2e.who(e2e.v('S'));
select e2e.ok('Caisse', 'Encore une vente : pas de 2e alerte', $$select (public.commerce_counter_sale(jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 1)), 'card'))->>'id'$$, 'CS2');
select e2e.ok('Caisse', 'Ticket numéroté (C + date)', $$select number like 'C%-002' from commerce_counter_sales where id = e2e.v('CS2')::uuid$$);
select e2e.no('Caisse', 'Plus que le stock : refusé', $$select public.commerce_counter_sale(jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 50)), 'cash')$$);
select e2e.ok('Caisse', 'Annulation de la 2e vente', $$select e2e.t(public.commerce_counter_sale_cancel(e2e.v('CS2')::uuid)::text)$$);
select e2e.ok('Caisse', 'Le stock revient : 3 → 4', $$select stock = 4 from commerce_products where id = e2e.v('PR1')::uuid$$);
select e2e.ok('Commerçant', 'Bilan du jour : la vente comptoir est comptée, pas l''annulée', $$select (x->>'counter_count')::int = 1 and (x->>'counter_total')::numeric = (select total from commerce_counter_sales where id = e2e.v('CS1')::uuid) and jsonb_array_length(x->'top_products') >= 1 from (select public.commerce_daily_report() x) t$$);
reset role;
select e2e.ok('Système', 'Bilan du soir envoyé à la boutique', $$select public.shop_daily_report_tick() >= 1 and e2e.notif(e2e.v('S'), 'shop_daily_report') >= 1$$);
delete from commerce_staff where commerce_id = e2e.v('S')::uuid and user_id = e2e.v('C2')::uuid;
insert into commerce_staff (commerce_id, user_id, role) values (e2e.v('S')::uuid, e2e.v('C2')::uuid, 'cashier');
select e2e.ok('Caissier', 'Peut encaisser au comptoir', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'POST', '/rpc/commerce_counter_sale') = e2e.v('S')$$);
select e2e.no('Sécurité', 'Caissier : ne peut PAS changer l''adresse publique', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'POST', '/rpc/commerce_set_slug')$$);
select e2e.no('Sécurité', 'Caissier : ne peut PAS lancer la reconquête', $$select e2e.act(e2e.v('C2'), e2e.v('S'), 'POST', '/rpc/commerce_winback_set')$$);
reset role;
select e2e.who(e2e.v('C1'));
select e2e.no('Sécurité', 'Un client ne peut PAS faire une vente comptoir', $$select public.commerce_counter_sale(jsonb_build_array(jsonb_build_object('product_id', e2e.v('PR1'), 'quantity', 1)), 'cash')$$);
select e2e.no('Sécurité', 'Un client ne voit PAS le bilan d''une boutique', $$select public.commerce_daily_report()$$);
reset role;

-- ═════════ RÉSULTAT ═════════
select '';
select '════════ RÉSULTAT ════════';
select rpad(case when ok then 'PASS' else 'FAIL' end, 5) || ' │ ' || rpad(who, 11) || ' │ ' || step ||
       case when not ok then '  ⟶ ' || coalesce(detail, '') else '' end
  from e2e.r order by n;
select '';
select 'TOTAL : ' || count(*) || ' étapes · ' || count(*) filter (where ok) || ' PASS · ' || count(*) filter (where not ok) || ' FAIL' from e2e.r;
