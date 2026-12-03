# Tests de parcours (base de test uniquement)

Ces scripts créent des comptes de test et jouent les parcours complets entre client, commerçant, pro et admin
(commande, livraison, coupon, annulations, réservations, devis, messagerie, reprogrammation, avis, promos, abonnement, facture).

⚠️ Ne pas les exécuter sur la base de production : ils ajoutent et suppriment des données de test.
Ils ont été lancés sur une copie locale de la base (migrations 001 à 035) : tous les contrôles passent.

## e2e_complet.sql — vérification de bout en bout (165 étapes)
Joue tous les rôles comme l'application (rôle `authenticated` + identité de l'utilisateur) : inscription, dossier pro,
validation admin, recherche, sponsorisé, commande retrait / livraison, livreur Houmti (code de remise), course directe,
annulations, réservation, devis + rendez-vous, avis, messages, SOS, commandes régulières, commande de groupe, abonnement,
et contrôles de sécurité. Écrit PASS / FAIL pour chaque étape.

Base de test propre : `stubs.sql` + défauts Supabase (grants) + toutes les migrations, puis
`psql -d <base_test> -f e2e_complet.sql`. Dernier résultat : `e2e_complet_resultat.txt` (165 PASS / 0 FAIL).
