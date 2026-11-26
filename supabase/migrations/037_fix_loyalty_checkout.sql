-- 037 — Correctif : la commande ne s'ouvrait pas (« Réessayer ») chez un commerce où le client n'avait encore jamais commandé.
-- Cause : my_commerce_loyalty_profile crée le code de parrainage du client à la première visite,
-- mais la fonction était déclarée STABLE (lecture seule) : PostgreSQL refusait l'écriture et tout l'écran de commande échouait.
-- Peut être relancé sans risque.
alter function public.my_commerce_loyalty_profile(uuid) volatile;
