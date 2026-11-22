# Récapitulatif des changements — Houmti

Dernière mise à jour : 19 novembre 2026

## Application

- Activation de Flutter Web/Chrome et préparation du projet comme PWA installable.
- Configuration Firebase Hosting avec publication dans `build/web`.
- Ajout des icônes, du manifeste PWA et du service worker.
- Les instructions de lancement, de build et de déploiement sont centralisées dans `README.md`.
- Hébergement prévu pour le back-office avec synchronisation via les données Supabase communes.
- Correction des boutons de téléversement pour les produits, demandes, chat et documents professionnels.
- Harmonisation de la détection des extensions de fichiers et de la gestion des erreurs d’envoi.
- Correction de l’alias `DbRow` nécessaire à la compilation des écrans produits.

## Commerces

- Ajout du catalogue produits des commerces :
  - création, modification et activation des produits ;
  - photos, prix, stock et produits en rupture ;
  - affichage public des produits disponibles sur la fiche du commerce.
- Ajout des factures de vente :
  - saisie du client et des quantités ;
  - vérification et décrémentation du stock dans une transaction ;
  - historique des factures ;
  - impression, PDF et partage.
- Ajout du panier, du retrait ou de la livraison et des commandes clients.
- Ajout de la gestion des commandes côté commerçant :
  - acceptation/refus ;
  - préparation, prête, récupérée, en route et terminée ;
  - débit du stock lors de l’acceptation ;
  - notifications liées aux changements d’état.
- Ajout des zones de livraison, frais, minimum de commande et codes promotionnels.
- Ajout des points de fidélité : 1 point par TND entier après réductions sur les commandes terminées.
- Ajout de l’échange des points : 100 points pour 1 TND, jusqu’à 50 % du sous-total produits.
- Ajout de l’annulation des commandes acceptées/préparées/prêtes :
  - motif obligatoire ;
  - restauration du stock ;
  - restauration des coupons ;
  - restauration des points utilisés.
- Ajout du suivi manuel de livraison avec nom et téléphone du livreur.
- Ajout des variantes produit avec prix et stock propres à chaque variante.
- Ajout des variantes dans le panier, les commandes et les factures.
- Ajout des avis vérifiés sur le commerce et les produits achetés.
- Ajout des statistiques commerçant :
  - ventes du jour et du mois ;
  - commandes en cours et terminées ;
  - meilleurs produits ;
  - alertes de stock ;
  - avis et notes.

## Revenus

- Mise à jour de `my_revenue` pour inclure les factures de vente des commerces.
- Le total, le mois courant, le nombre d’opérations et les montants en attente sont disponibles aux professionnels.
- Dans le profil commerçant, les factures sont désormais ajoutées à l’historique des revenus.

## Administration

- Ajout d’une section **Commerces** dans le back-office.
- Ajout des indicateurs commerce :
  - boutiques approuvées ;
  - commandes en attente, terminées et annulées ;
  - ventes du mois ;
  - avis visibles et note moyenne ;
  - points gagnés, échangés et restaurés.
- Ajout de la recherche et du filtrage des commandes par statut.
- Ajout du détail des commandes : livraison, livreur, annulation, points et coupons.
- Ajout des produits et variantes à faible stock.
- Ajout des meilleures ventes.
- Ajout de la modération des avis vérifiés avec journal d’audit.
- Restriction des nouvelles fonctions aux rôles `admin_main` et `admin_ops`.
- Présentation disponible en français et en arabe.

## Supabase

Migrations commerce et administration ajoutées dans l’ordre :

1. `025_commerce_products_invoices.sql` — produits, facture et stock.
2. `026_commerce_orders_delivery_loyalty.sql` — commandes, livraison, coupons et fidélité.
3. `027_commerce_advanced_features.sql` — annulations, points échangeables, variantes, livraison et avis vérifiés.
4. `028_admin_commerce_dashboard.sql` — fonctions RPC et indicateurs du back-office.
5. `029_commerce_revenue.sql` — inclusion des factures dans les revenus professionnels.
6. `029_customer_and_merchant_experience.sql` — reprogrammation, rappels, assistance, listes, confiance et recherche avancée.
7. `030_loyalty_delivery_reports.sql` — niveaux de fidélité, parrainage, ETA livraison, annulation client et rapports admin.
8. `031_extended_houmti_platform.sql` — vitrine, livreurs/GPS, chat commerce, précommandes, retrait, succursales, fiscalité, marketing et conformité.
9. `032_operations_language_security.sql` — QR, employés, caisse hors paiement, inventaire, chauffeur, prévisions, personnalisation, hors ligne, accessibilité et sécurité.
10. `033_hard_delete_user_accounts.sql` — suppression définitive du profil et du compte Auth.
11. `034_community_ai_reservations_analytics.sql` — notifications intelligentes, ambassadeurs, communauté, recherche vocale/photo, assistant, réservations, wishlists, analyses, qualité, tourisme, éco-score et accessibilité.

Les fonctions administratives utilisent des contrôles de rôle côté serveur et les opérations sensibles sont journalisées.

## Tests et validation

- Téléversements testés et écrans produits corrigés.
- Migration 027 vérifiée en PostgreSQL en mémoire, y compris son application répétée.
- Annulation, restauration du stock/coupon/points, livraison, avis vérifiés, variantes et statistiques testés.
- Migration 028 vérifiée syntaxiquement et avec les contrôles de permission attendus.
- La validation Flutter a rapporté une construction web réussie et les tests ciblés existants passés.
- Calendrier de réservation, reprogrammation, rappels et recherche avancée intégrés au socle.
- Assistance/retours, listes enregistrées, réachat, notifications et politiques commerçant intégrés.
- Niveaux Bronze/Argent/Or, codes de parrainage et points bonus ajoutés.
- Temps estimé de livraison configurable par le commerçant.
- Rapports mensuels, meilleures boutiques, demandes d’assistance et stocks faibles disponibles dans l’administration avec export CSV.
- Fil communautaire client avec modération préalable; commandes assistant et demande de réservation intégrées à la vitrine produit.
- Réservations désormais verrouillées par produit pour éviter la survente; l’annulation et l’expiration restituent le stock via trigger. Le traitement automatique des expirations nécessite une planification de la RPC prévue.
- Les autres modules de la migration 034 restent des fondations DB/RPC et ne sont pas présentés comme des parcours app complets.
- Les tests générés `widget_test.dart` peuvent encore contenir une défaillance indépendante du commerce.

## Actions Supabase restant à faire

Exécuter les migrations dans l’ordre indiqué ci-dessus :

```sql
025_commerce_products_invoices.sql
026_commerce_orders_delivery_loyalty.sql
027_commerce_advanced_features.sql
028_admin_commerce_dashboard.sql
029_commerce_revenue.sql
029_customer_and_merchant_experience.sql
030_loyalty_delivery_reports.sql
031_extended_houmti_platform.sql
032_operations_language_security.sql
033_hard_delete_user_accounts.sql
034_community_ai_reservations_analytics.sql
```

Ces migrations n’ont pas été confirmées comme appliquées au projet Supabase en production. Recompiler puis redéployer l’application web après leur exécution.
