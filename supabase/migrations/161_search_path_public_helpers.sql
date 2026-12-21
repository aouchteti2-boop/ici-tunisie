-- 161 · Conseiller Supabase : search_path fixe pour 4 petites fonctions de Lena (aucun changement de résultat)
alter function public.phone8(text) set search_path = public, pg_temp;
alter function public.tn_phone(text) set search_path = public, pg_temp;
alter function public.is_guest_session() set search_path = public, pg_temp;
alter function public.require_account() set search_path = public, pg_temp;
