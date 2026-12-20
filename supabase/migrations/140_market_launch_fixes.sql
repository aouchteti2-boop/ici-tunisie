-- LENA (nouvelle app) : corrections avant lancement.
-- Données de démo isolées, limites anti-fraude, boutique fermée (vacances), préférences de notifications,
-- suppression du compte, journal des erreurs de l'app, recherche tolérante, nettoyage, alertes réglables,
-- accès équipe en lecture, code de sécurité (2 étapes) pour l'admin, stats commerçant.

-- ------------------------------------------------------------------ 1. Démo isolée des vrais clients
alter table mk.merchants add column if not exists is_demo boolean not null default false;
alter table mk.companies add column if not exists is_demo boolean not null default false;

create or replace function mk.is_test_user(p uuid) returns boolean language sql stable security definer set search_path = public as $$
  select p is not null and exists (select 1 from auth.users where id = p and email like 'test.%@lena.tn')
$$;
create or replace function mk.viewer_is_test() returns boolean language sql stable security definer set search_path = public as $$
  select mk.is_test_user(auth.uid())
$$;

update mk.merchants set is_demo = true where mk.is_test_user(owner_id) and not is_demo;
update mk.companies set is_demo = true where mk.is_test_user(owner_id) and not is_demo;

create or replace function mk.trg_mark_demo() returns trigger language plpgsql security definer set search_path = mk, public as $$
begin
  new.is_demo := mk.is_test_user(new.owner_id);
  return new;
end $$;
drop trigger if exists mk_merchants_demo on mk.merchants;
create trigger mk_merchants_demo before insert on mk.merchants for each row execute function mk.trg_mark_demo();
drop trigger if exists mk_companies_demo on mk.companies;
create trigger mk_companies_demo before insert on mk.companies for each row execute function mk.trg_mark_demo();

-- Boutique fermée temporairement (vacances, inventaire…)
alter table mk.merchants add column if not exists closed_until date;
alter table mk.merchants add column if not exists closed_note text;

-- Une boutique de démo n'est visible que par les comptes de test
create or replace function mk.merchant_public(m mk.merchants) returns boolean language sql stable set search_path = mk, public as $$
  select m.status = 'approved'
     and (not coalesce(((select value from mk.settings where key = 'platform')->>'require_subscription')::boolean, false)
          or coalesce(m.subscribed_until >= current_date, false))
     and (not m.is_demo or mk.viewer_is_test())
$$;

create or replace function mk.merchant_card(m mk.merchants) returns jsonb language sql stable security definer set search_path = mk, public as $$
  select jsonb_build_object('id', m.id, 'name', m.name, 'description', m.description, 'governorate', m.governorate,
    'logo', m.logo_path, 'cover', m.cover_path, 'verified', m.verification = 'approved', 'rating', m.rating,
    'ratings_count', m.ratings_count, 'socials', m.socials, 'policies', m.policies, 'phone', m.phone,
    'delivered', m.delivered_count, 'success', m.success_rate,
    'closed_until', case when m.closed_until >= current_date then m.closed_until end, 'closed_note', case when m.closed_until >= current_date then m.closed_note end,
    'products', (select count(*) from mk.products p where p.merchant_id = m.id and p.active))
$$;

-- Les sociétés de démo ne reçoivent que les colis des boutiques de démo (et inversement)
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('mk.covered(text)'::regprocedure);
  n := replace(d, 'where c.status = ''approved''', 'where c.status = ''approved'' and (not c.is_demo or mk.viewer_is_test())');
  if n = d then raise exception 'covered: motif introuvable'; end if;
  execute n;

  d := pg_get_functiondef('public.mk_companies_for(uuid)'::regprocedure);
  n := replace(d, 'from mk.companies c where c.status = ''approved''',
    'from mk.companies c where c.status = ''approved'' and c.is_demo = coalesce((select is_demo from mk.merchants where id = o.merchant_id), false)');
  if n = d then raise exception 'companies_for: motif introuvable'; end if;
  execute n;

  d := pg_get_functiondef('public.mk_assign_company(uuid, uuid)'::regprocedure);
  n := replace(d, 'where id = p_company and status = ''approved''',
    'where id = p_company and status = ''approved'' and is_demo = coalesce((select is_demo from mk.merchants where id = o.merchant_id), false)');
  if n = d then raise exception 'assign_company: motif introuvable'; end if;
  execute n;
