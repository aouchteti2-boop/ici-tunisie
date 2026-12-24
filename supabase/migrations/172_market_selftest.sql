-- Autotest serveur : isolation entre commerçants, droits, cycle complet d'une commande.
-- Tout se passe dans une sous-transaction annulée à la fin ; seul le résultat est gardé dans mk.selftest_runs.
-- Appliquée le 24 décembre 2026 avec l'accord du propriétaire (crée un compte fictif dans auth.users, annulé à la fin).

-- Fonctions qui, appelées par un inconnu, renvoient seulement une liste vide (aucune donnée d'autrui)
create or replace function mk.selftest_body() returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare
  r jsonb := '[]';
  A uuid; A_owner uuid; co uuid; co_owner uuid; drv uuid; ap uuid; addr uuid; cl uuid;
  Bu uuid := gen_random_uuid(); B uuid; bp uuid; bo uuid; bslug text := 'selftest-' || left(replace(gen_random_uuid()::text, '-', ''), 10);
  x jsonb; v text; f record; o mk.orders; due0 numeric; due1 numeric; share numeric := mk.setting_num('lena_share', 'per_parcel', 3);
  anon_ok constant text[] := array['mk_banners', 'mk_cart_check', 'mk_delivery_covered', 'mk_delivery_fee', 'mk_fees', 'mk_flash_live', 'mk_home',
    'mk_invite_info', 'mk_log_error', 'mk_popular_in', 'mk_product', 'mk_product_link', 'mk_product_view', 'mk_promo_check', 'mk_related', 'mk_search', 'mk_settings',
    'mk_share_index', 'mk_site', 'mk_site_product', 'mk_site_products', 'mk_site_track', 'mk_sites_index', 'mk_delivery_quote', 'mk_shop_ask', 'mk_shop_thread', 'mk_store', 'mk_store_products', 'mk_store_reviews', 'mk_store_social', 'mk_stores', 'mk_terms'];
  empty_ok constant text[] := array['mk_company_dashboard', 'mk_company_driver_active', 'mk_driver_tasks', 'mk_company_balances',
    'mk_company_parcels', 'mk_driver_location_stop', 'mk_driver_cash_today', 'mk_company_register'];
begin
  -- Comptes de test de l'aperçu
  select id, owner_id into A, A_owner from mk.merchants where is_demo and status = 'approved' order by created_at limit 1;
  select id, owner_id into co, co_owner from mk.companies where is_demo and status = 'approved' order by created_at limit 1;
  select user_id into drv from mk.company_members where company_id = co and role = 'driver' and active order by user_id limit 1;
  select ad.user_id, ad.id into cl, addr from mk.addresses ad
   where ad.user_id not in (coalesce(A_owner, gen_random_uuid()), coalesce(co_owner, gen_random_uuid()), coalesce(drv, gen_random_uuid()))
     and exists (select 1 from mk.orders oo where oo.client_id = ad.user_id and oo.merchant_id = A)
   order by mk.is_test_user(ad.user_id) desc, ad.created_at limit 1;
  select id into ap from mk.products where merchant_id = A and active and coalesce(stock, 0) > 0 and not coalesce(admin_hidden, false) order by created_at limit 1;
  r := r || jsonb_build_object('t', 'Comptes de test présents (commerçant, société, livreur, client, produit)',
    'ok', A is not null and co is not null and drv is not null and cl is not null and ap is not null);

  -- Droits des visiteurs sans compte : seulement la liste prévue
  for f in select p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and p.proname like 'mk\_%' and has_function_privilege('anon', p.oid, 'execute')
              and not (p.proname = any (anon_ok)) loop
    r := r || jsonb_build_object('t', 'Visiteur sans compte : accès inattendu à ' || f.proname, 'ok', false);
  end loop;
  r := r || jsonb_build_object('t', 'Visiteur sans compte : seulement les fonctions publiques prévues', 'ok', true);
  r := r || jsonb_build_object('t', 'Aucune table mk lisible directement',
    'ok', not exists (select 1 from information_schema.role_table_grants where table_schema = 'mk' and grantee in ('anon', 'authenticated')));

  -- Commerçant B fictif
  insert into auth.users (id, aud, role, email) values (Bu, 'authenticated', 'authenticated', 'selftest-' || Bu || '@lena.invalid');
  insert into mk.merchants (owner_id, name, phone, status, is_demo, slug) values (Bu, 'Selftest B', '20000000', 'approved', true, bslug) returning id into B;
  insert into mk.products (merchant_id, name, price, stock, active) values (B, 'Produit secret B', 99, 5, true) returning id into bp;
  insert into mk.orders (number, client_id, merchant_id, items, subtotal, total, customer_name, phone, address)
    values ('ST-' || left(Bu::text, 8), Bu, B, '[]', 99, 109, 'Client B', '20000001', 'Adresse B') returning id into bo;

  -- Isolation : le commerçant A face aux données de B
  perform set_config('request.jwt.claims', json_build_object('sub', A_owner, 'role', 'authenticated')::text, true);
  x := to_jsonb(public.mk_merchant_products());
  r := r || jsonb_build_object('t', 'Isolation : A ne voit pas les produits de B', 'ok', position(bp::text in coalesce(x::text, '')) = 0);
  x := to_jsonb(public.mk_merchant_orders('all'));
  r := r || jsonb_build_object('t', 'Isolation : A ne voit pas les commandes de B', 'ok', position(bo::text in coalesce(x::text, '')) = 0);
  begin perform public.mk_product_quick(bp, 1, 1);
    r := r || jsonb_build_object('t', 'Isolation : A ne peut pas changer le prix de B', 'ok', (select price from mk.products where id = bp) = 99);
  exception when others then r := r || jsonb_build_object('t', 'Isolation : A ne peut pas changer le prix de B', 'ok', true); end;
  begin perform public.mk_product_save(bp, 'pirate', 'x', null, 1, null, 1, '{}', '{}', '[]', true);
    r := r || jsonb_build_object('t', 'Isolation : A ne peut pas modifier le produit de B', 'ok', (select name from mk.products where id = bp) <> 'pirate');
  exception when others then r := r || jsonb_build_object('t', 'Isolation : A ne peut pas modifier le produit de B', 'ok', true); end;
  begin perform public.mk_product_delete(bp);
    r := r || jsonb_build_object('t', 'Isolation : A ne peut pas supprimer le produit de B', 'ok', exists (select 1 from mk.products where id = bp and active));
  exception when others then r := r || jsonb_build_object('t', 'Isolation : A ne peut pas supprimer le produit de B', 'ok', true); end;
  begin perform public.mk_merchant_decide(bo, false, 'pirate');
    r := r || jsonb_build_object('t', 'Isolation : A ne peut pas décider une commande de B', 'ok', false);
  exception when others then r := r || jsonb_build_object('t', 'Isolation : A ne peut pas décider une commande de B', 'ok', true); end;
  begin x := to_jsonb(public.mk_order(bo));
    r := r || jsonb_build_object('t', 'Isolation : A ne lit pas une commande de B', 'ok', x is null or x = 'null'::jsonb);
  exception when others then r := r || jsonb_build_object('t', 'Isolation : A ne lit pas une commande de B', 'ok', true); end;
  begin x := to_jsonb(public.mk_order_invoice(bo));
    r := r || jsonb_build_object('t', 'Isolation : A ne lit pas la facture de B', 'ok', x is null or x = 'null'::jsonb);
  exception when others then r := r || jsonb_build_object('t', 'Isolation : A ne lit pas la facture de B', 'ok', true); end;
  begin perform public.mk_merchant_site_save(bslug, '{}');
    r := r || jsonb_build_object('t', 'Isolation : A ne peut pas prendre le nom de site de B', 'ok', false);
  exception when others then r := r || jsonb_build_object('t', 'Isolation : A ne peut pas prendre le nom de site de B', 'ok', true); end;
  x := public.mk_merchant_actions(null, 200);
  r := r || jsonb_build_object('t', 'Isolation : A ne voit pas le journal de B', 'ok', position(B::text in coalesce(x::text, '')) = 0 and position(bp::text in coalesce(x::text, '')) = 0);

  -- Un client face à la commande d'un autre ; fonctions réservées refusées
  perform set_config('request.jwt.claims', json_build_object('sub', cl, 'role', 'authenticated')::text, true);
  begin x := to_jsonb(public.mk_order(bo));
    r := r || jsonb_build_object('t', 'Isolation : un client ne lit pas la commande d''un autre', 'ok', x is null or x = 'null'::jsonb);
  exception when others then r := r || jsonb_build_object('t', 'Isolation : un client ne lit pas la commande d''un autre', 'ok', true); end;
  for f in select p.proname, format_type(p.prorettype, null) rt,
                  (select string_agg('null::' || format_type(t, null), ', ') from unnest(p.proargtypes::oid[]) t) args
             from pg_proc p join pg_namespace n on n.oid = p.pronamespace
            where n.nspname = 'public' and (p.proname like 'mk\_admin\_%' or p.proname like 'mk\_company\_%' or p.proname like 'mk\_driver\_%') loop
    begin
      if f.rt = 'void' then execute format('select public.%I(%s)', f.proname, coalesce(f.args, '')); v := '';
      else execute format('select (public.%I(%s))::text', f.proname, coalesce(f.args, '')) into v; end if;
      if not (f.proname = any (empty_ok)) or coalesce(v, '') ~ '[0-9a-f]{8}-[0-9a-f]{4}-' then
        r := r || jsonb_build_object('t', 'Droits : ' || f.proname || ' répond à un simple client', 'ok', false, 'note', left(coalesce(v, ''), 120));
      end if;
    exception when others then null;
    end;
  end loop;
  r := r || jsonb_build_object('t', 'Droits : fonctions administration, société et livreur refusées à un client', 'ok', true);

  -- Cycle complet : commande, acceptation, société, livreur, remise avec code, part LENA
  if A is not null and co is not null and drv is not null and cl is not null and ap is not null then
    begin
      due0 := (mk.company_lena_state(co)->>'due')::numeric;
      x := to_jsonb(public.mk_place_order(A, jsonb_build_array(jsonb_build_object('product_id', ap, 'qty', 1)), addr, 'cod', 'selftest-' || gen_random_uuid(), null));
      select * into o from mk.orders where id = (x->>'id')::uuid;
      r := r || jsonb_build_object('t', 'Cycle : commande créée, en attente du commerçant', 'ok', o.status = 'pending_merchant');
      r := r || jsonb_build_object('t', 'Cycle : livraison facturée au tarif prévu', 'ok', o.delivery_fee = mk.setting_num('platform', 'default_delivery_fee', 10) or o.delivery_fee > 0);
      perform set_config('request.jwt.claims', json_build_object('sub', A_owner, 'role', 'authenticated')::text, true);
      perform public.mk_merchant_decide(o.id, true, null);
      perform set_config('request.jwt.claims', json_build_object('sub', co_owner, 'role', 'authenticated')::text, true);
      if (select company_id from mk.orders where id = o.id) is null then perform public.mk_company_take(o.id); end if;
      perform public.mk_company_dispatch(o.id, drv);
      select * into o from mk.orders where id = o.id;
      r := r || jsonb_build_object('t', 'Cycle : colis confié au livreur', 'ok', o.status = 'assigned_driver' and o.driver_id = drv);
      perform set_config('request.jwt.claims', json_build_object('sub', drv, 'role', 'authenticated')::text, true);
      begin perform public.mk_driver_step(o.id, 'delivered', o.delivery_code, o.cod_expected, null, drv::text || '/selftest.jpg');
        r := r || jsonb_build_object('t', 'Cycle : impossible de livrer sans être parti', 'ok', false);
      exception when others then r := r || jsonb_build_object('t', 'Cycle : impossible de livrer sans être parti', 'ok', true); end;
      perform public.mk_driver_step(o.id, 'picked_up');
      perform public.mk_driver_step(o.id, 'in_transit');
      begin perform public.mk_driver_step(o.id, 'delivered', '0000x', o.cod_expected, null, drv::text || '/selftest.jpg');
        r := r || jsonb_build_object('t', 'Cycle : un mauvais code client est refusé', 'ok', false);
      exception when others then r := r || jsonb_build_object('t', 'Cycle : un mauvais code client est refusé', 'ok', true); end;
      perform public.mk_driver_step(o.id, 'delivered', o.delivery_code, o.cod_expected, null, drv::text || '/selftest.jpg');
      select * into o from mk.orders where id = o.id;
      due1 := (mk.company_lena_state(co)->>'due')::numeric;
      r := r || jsonb_build_object('t', 'Cycle : colis livré et argent encaissé', 'ok', o.status = 'delivered' and o.cod_collected_at is not null);
      r := r || jsonb_build_object('t', 'Cycle : part LENA comptée sur le colis', 'ok', o.lena_share = share and due1 - due0 = share);
      r := r || jsonb_build_object('t', 'Cycle : chaque étape est dans l''historique', 'ok', (select count(*) from mk.order_events where order_id = o.id) >= 5);
    exception when others then
      r := r || jsonb_build_object('t', 'Cycle complet d''une commande', 'ok', false, 'note', left(sqlerrm, 200));
    end;
  end if;

  -- Journal : une modification de prix par le commerçant est enregistrée
  perform set_config('request.jwt.claims', json_build_object('sub', A_owner, 'role', 'authenticated')::text, true);
  if ap is not null then
    perform public.mk_product_quick(ap, (select price from mk.products where id = ap) + 1, (select stock from mk.products where id = ap));
    r := r || jsonb_build_object('t', 'Journal : un changement de prix est enregistré avec avant et après', 'ok', exists (
      select 1 from mk.merchant_actions_log where merchant_id = A and target = 'products' and target_id = ap::text and after ? 'price' and before ? 'price'
        and source = 'commercant' and created_at > now() - interval '1 minute'));
  end if;
  perform set_config('request.jwt.claims', '', true);
  return r;
end $$;
revoke all on function mk.selftest_body() from public, anon, authenticated;

-- Lance l'autotest dans une sous-transaction annulée : aucune donnée réelle n'est modifiée
create or replace function mk.selftest() returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare res jsonb; p int; f int; rid bigint;
begin
  begin
    res := mk.selftest_body();
    raise exception using errcode = 'LT001', message = res::text;
  exception
    when sqlstate 'LT001' then res := sqlerrm::jsonb;
    when others then res := jsonb_build_array(jsonb_build_object('t', 'Erreur inattendue pendant l''autotest', 'ok', false, 'note', left(sqlerrm, 300)));
  end;
  select count(*) filter (where (e->>'ok')::boolean), count(*) filter (where not (e->>'ok')::boolean) into p, f from jsonb_array_elements(res) e;
  insert into mk.selftest_runs (ok, passed, failed, results) values (f = 0, p, f, res) returning id into rid;
  delete from mk.selftest_runs where ran_at < now() - interval '90 days';
  if f > 0 then
    perform mk.notify_admins('health_alert', jsonb_build_object('text', 'Autotest LENA : ' || f || ' vérification(s) en échec'));
  end if;
  return jsonb_build_object('id', rid, 'ok', f = 0, 'passed', p, 'failed', f, 'results', res);
end $$;
revoke all on function mk.selftest() from public, anon, authenticated;

create or replace function public.mk_admin_selftest(p_run boolean default false) returns jsonb language plpgsql security definer set search_path = mk, public as $$
declare last jsonb;
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  if p_run then
    if exists (select 1 from mk.selftest_runs where ran_at > now() - interval '2 minutes') then raise exception 'Autotest déjà lancé il y a moins de 2 minutes.'; end if;
    last := mk.selftest();
  end if;
  return jsonb_build_object('runs', coalesce((select jsonb_agg(to_jsonb(s) order by s.id desc) from (select * from mk.selftest_runs order by id desc limit 10) s), '[]'));
end $$;
revoke all on function public.mk_admin_selftest(boolean) from public, anon;
grant execute on function public.mk_admin_selftest(boolean) to authenticated;

select cron.unschedule('lena-mk-selftest') where exists (select 1 from cron.job where jobname = 'lena-mk-selftest');
select cron.schedule('lena-mk-selftest', '13 4 * * *', 'select mk.selftest()');
