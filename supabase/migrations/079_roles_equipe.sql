-- 079 : 1) L'admin peut changer un compte client ↔ livreur ↔ professionnel (avec re-validation).
--       2) Équipe d'une boutique : propriétaire + gérants + caissiers, chacun avec SON compte.
--
-- Équipe : le membre se connecte avec son propre compte puis « entre » dans la boutique.
-- L'app envoie l'en-tête x-acting-shop ; avant chaque requête, houmti_pre_request() vérifie
-- qu'il fait partie de l'équipe, applique les droits de son rôle, puis fait agir la requête
-- au nom de la boutique (auth.uid() = la boutique). Toutes les écritures sont journalisées.
--   gérant  (manager) : tout sauf l'équipe, l'abonnement et la suppression de la boutique
--   caissier (cashier): lecture + commandes, réservations, messages, disponibilité, kridi,
--                       factures, livraisons, caisse des livreurs (pas de prix / produits / réglages)

-- ============================================================ 1) Changer le rôle d'un compte
create or replace function public.admin_set_user_role(p_user uuid, p_role text)
returns text language plpgsql security definer set search_path = public as $$
declare a uuid; old_role text; p profiles;
begin
  a := public.admin_begin('admins');
  if p_user = a then raise exception 'Vous ne pouvez pas changer votre propre rôle.'; end if;
  if p_role not in ('client', 'driver', 'professional', 'admin_main', 'admin_validation', 'admin_ops', 'admin_finance', 'support') then
    raise exception 'Rôle invalide.';
  end if;
  select * into p from profiles where id = p_user;
  old_role := p.role::text;
  if old_role is null then raise exception 'Utilisateur introuvable.'; end if;
  if old_role = p_role then return 'ok'; end if;
  if old_role = 'professional' and p_role not in ('client', 'driver') then
    raise exception 'Un compte professionnel ne peut pas devenir administrateur. Créez un compte séparé.';
  end if;
  if p_role = 'professional' and old_role not in ('client', 'driver') then
    raise exception 'Seul un client ou un livreur peut devenir professionnel.';
  end if;

  -- On quitte un rôle : la fiche est masquée mais gardée (historique, avis, courses…)
  if old_role = 'driver' then
    update driver_profiles set is_online = false,
           status = case when status = 'approved' then 'pending' else status end, updated_at = now()
     where user_id = p_user;
  elsif old_role = 'professional' then
    update professional_profiles set status = 'draft' where user_id = p_user and status <> 'draft';
  end if;

  update profiles set role = p_role::user_role where id = p_user;

  -- On entre dans un rôle : toujours à re-valider par l'équipe Houmti
  if p_role = 'driver' then
    insert into driver_profiles (user_id) values (p_user)
    on conflict (user_id) do update set is_online = false,
       status = case when driver_profiles.status = 'suspended' then 'suspended' else 'pending' end, updated_at = now();
  elsif p_role = 'professional' then
    insert into professional_profiles (user_id, manager_name, phone)
    values (p_user, nullif(btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), ''), p.phone)
    on conflict (user_id) do nothing;   -- l'ancien dossier revient en brouillon : il le renvoie à la validation
  end if;

  perform public.notify(p_user, 'role_changed', jsonb_build_object('from', old_role, 'to', p_role));
  perform public.admin_log(a, 'user_role', 'user', p_user::text, jsonb_build_object('from', old_role, 'to', p_role));
  return 'ok';
end $$;