end $$;

-- ------------------------------------------------------------------ 2. Limites anti-fraude + boutique fermée
insert into mk.settings (key, value) values ('protection', '{}'::jsonb) on conflict (key) do nothing;
update mk.settings set value = jsonb_build_object('max_orders_per_day', 8, 'new_shop_open_max', 15) || value where key = 'protection';

create or replace function mk.trg_order_guard() returns trigger language plpgsql security definer set search_path = mk, public as $$
declare pr jsonb := coalesce((select value from mk.settings where key = 'protection'), '{}'); m mk.merchants; n int;
        lim int := coalesce((pr->>'max_orders_per_day')::int, 8); cap int := coalesce((pr->>'new_shop_open_max')::int, 15);
begin
  select * into m from mk.merchants where id = new.merchant_id;
  if mk.is_test_user(new.client_id) and not coalesce(m.is_demo, false) then raise exception 'Compte de test seulement.'; end if;
  if m.closed_until is not null and m.closed_until >= current_date then
    raise exception 'Cette boutique est fermée jusqu''au %.', to_char(m.closed_until, 'DD/MM/YYYY');
  end if;
  if lim > 0 and new.phone8 is not null and not coalesce(m.is_demo, false) then
    select count(*) into n from mk.orders where phone8 = new.phone8 and created_at > now() - interval '24 hours';
    if n >= lim then raise exception 'Trop de commandes aujourd''hui avec ce numéro. Réessayez demain ou contactez LENA.'; end if;
  end if;
  if cap > 0 and coalesce(m.delivered_count, 0) < 5 and not coalesce(m.is_demo, false) then
    select count(*) into n from mk.orders where merchant_id = m.id
       and status in ('pending_merchant', 'accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery');
    if n >= cap then raise exception 'Cette boutique est nouvelle et a déjà beaucoup de commandes en cours. Réessayez un peu plus tard.'; end if;
  end if;
  return new;
end $$;
drop trigger if exists mk_orders_guard on mk.orders;
create trigger mk_orders_guard before insert on mk.orders for each row execute function mk.trg_order_guard();

create or replace function public.mk_merchant_vacation(p_until date, p_note text) returns void language plpgsql security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant();
begin
  if mid is null then raise exception 'Inscrivez d''abord votre boutique.'; end if;
  if p_until is not null and (p_until < current_date or p_until > current_date + 90) then raise exception 'Valeur invalide.'; end if;
  update mk.merchants set closed_until = p_until, closed_note = case when p_until is null then null else left(btrim(coalesce(p_note, '')), 200) end where id = mid;
end $$;

-- ------------------------------------------------------------------ 3. Préférences de notifications
alter table mk.accounts add column if not exists notif_promo boolean not null default true;
alter table mk.accounts add column if not exists deleted_at timestamptz;

create or replace function mk.notify(p_user uuid, p_kind text, p_data jsonb) returns void language plpgsql security definer set search_path = public as $$
begin
  if p_user is null then return; end if;
  if p_kind in ('flash_new', 'new_product', 'announcement')
     and exists (select 1 from mk.accounts where user_id = p_user and (not notif_promo or deleted_at is not null)) then
    return;
  end if;
  perform public.notify(p_user, 'mk_' || p_kind, p_data);
exception when others then null;
end $$;

create or replace function public.mk_save_prefs(p_promo boolean) returns void language plpgsql security definer set search_path = mk, public as $$
begin
  if auth.uid() is null then raise exception 'Connectez-vous.'; end if;
  insert into mk.accounts (user_id, notif_promo) values (auth.uid(), coalesce(p_promo, true))
  on conflict (user_id) do update set notif_promo = coalesce(p_promo, true), updated_at = now();
