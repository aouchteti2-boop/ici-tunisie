-- Nouvelle app LENA : retour de la vérification du téléphone par SMS (passerelle Android de Lena).
-- Enregistrer son profil ne vérifie plus le numéro ; seul le code SMS le fait. Changer de numéro demande un nouveau code.
-- Les comptes déjà vérifiés gardent leur statut.
create or replace function public.mk_save_profile(p_name text, p_phone text, p_language text default null) returns void
language plpgsql security definer set search_path = mk, public as $$
begin
  if auth.uid() is null then raise exception 'Connexion requise.'; end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 then raise exception 'Écrivez votre nom.'; end if;
  if mk.phone8(p_phone) is null then raise exception 'Numéro de téléphone invalide.'; end if;
  insert into mk.accounts (user_id, full_name, phone, phone8, language)
  values (auth.uid(), btrim(p_name), btrim(p_phone), mk.phone8(p_phone), coalesce(p_language, 'fr'))
  on conflict (user_id) do update set full_name = excluded.full_name,
    phone = excluded.phone, phone8 = excluded.phone8,
    phone_verified_at = case when mk.accounts.phone8 = excluded.phone8 then mk.accounts.phone_verified_at end,
    phone_checked_at = case when mk.accounts.phone8 = excluded.phone8 then mk.accounts.phone_checked_at end,
    language = coalesce(p_language, mk.accounts.language), updated_at = now();
end $$;
revoke all on function public.mk_save_profile(text, text, text) from public, anon;
grant execute on function public.mk_save_profile(text, text, text) to authenticated;
