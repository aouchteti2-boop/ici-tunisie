# HOUMTI — Suivi de la mise à niveau

Dernière mise à jour : 30/11/2026
Audit complet : document « Houmti — Audit avant la grande mise à niveau » (Claude Docs).

## Décisions prises

| Sujet | Décision |
| --- | --- |
| Recherche IA | On garde la recherche actuelle (mots-clés FR / derja). Pas de fournisseur IA payant pour l'instant. |
| Houmti Live | Seuls les commerçants et les pros publient. Publication directe ; les signalements arrivent à l'admin. |
| Points | **Décidé (30/11)** : points par boutique (chaque commerce a ses propres points, pas de points Houmti globaux). |

## Phases

| Phase | Contenu | État |
| --- | --- | --- |
| 0 — Audit | Architecture, existant, problèmes, plan | ✅ Fait |
| 1 — Fondations | Expiration automatique des demandes, favoris produits / offres, écran « Mes notifications » + heures calmes | ✅ Fait (à tester) |
| 2 — Live + Radar | Fil du quartier (commerces / pros), likes, commentaires, suivre, signaler, modération admin ; carte enrichie | ✅ Fait |
| 3 — Flash, Trust, Deals | Quantité limitée, partage, badges calculés, stock « à confirmer », comparaison de prix, retour en stock | ⏳ À faire |
| 4 — Daily + Points | Page du jour (contenu réel), portefeuille de points | ⏳ À faire |
| 5 — SOS | Parcours urgent dédié + avertissement 190 / 197 / 198 | ⏳ À faire |
| 6 — Recherche intelligente | Reportée (décision : rester sans IA payante) | ⏸️ Reportée |
| 7 — Admin + anglais | Statistiques, modération Live, campagnes, traduction EN | ⏳ À faire |
| 8 — Tests complets | Nouveau plan de test 4 rôles, tests SQL, revue sécurité | ⏳ À faire |

## Phase 1 — détail

- Base : migration `052_phase1_saves_expiry.sql`
  - tâche planifiée `houmti-expire-requests` (toutes les 15 min) → `expire_requests()`
  - table `client_saves` (produit, promo, vente flash) + RLS propriétaire, `toggle_save`, `my_saves`
  - `my_notification_preferences()` (la table `notification_preferences` existait déjà)
- Fonction `push` : pas de notification sur le téléphone pendant les heures calmes (elle reste dans l'app).
- App :
  - Favoris : 2 onglets « Boutiques & pros » / « Produits & offres » (prix à jour, offre terminée, produit en flash)
  - ♡ sur les produits d'une boutique, les ventes flash et les promos
  - Profil → « Mes notifications » : offres de ma 7ouma, actualités du quartier, points, heures calmes
- Tests : SQL sur base locale (enregistrer / liste / retirer / préférences) ✅

## Bugs connus / à surveiller

- Regroupement des notifications sur le téléphone : à vérifier sur un vrai téléphone.
- E-mails : serveur gratuit Supabase (quelques e-mails / heure) → Resend ou Brevo avant le lancement.
- Pas de sauvegarde automatique (plan gratuit). Dernière sauvegarde manuelle : 30/11/2026 (branche `backup-2026-11-30`).

## Clés / comptes nécessaires (à mettre dans Supabase → Edge Functions → Secrets, jamais dans le code)

- `KONNECT_API_KEY`, `KONNECT_WALLET_ID` : paiement en ligne
- SMTP (Resend / Brevo) : e-mails de connexion
- Plan Supabase Pro : sauvegardes + protection des mots de passe divulgués


## Phase 2 — Houmti Live (fait)
- Migration **053_houmti_live** (prod) : `community_posts` étendu, `post_likes`, `post_comments`, RPC `live_publish / live_update / live_delete / live_feed / live_post / live_toggle_like / live_comments / live_comment / live_delete_comment`, signalement des posts et commentaires (3 signalements → masqué), admin `admin_list_live / admin_set_post_status / admin_set_comment_status`, posts enregistrables (`client_saves.kind = 'post'`).
- Règles : seuls les commerçants / pros validés publient, publication directe, 5 posts / 24 h, 10 commentaires / 10 min, les abonnés (favoris) sont prévenus au plus 1 fois / 20 h par auteur.
- App : `lib/features/community/live_screen.dart` (fil Ma 7ouma / Suivis / Mes publications, filtres par catégorie, détail + commentaires, publier / modifier / supprimer, aimer, enregistrer, suivre, signaler). Accès : carte « Houmti Live » sur l'accueil client et l'accueil pro, ligne dans le profil. L'ancien écran Communauté est supprimé.
- Notifications `live_post` et `live_comment` (app + push v22).
- Admin web : onglet « Houmti Live » + posts / commentaires visibles et masquables depuis « Signalements ».

## Phase 2 — Radar (fait)
- Carte (`map_screen.dart`) : filtre « 🔥 Offres » (boutiques avec promo ou vente flash en cours), badge 🔥/⚡ sur les pins, vente flash affichée dans la fiche du bas (touchée → produit en flash), mention « Disponibilité non confirmée, appelez avant de passer ». Données : `search_professionals.promo_count` + `flash_offers_near`. Pas de nouvelle migration.