end $$;

-- ------------------------------------------------------------------ 4. Supprimer mes données LENA (le compte de connexion est partagé avec Lena)
create or replace function public.mk_delete_my_account() returns void language plpgsql security definer set search_path = mk, public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Connectez-vous.'; end if;
  if exists (select 1 from mk.orders where client_id = uid
              and status in ('pending_merchant', 'accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery')) then
    raise exception 'Terminez ou annulez d''abord vos commandes en cours.';
  end if;
  if exists (select 1 from mk.merchants where owner_id = uid) or exists (select 1 from mk.company_members where user_id = uid and active) then
    raise exception 'Fermez d''abord votre boutique ou votre société (contactez LENA).';
  end if;
  delete from mk.addresses where user_id = uid;
  delete from mk.phone_claims where user_id = uid;
  update mk.accounts set full_name = 'Compte supprimé', phone = null, phone8 = null, phone_verified_at = null, phone_checked_at = null,
         notif_promo = false, deleted_at = now(), updated_at = now() where user_id = uid;
  insert into mk.admin_log (admin_id, action, target, target_id, note) values (null, 'account_deleted', 'account', uid::text, 'demande du client');
end $$;

-- ------------------------------------------------------------------ 5. Erreurs de l'application (sans service payant)
create table if not exists mk.client_errors (
  id bigserial primary key,
  user_id uuid,
  at timestamptz not null default now(),
  message text not null,
  stack text,
  build text,
  page text
);
create index if not exists mk_client_errors_at on mk.client_errors (at desc);
alter table mk.client_errors enable row level security;

create or replace function public.mk_log_error(p_message text, p_stack text, p_build text, p_page text) returns void language plpgsql security definer set search_path = mk, public as $$
declare n int;
begin
  if char_length(btrim(coalesce(p_message, ''))) < 2 then return; end if;
  select count(*) into n from mk.client_errors where at > now() - interval '1 hour'
     and (user_id = auth.uid() or (auth.uid() is null and user_id is null));
  if n >= (case when auth.uid() is null then 200 else 30 end) then return; end if;
  insert into mk.client_errors (user_id, message, stack, build, page)
  values (auth.uid(), left(p_message, 500), left(p_stack, 2000), left(p_build, 60), left(p_page, 120));
end $$;

create or replace function public.mk_admin_errors() returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
begin
  if not mk.is_admin() then raise exception 'Réservé à l''administration.'; end if;
  return (select coalesce(jsonb_agg(x order by x->>'last' desc), '[]') from (
    select jsonb_build_object('message', message, 'count', count(*), 'users', count(distinct user_id), 'last', max(at),
           'build', (array_agg(build order by at desc))[1], 'page', (array_agg(page order by at desc))[1],
           'stack', (array_agg(stack order by at desc))[1]) x
      from mk.client_errors where at > now() - interval '7 days' group by message order by max(at) desc limit 100) z);
end $$;

-- ------------------------------------------------------------------ 6. Alertes réglables + nettoyage
insert into mk.settings (key, value) values ('health', '{"no_orders_hours": 48, "errors_per_hour": 20, "stuck_hours": 48, "company_hours": 12, "cash_limit": 1500}')
on conflict (key) do nothing;

create or replace function mk.health_check() returns int language plpgsql security definer set search_path = mk, public as $$
declare h jsonb := coalesce((select value from mk.settings where key = 'health'), '{}'); problems text[] := '{}'; x int;
        no_orders int := coalesce((h->>'no_orders_hours')::int, 48); err int := coalesce((h->>'errors_per_hour')::int, 20);
        stuck int := coalesce((h->>'stuck_hours')::int, 48); comp int := coalesce((h->>'company_hours')::int, 12);
        cash numeric := coalesce((h->>'cash_limit')::numeric, 1500);