-- ============================================================ 2) Équipe de la boutique
create table if not exists public.commerce_staff (
  id uuid primary key default gen_random_uuid(),
  commerce_id uuid not null references public.professional_profiles(user_id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null check (role in ('manager', 'cashier')),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (commerce_id, user_id),
  check (commerce_id <> user_id)
);
create index if not exists commerce_staff_user_idx on public.commerce_staff(user_id) where active;
alter table public.commerce_staff enable row level security;
drop policy if exists "équipe: lecture" on public.commerce_staff;
create policy "équipe: lecture" on public.commerce_staff for select to authenticated
  using (commerce_id = (select auth.uid()) or user_id = (select auth.uid()));

create table if not exists public.commerce_staff_log (
  id bigserial primary key,
  commerce_id uuid not null,
  user_id uuid not null,
  action text not null,
  at timestamptz not null default now()
);
create index if not exists commerce_staff_log_idx on public.commerce_staff_log(commerce_id, at desc);
alter table public.commerce_staff_log enable row level security;
revoke all on public.commerce_staff_log from anon, authenticated;

-- Vrai propriétaire (et pas un membre qui agit pour la boutique)
create or replace function public.staff_acting_user()
returns uuid language sql stable set search_path = public as $$
  select nullif(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'acting_user', '')::uuid
$$;

create or replace function public.commerce_staff_owner_check()
returns uuid language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not_authenticated'; end if;
  if public.staff_acting_user() is not null then
    raise exception 'Seul le propriétaire peut gérer l''équipe.';
  end if;
  if not exists (select 1 from professional_profiles where user_id = me) then
    raise exception 'Réservé aux comptes professionnels.';
  end if;
  return me;
end $$;

create or replace function public.commerce_staff_list()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := public.commerce_staff_owner_check();
begin
  return coalesce((select jsonb_agg(jsonb_build_object(
      'id', s.id, 'user_id', s.user_id, 'role', s.role, 'active', s.active, 'since', s.created_at,
      'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, '')), 'phone', p.phone,
      'last_action', (select max(at) from commerce_staff_log l where l.commerce_id = me and l.user_id = s.user_id))
      order by s.created_at)
    from commerce_staff s join profiles p on p.id = s.user_id where s.commerce_id = me), '[]'::jsonb);
end $$;

create or replace function public.commerce_staff_add(p_phone text, p_role text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare me uuid := public.commerce_staff_owner_check(); ph text; u profiles;
begin
  if p_role not in ('manager', 'cashier') then raise exception 'Rôle invalide.'; end if;
  ph := regexp_replace(coalesce(p_phone, ''), '[^0-9+]', '', 'g');
  if ph ~ '^[2-579][0-9]{7}$' then ph := '+216' || ph; end if;
  if ph ~ '^216[2-579][0-9]{7}$' then ph := '+' || ph; end if;
  if ph !~ '^\+216[2-579][0-9]{7}$' then raise exception 'Numéro de téléphone invalide.'; end if;
  select * into u from profiles where phone = ph and is_active limit 1;
  if u.id is null then
    raise exception 'Aucun compte Houmti avec ce numéro. La personne doit d''abord créer un compte client.';
  end if;
  if u.id = me then raise exception 'C''est votre propre compte.'; end if;
  if u.role::text not in ('client', 'driver') then
    raise exception 'Ce compte ne peut pas être ajouté (compte professionnel ou administrateur).';
  end if;
  if (select count(*) from commerce_staff where commerce_id = me and active) >= 15 then
    raise exception 'Maximum 15 personnes dans l''équipe.';
  end if;
  insert into commerce_staff (commerce_id, user_id, role) values (me, u.id, p_role)
  on conflict (commerce_id, user_id) do update set role = excluded.role, active = true;
  perform public.notify(u.id, 'staff_added', jsonb_build_object('owner_id', me, 'as_shop', me, 'role', p_role,
    'business', (select business_name from professional_profiles where user_id = me)));
  return jsonb_build_object('name', btrim(coalesce(u.first_name, '') || ' ' || coalesce(u.last_name, '')));
end $$;

create or replace function public.commerce_staff_set_role(p_id uuid, p_role text)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := public.commerce_staff_owner_check();
begin
  if p_role not in ('manager', 'cashier') then raise exception 'Rôle invalide.'; end if;
  update commerce_staff set role = p_role where id = p_id and commerce_id = me;
  if not found then raise exception 'Membre introuvable.'; end if;
end $$;

create or replace function public.commerce_staff_remove(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := public.commerce_staff_owner_check();
begin
  delete from commerce_staff where id = p_id and commerce_id = me;
  if not found then raise exception 'Membre introuvable.'; end if;
end $$;

create or replace function public.commerce_staff_activity(p_limit int default 100)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := public.commerce_staff_owner_check();
begin
  return coalesce((select jsonb_agg(x order by (x->>'at') desc) from (
    select jsonb_build_object('at', l.at, 'action', l.action,
             'name', btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, ''))) x
      from commerce_staff_log l join profiles p on p.id = l.user_id
     where l.commerce_id = me order by l.at desc limit least(greatest(p_limit, 1), 300)) t), '[]'::jsonb);
end $$;

-- Membre : les boutiques où je travaille
create or replace function public.my_shops()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('commerce_id', s.commerce_id, 'role', s.role,
           'name', coalesce(pp.business_name, btrim(coalesce(p.first_name, '') || ' ' || coalesce(p.last_name, ''))),
           'photo', pp.photo_path, 'kind', pp.account_kind) order by pp.business_name), '[]'::jsonb)
    from commerce_staff s
    join professional_profiles pp on pp.user_id = s.commerce_id
    join profiles p on p.id = s.commerce_id
   where s.user_id = coalesce(public.staff_acting_user(), auth.uid()) and s.active and p.is_active
$$;

create or replace function public.commerce_staff_leave(p_commerce uuid)
returns void language sql security definer set search_path = public as $$
  delete from commerce_staff where commerce_id = p_commerce and user_id = coalesce(public.staff_acting_user(), auth.uid());
$$;

