-- 080 : ACTIVE l'équipe de boutique (gérants / caissiers) : avant chaque requête de l'API,
-- public.houmti_pre_request() (079) vérifie l'en-tête x-acting-shop.
-- Sans en-tête (tous les utilisateurs normaux), la fonction ne fait rien.
--
-- À lancer dans Supabase → SQL Editor, puis ouvrir l'app : si elle charge normalement, c'est bon.
alter role authenticator set pgrst.db_pre_request to 'public.houmti_pre_request';
notify pgrst, 'reload config';

-- ANNULER (si l'app ne charge plus) :
--   alter role authenticator reset pgrst.db_pre_request;
--   notify pgrst, 'reload config';