begin
  begin
    select count(*) into x from cron.job_run_details d join cron.job j on j.jobid = d.jobid
     where j.jobname like 'lena-mk-%' and d.status = 'failed' and d.start_time > now() - interval '1 hour';
    if x > 0 then problems := problems || format('%s tâche(s) planifiée(s) en échec', x); end if;
  exception when others then null;
  end;
  if stuck > 0 then
    select count(*) into x from mk.orders where status = 'awaiting_assignment' and updated_at < now() - make_interval(hours => stuck);
    if x >= 3 then problems := problems || format('%s colis sans société depuis %s h', x, stuck); end if;
    select count(*) into x from mk.orders where status = 'pending_merchant' and created_at < now() - make_interval(hours => stuck);
    if x >= 3 then problems := problems || format('%s commandes non confirmées depuis %s h', x, stuck); end if;
  end if;
  if comp > 0 then
    select count(*) into x from mk.orders where status = 'assigned_company' and updated_at < now() - make_interval(hours => comp);
    if x > 0 then problems := problems || format('%s colis non pris par la société depuis %s h', x, comp); end if;
  end if;
  if no_orders > 0 and (select count(*) from mk.orders where created_at > now() - interval '7 days') >= 20
     and not exists (select 1 from mk.orders where created_at > now() - make_interval(hours => no_orders)) then
    problems := problems || format('Aucune commande depuis %s h (vérifiez l''application)', no_orders);
  end if;
  if err > 0 then
    select count(*) into x from mk.client_errors where at > now() - interval '1 hour';
    if x >= err then problems := problems || format('%s erreurs dans l''application en 1 h', x); end if;
  end if;
  begin
    select count(*) into x from mk.driver_cash where confirmed_at is null and coalesce(amount, expected, 0) > 0 and day < current_date - 1;
    if x > 0 then problems := problems || format('%s caisse(s) de livreur non remise(s) depuis plus de 24 h', x); end if;
  exception when others then null;
  end;
  if cash > 0 then
    select count(*) into x from (select driver_id from mk.orders where status = 'delivered' and updated_at::date = current_date and driver_id is not null
                                  group by driver_id having sum(coalesce(cod_expected, total)) > cash) z;
    if x > 0 then problems := problems || format('%s livreur(s) avec plus de %s DT en poche aujourd''hui', x, cash); end if;
  end if;
  if array_length(problems, 1) > 0
     and not exists (select 1 from mk.admin_log where action = 'health_alert' and at > now() - interval '6 hours') then
    perform mk.notify_admins('health_alert', jsonb_build_object('text', array_to_string(problems, ' · ')));
    insert into mk.admin_log (admin_id, action, target, note) values (null, 'health_alert', 'platform', array_to_string(problems, ' · '));
  end if;
  return coalesce(array_length(problems, 1), 0);
end $$;

create or replace function mk.cleanup() returns void language plpgsql security definer set search_path = mk, public as $$
begin
  delete from mk.phone_claims where expires_at < now() - interval '1 day';
  delete from mk.client_errors where at < now() - interval '30 days';
  delete from mk.driver_locations where at < now() - interval '2 days';
end $$;
revoke all on function mk.cleanup() from public, anon, authenticated;

-- Sauvegarde : on ne copie pas les tables de passage (erreurs, positions)
create or replace function mk.daily_backup() returns int language plpgsql security definer set search_path = mk, public as $$
declare t text; d text := to_char(now(), 'dy'); n int := 0;
begin
  for t in select tablename from pg_tables where schemaname = 'mk' and tablename not in ('client_errors', 'driver_locations', 'phone_claims') loop
    execute format('drop table if exists mk_backup.%I', t || '_' || d);
    execute format('create table mk_backup.%I as table mk.%I', t || '_' || d, t);
    n := n + 1;
  end loop;
  insert into mk.admin_log (admin_id, action, target, target_id, note) values (null, 'backup', 'mk', d, n || ' tables');
  return n;
end $$;

