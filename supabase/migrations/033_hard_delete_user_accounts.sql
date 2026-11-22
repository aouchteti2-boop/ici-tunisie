-- Suppression définitive des comptes : effacer les données personnelles puis le profil.
-- Les opérations financières sans lien nécessaire au compte restent conservées et anonymisées.
create or replace function public.delete_my_account() returns text
language plpgsql security definer set search_path = public as $$
declare
  uid uuid := auth.uid();
begin
  if uid is null then raise exception 'Connexion requise.'; end if;

  if exists (
    select 1 from public.bookings
     where (client_id = uid or professional_id = uid)
       and status in ('scheduled', 'pro_on_way', 'in_progress', 'awaiting_confirmation', 'disputed')
  ) then
    raise exception 'Vous avez une réservation en cours. Terminez-la ou annulez-la avant de supprimer votre compte.';
  end if;
  if exists (
    select 1 from public.disputes d
    join public.bookings b on b.id = d.booking_id
     where (b.client_id = uid or b.professional_id = uid)
       and d.status in ('open', 'in_review')
  ) then
    raise exception 'Vous avez un litige en cours. Attendez sa résolution avant de supprimer votre compte.';
  end if;

  -- La fonction s'exécute avec les droits du propriétaire et ne doit pas créer d'historique d'action utilisateur.
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);

  update public.payments
     set booking_id = null
   where booking_id in (
     select id from public.bookings where client_id = uid or professional_id = uid
   );
  update public.payments
     set subscription_id = null
   where subscription_id in (
     select id from public.subscriptions where professional_id = uid
   );
  update public.payments set payer_id = null where payer_id = uid;
  update public.payments set payee_id = null where payee_id = uid;

  delete from public.reviews where client_id = uid or professional_id = uid;
  delete from public.disputes where opened_by = uid or against = uid;
  delete from public.invoices where professional_id = uid;

  delete from public.commerce_pos_sessions where opened_by = uid;
  delete from public.commerce_pos_sales where created_by = uid;
  delete from public.commerce_inventory_movements where created_by = uid;
  delete from public.commerce_employees where profile_id = uid;
  update public.commerce_orders
     set driver_id = null
   where driver_id in (
     select id from public.commerce_drivers where profile_id = uid
   );
  delete from public.commerce_driver_assignments
   where driver_id in (
     select id from public.commerce_drivers where profile_id = uid
   );
  delete from public.commerce_drivers where profile_id = uid;
  update public.identity_verifications set reviewed_by = null where reviewed_by = uid;

  delete from public.bookings where client_id = uid or professional_id = uid;

  delete from public.profiles where id = uid;
  return 'ok';
end $$;

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
