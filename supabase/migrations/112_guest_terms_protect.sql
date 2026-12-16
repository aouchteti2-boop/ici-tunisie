-- 112 : un invité ne peut pas enlever lui-même son étiquette « invité » ;
-- il accepte les conditions au moment de commander (version enregistrée).
do $$
declare d text; nd text;
begin
  d := pg_get_functiondef('public.protect_profile_columns'::regproc);
  if position('is_guest' in d) = 0 then
    nd := replace(d, 'or new.terms_version is distinct from old.terms_version)',
                     'or new.terms_version is distinct from old.terms_version or new.is_guest is distinct from old.is_guest)');
    if nd = d then raise exception 'protect_profile_columns : motif introuvable'; end if;
    execute nd;
  end if;
end $$;

create or replace function public.accept_terms(p_version text) returns void
language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'Connexion requise.'; end if;
  if p_version is distinct from '2026-11-v1' then raise exception 'Version des conditions inconnue.'; end if;
  if exists (select 1 from profiles where id = me and terms_version = p_version) then return; end if;
  -- les colonnes « conditions » sont protégées contre les modifications directes : on passe par ici
  perform set_config('request.jwt.claim.sub', '', true);
  perform set_config('request.jwt.claims', '', true);
  update profiles set terms_accepted_at = now(), terms_version = p_version where id = me;
end $$;
revoke all on function public.accept_terms(text) from public, anon;
grant execute on function public.accept_terms(text) to authenticated;