do $$
declare f text;
begin
  foreach f in array array['staff_acting_user()', 'commerce_staff_owner_check()', 'commerce_staff_list()',
    'commerce_staff_add(text, text)', 'commerce_staff_set_role(uuid, text)', 'commerce_staff_remove(uuid)',
    'commerce_staff_activity(int)', 'my_shops()', 'commerce_staff_leave(uuid)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ============================================================ Avant chaque requête de l'API
create or replace function public.houmti_pre_request()
returns void language plpgsql security definer set search_path = public as $$
declare
  h jsonb; shop uuid; me uuid; r text; m text; p text; fn text; vol "char"; claims jsonb;
begin
  begin
    h := nullif(current_setting('request.headers', true), '')::jsonb;
  exception when others then return;
  end;
  if h is null or coalesce(h ->> 'x-acting-shop', '') = '' then return; end if;
  begin
    shop := (h ->> 'x-acting-shop')::uuid;
  exception when others then
    raise exception 'Boutique invalide.' using errcode = '42501';
  end;
  claims := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  me := nullif(claims ->> 'sub', '')::uuid;
  if me is null then raise exception 'Connectez-vous.' using errcode = '42501'; end if;
  if me = shop then return; end if;   -- le propriétaire lui-même

  p := coalesce(current_setting('request.path', true), '');
  m := upper(coalesce(nullif(current_setting('request.method', true), ''), 'GET'));
  -- Ce qui reste au nom du membre (son téléphone, ses boutiques)
  if p in ('/device_tokens', '/rpc/my_shops', '/rpc/commerce_staff_leave') then return; end if;

  select s.role into r from commerce_staff s join profiles u on u.id = s.user_id
   where s.commerce_id = shop and s.user_id = me and s.active and u.is_active;
  if r is null then
    raise exception 'Vous ne faites plus partie de l''équipe de cette boutique.' using errcode = '42501';
  end if;

  if p like '/rpc/%' then
    fn := substr(p, 6);
    select pr.provolatile into vol from pg_proc pr where pr.proname = fn and pr.pronamespace = 'public'::regnamespace limit 1;
  end if;

  -- Jamais pour un membre : l'équipe, l'abonnement, l'administration
  if fn like 'commerce_staff_%' or fn like 'admin_%' or fn in ('request_subscription', 'cancel_subscription_request') then
    raise exception 'Action réservée au propriétaire de la boutique.' using errcode = '42501';
  end if;
  if m not in ('GET', 'HEAD') then
    if fn is null and split_part(p, '/', 2) in ('subscriptions', 'payments', 'payment_requests', 'commerce_staff', 'profiles') then
      raise exception 'Action réservée au propriétaire de la boutique.' using errcode = '42501';
    end if;
    if r = 'cashier' then
      if fn is null then
        raise exception 'Action réservée au gérant ou au propriétaire.' using errcode = '42501';
      end if;
      if coalesce(vol, 'v') = 'v' and fn not in (
          'commerce_order_action', 'commerce_order_mark_paid', 'commerce_order_set_payment', 'set_commerce_delivery_eta',
          'commerce_order_set_location', 'commerce_booking_action', 'booking_action', 'send_commerce_message',
          'open_commerce_conversation', 'mark_conversation_read', 'mark_notifications_read', 'delete_notifications',
          'set_product_availability', 'credit_add_customer', 'credit_add_entry', 'create_commerce_invoice',
          'commerce_driver_cash_confirm', 'delivery_create', 'delivery_cancel', 'delivery_chat_send', 'delivery_review',
          'delivery_report_issue', 'delivery_share_create', 'requester_review', 'toggle_block_conversation') then
        raise exception 'Action réservée au gérant ou au propriétaire.' using errcode = '42501';
      end if;
    end if;
  end if;

  -- La requête agit maintenant au nom de la boutique
  claims := jsonb_set(claims, '{sub}', to_jsonb(shop::text)) || jsonb_build_object('acting_user', me, 'staff_role', r);
  perform set_config('request.jwt.claims', claims::text, true);
  perform set_config('request.jwt.claim.sub', shop::text, true);

  -- Journal des modifications (lecture seule : ignoré)
  if m not in ('GET', 'HEAD') and coalesce(vol, 'v') = 'v' then
    begin
      insert into commerce_staff_log (commerce_id, user_id, action) values (shop, me, coalesce(fn, m || ' ' || p));
    exception when others then null;
    end;
  end if;
end $$;
-- Exécutable par tous les rôles de l'API (anon, authenticated, service_role) : sinon toute requête échouerait
grant execute on function public.houmti_pre_request() to public;

-- ============================================================ Notifications de la boutique → équipe
create or replace function public.trg_notify_staff()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if coalesce(new.data, '{}'::jsonb) ? 'as_shop' then return new; end if;
  if new.kind !~ '^(commerce_order|cbooking_|commerce_message|commerce_support|booking_created|booking_status|delivery_|driver_review|review_received|commerce_review)' then
    return new;
  end if;
  insert into notifications (user_id, kind, data)
  select s.user_id, new.kind, coalesce(new.data, '{}'::jsonb) || jsonb_build_object('as_shop', new.user_id,
           'shop_name', (select business_name from professional_profiles where user_id = new.user_id))
    from commerce_staff s
   where s.commerce_id = new.user_id and s.active
     and (s.role = 'manager' or new.kind !~ '^(review_received|commerce_review|commerce_support|driver_review)');
  return new;
end $$;
drop trigger if exists notify_staff on public.notifications;
create trigger notify_staff after insert on public.notifications
  for each row execute function public.trg_notify_staff();
