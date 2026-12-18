-- Toutes les commandes passent par une société de livraison ajoutée par LENA.
-- Le commerçant ne peut plus se désigner lui-même comme livreur (la fonction reste pour l'historique).
revoke all on function public.mk_merchant_self_deliver(uuid) from public, anon, authenticated;