do $$ begin
  perform cron.unschedule('lena-mk-cleanup') where exists (select 1 from cron.job where jobname = 'lena-mk-cleanup');
  perform cron.schedule('lena-mk-cleanup', '29 3 * * *', 'select mk.cleanup()');
end $$;

-- ------------------------------------------------------------------ 7. Recherche tolérante (accents, arabe, fautes)
create extension if not exists pg_trgm with schema extensions;

create or replace function mk.norm(p text) returns text language sql immutable set search_path = mk, public, extensions as $$
  select btrim(regexp_replace(
    translate(lower(coalesce(p, '')),
      'àâäáãåçéèêëíìîïñóòôöõúùûüýÿœأإآٱةىؤئ',
      'aaaaaaceeeeiiiinooooouuuuyyoااااهيوي'),
    '[ًٌٍَُِّْـ''’".,;:!?()\-_/]+', ' ', 'g'))
$$;

create or replace function public.mk_search(p_q text default null, p_category integer default null, p_merchant uuid default null, p_limit integer default 40)
returns jsonb language plpgsql stable security definer set search_path = mk, public, extensions as $$
declare q text := mk.norm(p_q); w text[];
begin
  w := case when q = '' then '{}'::text[] else regexp_split_to_array(regexp_replace(q, '\s+', ' ', 'g'), ' ') end;
  return (select coalesce(jsonb_agg(mk.product_card(z.prod, m) order by z.rank desc, z.sold desc, z.created_at desc), '[]') from (
    select p as prod, p.sold, p.created_at, p.merchant_id, case when q = '' then 0
                     when mk.norm(p.name) like '%' || q || '%' then 3
                     when (select bool_and(mk.norm(p.name || ' ' || coalesce(p.description, '') || ' ' || m2.name) like '%' || x || '%') from unnest(w) x) then 2
                     else 1 end as rank
      from mk.products p join mk.merchants m2 on m2.id = p.merchant_id
     where p.active and mk.merchant_public(m2)
       and (p_category is null or p.category_id = p_category)
       and (p_merchant is null or p.merchant_id = p_merchant)
       and (q = ''
            or (select bool_and(mk.norm(p.name || ' ' || coalesce(p.description, '') || ' ' || m2.name) like '%' || x || '%') from unnest(w) x)
            or extensions.word_similarity(q, mk.norm(p.name)) >= 0.45)
     order by rank desc, p.sold desc, p.created_at desc limit least(coalesce(p_limit, 40), 100)) z
  join mk.merchants m on m.id = z.merchant_id);
end $$;

-- ------------------------------------------------------------------ 8. Code de sécurité (2 étapes) pour les admins qui l'ont activé
create or replace function mk.aal_ok() returns boolean language sql stable security definer set search_path = public as $$
  select not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified')
      or coalesce(auth.jwt()->>'aal', '') = 'aal2'
$$;

create or replace function mk.is_admin() returns boolean language sql stable security definer set search_path = public as $$
  select public.admin_role_any() is not null and mk.aal_ok()
$$;

create or replace function mk.staff_can(p_area text) returns boolean language sql stable security definer set search_path = mk, public as $$
  select mk.is_admin() or (mk.aal_ok() and exists (select 1 from mk.staff s where s.user_id = auth.uid() and (p_area = 'any' or p_area = any(s.areas))))
$$;

create or replace function public.mk_my_staff() returns text[] language sql stable security definer set search_path = mk, public as $$
  select case when mk.is_admin() then array['admin', 'support', 'orders', 'moderation']
              when not mk.aal_ok() then '{}'::text[]
              else coalesce((select areas from mk.staff where user_id = auth.uid()), '{}') end
$$;

-- mk_me : l'app sait qu'il faut demander le code
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mk_me()'::regprocedure);
  n := replace(d, '''staff'', public.mk_my_staff())',
    '''staff'', public.mk_my_staff(), ''admin_needs_code'', (not mk.aal_ok()) and (public.admin_role_any() is not null or exists (select 1 from mk.staff where user_id = auth.uid())))');
  if n = d then raise exception 'mk_me: motif introuvable'; end if;
  execute n;
