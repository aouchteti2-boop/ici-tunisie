-- M12 : sécurité avant publication. À exécuter après 021. Peut être relancé.
--  1. Rien n'est appelable sans être connecté (rôle « anon »).
--  2. Double authentification (2FA) obligatoire pour les administrateurs.
--  3. Suppression de compte par l'utilisateur (exigée par Google Play et l'App Store).

-- ---------------------------------------------------------------------------------------------
-- 1. Aucune fonction de la base n'est appelable sans connexion
-- ---------------------------------------------------------------------------------------------
do $$
declare f record; was_allowed boolean;
begin
  for f in
    select p.oid, p.oid::regprocedure as sig
      from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.prokind = 'f'
  loop
    -- on garde exactement les droits des utilisateurs connectés, on retire seulement l'accès sans connexion
    was_allowed := has_function_privilege('authenticated', f.oid, 'EXECUTE');
    execute format('revoke execute on function %s from public, anon', f.sig);
    if was_allowed then
      execute format('grant execute on function %s to authenticated', f.sig);
    end if;
    if exists (select 1 from pg_roles where rolname = 'service_role') then
      execute format('grant execute on function %s to service_role', f.sig);
    end if;
  end loop;
end $$;
alter default privileges in schema public revoke execute on functions from public, anon;

-- Fonctions internes : jamais appelables depuis l'application
do $$
declare f text;
begin
  foreach f in array array['admin_begin(text, boolean)', 'admin_log(uuid, text, text, text, jsonb)', 'admin_person(uuid)',
                           'notify(uuid, text, jsonb)', 'pro_missing_items(uuid)', 'admin_grant_trial(uuid, integer)',
                           'admin_pending_subscriptions()', 'admin_confirm_subscription(text, text)',
                           'admin_resolve_dispute(text, text, text)'] loop
    begin
      execute format('revoke execute on function public.%s from public, anon, authenticated', f);
    exception when undefined_function then null;
    end;
  end loop;
end $$;

-- ---------------------------------------------------------------------------------------------
-- 2. Administrateurs : session validée par un code (application d'authentification) obligatoire
--    « aal2 » = connexion avec mot de passe + code à 6 chiffres.
-- ---------------------------------------------------------------------------------------------
create or replace function public.admin_role_any() returns text
language sql stable security definer set search_path = public as $$
  select role::text from profiles
   where id = auth.uid() and is_active
     and role in ('admin_main', 'admin_validation', 'admin_ops', 'admin_finance', 'support')
$$;

create or replace function public.admin_role() returns text
language sql stable security definer set search_path = public as $$
  select case when coalesce(auth.jwt() ->> 'aal', 'aal1') = 'aal2' then public.admin_role_any() end
$$;

-- Le site admin sait qui est connecté et s'il doit encore saisir son code
create or replace function public.admin_whoami() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('id', p.id, 'role', p.role, 'first_name', p.first_name,
                            'last_name', p.last_name, 'email', u.email,
                            'aal', coalesce(auth.jwt() ->> 'aal', 'aal1'))
    from profiles p join auth.users u on u.id = p.id
   where p.id = auth.uid() and public.admin_role_any() is not null
$$;
revoke execute on function public.admin_role_any() from public, anon;
grant execute on function public.admin_role_any() to authenticated;
revoke execute on function public.admin_whoami() from public, anon;
grant execute on function public.admin_whoami() to authenticated;

-- ---------------------------------------------------------------------------------------------
-- 3. Suppression de compte : les données personnelles sont effacées ou rendues anonymes.
--    L'historique utile aux autres (réservations, paiements, avis) est gardé sans nom ni contact.
--    La fonction « delete-account » supprime ensuite l'accès (e-mail / mot de passe).
-- ---------------------------------------------------------------------------------------------
create or replace function public.delete_my_account() returns text
language plpgsql security definer set search_path = public as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Connexion requise.'; end if;
  if exists (select 1 from bookings where (client_id = uid or professional_id = uid)
               and status in ('scheduled', 'pro_on_way', 'in_progress', 'awaiting_confirmation', 'disputed')) then
    raise exception 'Vous avez une réservation en cours. Terminez-la ou annulez-la avant de supprimer votre compte.';
  end if;
  if exists (select 1 from disputes d join bookings b on b.id = d.booking_id
              where (b.client_id = uid or b.professional_id = uid) and d.status in ('open', 'in_review')) then
    raise exception 'Vous avez un litige en cours. Attendez sa résolution avant de supprimer votre compte.';
  end if;
  -- Les règles prévues pour l'application ne s'appliquent pas à cette suppression
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);

  update commerce_bookings set status = 'cancelled', updated_at = now()
   where (client_id = uid or commerce_id = uid) and status in ('pending', 'confirmed');
  update requests set status = 'cancelled' where client_id = uid and status in ('draft', 'submitted', 'matching', 'offers_received');
  delete from device_tokens where user_id = uid;
  delete from favorites where user_id = uid;
  delete from addresses where user_id = uid;
  delete from notifications where user_id = uid;
  delete from conversation_reads where user_id = uid;

  if exists (select 1 from professional_profiles where user_id = uid) then
    delete from professional_documents where user_id = uid;   -- pièces d'identité : effacées
    delete from portfolio_items where user_id = uid;
    delete from professional_areas where user_id = uid;
    delete from availability_rules where user_id = uid;
    update services set is_active = false where user_id = uid;
    update subscriptions set status = 'cancelled' where professional_id = uid and status = 'pending_payment';
    update professional_profiles
       set business_name = 'Compte supprimé', manager_name = null, phone = null, email = null,
           description = null, address_text = null, photo_path = null, latitude = null, longitude = null,
           accepts_bookings = false, status = 'suspended', review_note = 'Compte supprimé par l''utilisateur'
     where user_id = uid;
  end if;

  update profiles set first_name = 'Compte', last_name = 'supprimé', phone = null, avatar_path = null, is_active = false
   where id = uid;
  return 'ok';
end $$;
revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
