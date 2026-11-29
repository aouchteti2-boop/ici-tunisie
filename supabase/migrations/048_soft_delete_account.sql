-- 048 : « Supprimer mon compte » ne supprime plus rien de l'historique.
-- Le compte est fermé (plus de connexion, plus visible, plus de notifications),
-- mais les commandes, réservations, factures, avis et paiements restent pour le tableau de bord admin.

alter table public.profiles add column if not exists deleted_at timestamptz;

create or replace function public.delete_my_account()
returns text
language plpgsql
security definer
set search_path = public
as $$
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

  -- Droits du propriétaire, sans les garde-fous « utilisateur ».
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);

  update public.profiles
     set is_active = false, deleted_at = coalesce(deleted_at, now())
   where id = uid;

  -- Plus visible dans la recherche (le dossier reste consultable par l'admin).
  update public.professional_profiles
     set status = 'suspended', review_note = 'Compte fermé par l''utilisateur'
   where user_id = uid and status <> 'suspended';

  -- Plus de notifications ni de « disponible maintenant ».
  delete from public.device_tokens where user_id = uid;
  delete from public.client_zones where user_id = uid;
  delete from public.pro_available_now where user_id = uid;

  return 'ok';
end $$;

revoke execute on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;
