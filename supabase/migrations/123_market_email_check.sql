-- Nouvelle app LENA : plus de code SMS. Le compte est confirmé par e-mail (comme Lena) ;
-- le client donne simplement son nom et son téléphone. phone_verified_at = "coordonnées confirmées".
create or replace function public.mk_save_profile(p_name text, p_phone text, p_language text default null) returns void
language plpgsql security definer set search_path = mk, public as $$
declare ok timestamptz;
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 then raise exception 'Écrivez votre nom.'; end if;
  if mk.phone8(p_phone) is null then raise exception 'Numéro de téléphone invalide.'; end if;
  select email_confirmed_at into ok from auth.users where id = auth.uid();
  if ok is null then raise exception 'Confirmez d''abord votre e-mail (lien reçu par e-mail).'; end if;
  insert into mk.accounts (user_id, full_name, phone, phone8, language, phone_verified_at)
  values (auth.uid(), btrim(p_name), btrim(p_phone), mk.phone8(p_phone), coalesce(p_language, 'fr'), now())
  on conflict (user_id) do update set full_name = excluded.full_name,
    phone = excluded.phone, phone8 = excluded.phone8,
    phone_verified_at = coalesce(mk.accounts.phone_verified_at, now()),
    language = coalesce(p_language, mk.accounts.language), updated_at = now();
end $$;
grant execute on function public.mk_save_profile(text, text, text) to authenticated;

-- Comptes déjà créés avec un téléphone et un e-mail confirmé
update mk.accounts a set phone_verified_at = now()
  from auth.users u where u.id = a.user_id and a.phone_verified_at is null and u.email_confirmed_at is not null and a.phone8 is not null;