end $$;

-- ------------------------------------------------------------------ 9. L'équipe peut ouvrir les commandes / la fiabilité / bloquer (support)
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.mk_order(uuid)'::regprocedure);
  n := replace(d, 'when mk.is_admin() then ''admin''', 'when mk.staff_can(''any'') then ''admin''');
  if n = d then raise exception 'mk_order: motif introuvable'; end if;
  execute n;

  d := pg_get_functiondef('public.mk_admin_customer_block(uuid, boolean, text)'::regprocedure);
  n := replace(d, 'if not mk.is_admin() then', 'if not mk.staff_can(''support'') then');
  if n = d then raise exception 'customer_block: motif introuvable'; end if;
  execute n;

  for d in select pg_get_functiondef(p.oid) from pg_proc p join pg_namespace s on s.oid = p.pronamespace
            where s.nspname = 'public' and p.proname = 'mk_client_reliability' loop
    execute replace(d, 'mk.is_admin()', 'mk.staff_can(''any'')');
  end loop;
end $$;

-- ------------------------------------------------------------------ 10. Stats commerçant
create or replace function public.mk_merchant_health(p_days int default 30) returns jsonb language plpgsql stable security definer set search_path = mk, public as $$
declare mid uuid := mk.my_merchant(); since timestamptz := now() - make_interval(days => greatest(1, least(coalesce(p_days, 30), 365)));
begin
  if mid is null then raise exception 'Inscrivez d''abord votre boutique.'; end if;
  return jsonb_build_object(
    'top', (select coalesce(jsonb_agg(jsonb_build_object('name', name, 'qty', qty, 'revenue', revenue) order by qty desc), '[]') from (
             select it->>'name' as name, sum((it->>'qty')::int) as qty, sum((it->>'total')::numeric) as revenue
               from mk.orders o, jsonb_array_elements(o.items) it
              where o.merchant_id = mid and o.created_at > since and o.status not in ('cancelled', 'rejected')
              group by 1 order by 2 desc limit 5) z),
    'orders', (select count(*) from mk.orders where merchant_id = mid and created_at > since),
    'rejected', (select count(*) from mk.orders where merchant_id = mid and created_at > since and status = 'rejected'),
    'refused', (select count(*) from mk.orders where merchant_id = mid and created_at > since and status in ('refused', 'failed', 'returned', 'returning')),
    'delivered', (select count(*) from mk.orders where merchant_id = mid and created_at > since and status = 'delivered'),
    'revenue', (select coalesce(sum(subtotal - coalesce(discount, 0)), 0) from mk.orders where merchant_id = mid and created_at > since and status = 'delivered'),
    'accept_minutes', (select round(avg(extract(epoch from e.created_at - o.created_at) / 60)) from mk.orders o
                        join lateral (select created_at from mk.order_events where order_id = o.id and status = 'accepted' order by id limit 1) e on true
                       where o.merchant_id = mid and o.created_at > since),
    'out_of_stock', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name)), '[]') from mk.products where merchant_id = mid and active and stock <= 0));
end $$;

-- ------------------------------------------------------------------ 11. Petits réglages de sécurité
alter function mk.trg_products_variant_stock() set search_path = mk, public;
alter function mk.trg_products_admin_hidden() set search_path = mk, public;

do $$ declare f text; begin
  foreach f in array array['public.mk_merchant_vacation(date, text)', 'public.mk_save_prefs(boolean)', 'public.mk_delete_my_account()',
    'public.mk_admin_errors()', 'public.mk_merchant_health(int)', 'public.mk_my_staff()'] loop
    execute format('revoke all on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke all on function public.mk_log_error(text, text, text, text) from public;
grant execute on function public.mk_log_error(text, text, text, text) to anon, authenticated;
grant execute on function public.mk_search(text, int, uuid, int) to anon, authenticated;
revoke all on function mk.trg_order_guard() from public, anon, authenticated;
revoke all on function mk.trg_mark_demo() from public, anon, authenticated;

