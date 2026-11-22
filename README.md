# ICI TUNISIE — M01 + M02 + M03

M01 : design system (couleurs, polices Cairo/Inter, arabe RTL + français LTR, composants).
M03 : 24 gouvernorats + délégations, adresses du client, 20 catégories + sous-catégories, choix de la zone.
M02 : inscription, connexion, code OTP par e-mail, mot de passe oublié, profil, rôles côté serveur.

## Étapes (une seule fois)
1. **GitHub** : créer un dépôt, y déposer tout le contenu de ce dossier (bouton « Add file > Upload files »).
2. **Supabase** : créer un projet gratuit, ouvrir *SQL Editor*, coller le contenu de `supabase/migrations/001_profiles.sql`, cliquer *Run*.
3. **Clés** : dans Supabase > *Project Settings > API*, copier *Project URL* et la clé *anon public*.
   Dans GitHub > *Settings > Secrets and variables > Actions*, créer 2 secrets : `SUPABASE_URL` et `SUPABASE_ANON_KEY`.
4. **E-mail OTP** : dans Supabase > *Authentication > Email Templates > Confirm signup* et *Reset password*, remplacer le lien par le code : `{{ .Token }}`.
5. **APK** : GitHub > onglet *Actions* > *Build APK* > *Run workflow*. À la fin, télécharger `ici-tunisie-apk` et l'installer sur un téléphone Android.

## Mise à jour M03 (si M01 + M02 sont déjà en place)
1. **Supabase** > SQL Editor : coller le contenu de `supabase/migrations/002_geography_catalog.sql`, puis *Run* (une seule fois).
2. **GitHub** : renvoyer les fichiers du zip (Add file > Upload files) pour remplacer les anciens.
3. **Actions** > *Build APK* > *Run workflow*, puis installer le nouvel APK.

## Données à vérifier
- La liste des délégations vient de Wikipédia (279 lignes, alors que le total officiel annoncé est 272) : à vérifier avec la liste du ministère de l'Intérieur (opendata.interieur.gov.tn). Les noms arabes des délégations sont à compléter depuis l'administration (A15, module M11) ; en attendant l'app affiche le français.
- Les sous-catégories (58) sont une proposition de départ ; l'administration (M11) permettra de les modifier.

## M11 : administration web (back-office)
Fichiers : `admin/index.html` (le site) et `supabase/migrations/016_admin_web.sql` (les fonctions serveur).

1. **Supabase** > SQL Editor : exécuter `016_admin_web.sql` (après 015). Peut être relancé sans risque.
2. **Créer le compte admin** : Supabase > Authentication > Users > *Add user* > *Create new user* (e-mail + mot de passe, cocher *Auto Confirm User*).
   Puis dans le SQL Editor (remplacer l'e-mail) :
   ```sql
   update public.profiles set role = 'admin_main'
   where id = (select id from auth.users where email = 'admin@exemple.com');
   ```
3. **Ouvrir le site** : télécharger `admin/index.html` sur l'ordinateur et l'ouvrir avec Google Chrome.
   Au premier lancement, coller *Project URL* et la clé *anon public* (Supabase > Project Settings > API).
4. Se connecter avec l'e-mail et le mot de passe de l'étape 2.

Sécurité : le site n'a aucun accès direct aux tables. Chaque action passe par une fonction `admin_*` qui vérifie le rôle
côté serveur et l'inscrit dans le journal (non modifiable). Déconnexion automatique après 30 minutes sans activité.
Rôles : `admin_main` (tout), `admin_validation`, `admin_finance`, `admin_ops`, `support`.
À faire avant la publication (M12) : double authentification (2FA) des admins et hébergement du site.

## Nouveau design (thème rouge tunisien, carte, photos des catégories)
1. **Supabase** > SQL Editor : exécuter `017_category_images.sql` (après 016).
2. **GitHub** : renvoyer `lib`, `supabase` et `admin`.
3. **Site admin** > Catégories : bouton « Ajouter une photo » pour chaque catégorie (photo réelle, réduite automatiquement).
4. Carte : fond CARTO Positron (gris clair, sobre, gratuit pour les tests). Thème noir et blanc minimaliste. Avant la publication publique, choisir un fournisseur avec contrat.

## Finition « pro » : animations, son des notifications, messagerie style Messenger
1. **Supabase** > SQL Editor : exécuter `018_chat_seen.sql` (pour « Vu » dans la messagerie).
2. **GitHub** : renvoyer `lib`, `assets`, `supabase` et `pubspec.yaml` (nouveau paquet : audioplayers ; nouveau son : `assets/sounds/notification.wav`).
3. Contenu : logo ICI animé à l'ouverture, boutons animés avec vibration légère, transitions fluides entre les écrans,
   bannière + son + vibration quand une notification arrive (application ouverte), messagerie avec bulles, « en train d'écrire… », « Vu », 👍 rapide, photos en plein écran.
4. Son quand l'application est fermée : nécessite les notifications push (Firebase), prévues avant la publication.

## Design ICI (rouge et blanc, d'après la maquette)
Logo maison + pin (dessiné dans `lib/core/brand.dart`), écran d'ouverture avec vague rouge, page de bienvenue animée,
accueil avec bannière rouge, profil du professionnel avec couverture et badge vérifié, « Demande envoyée » animée,
en-tête de profil rouge. Le site admin reprend les mêmes couleurs.

## Houmti (حومتي) — nouveau nom + commerces
1. **Supabase** > SQL Editor : exécuter `020_houmti_commerces.sql` (18 catégories de commerces, type de compte, recherche avec « ouvert maintenant » et téléphone des commerces).
2. **GitHub** : renvoyer `lib`, `assets`, `supabase`, `admin`, `pubspec.yaml` (nouveau paquet : url_launcher) et `.github/workflows/build-apk.yml` (nom « Houmti » sous l'icône).
3. Un commerçant s'inscrit comme professionnel puis choisit « Commerçant » dans son dossier (patente obligatoire). Le client voit sa fiche : photos, horaires, ouvert/fermé, Appeler, Itinéraire.
4. L'identifiant technique Android reste `tn.ici.ici_tunisie` (invisible pour l'utilisateur) ; on le changera juste avant la publication sur Google Play.

## Réservations chez les commerces + WhatsApp
1. **Supabase** > SQL Editor : exécuter `021_commerce_bookings.sql`.
2. **GitHub** : renvoyer `lib` et `supabase`.
3. Commerçant : Accueil > « Réglages réservation » (activer, durée d'un créneau, nombre de clients en même temps). Les créneaux suivent « Mes horaires ».
4. Client : fiche du commerce > « Réserver » (prestation, jour, heure, personnes, message). Suivi dans Demandes > Commerces.
5. Commandes : bouton WhatsApp sur la fiche du commerce (gratuit). Une vraie commande en ligne (panier, livraison, paiement) viendra plus tard.

## Catalogue produits et factures commerçant
1. **Supabase** > SQL Editor : exécuter `025_commerce_products_invoices.sql` (après 024).
2. **Dépendances Flutter** : lancer `flutter pub get`.
3. Commerçant approuvé : Accueil > Profil commerçant > **Produits** pour ajouter/modifier les articles, photos, prix et stock.
4. Les produits en stock apparaissent sur la fiche publique de la boutique. Dans **Factures**, saisir le nom du client, choisir les quantités et créer la facture ; le stock est vérifié puis décrémenté dans une transaction.
5. La facture est conservée dans l'historique et peut être imprimée/enregistrée en PDF ou partagée. C'est un document de vente simple ; les mentions fiscales/TVA doivent être vérifiées selon la situation du commerçant avant usage comme facture fiscale officielle.

## Commandes, livraison, coupons et fidélité
1. **Supabase** > SQL Editor : exécuter `026_commerce_orders_delivery_loyalty.sql` (après 025).
2. Commerçant : Profil > **Livraison et coupons** pour définir les zones (une par ligne), les frais, le minimum de livraison et les codes promo.
3. Client : ouvrir une boutique > **Commander**, choisir les articles, le retrait ou la livraison et envoyer la commande. Le paiement se fait au retrait/à la livraison ; aucun paiement en ligne n'est activé.
4. Commerçant : Profil > **Commandes boutique** pour accepter/refuser, préparer, marquer prête et terminer. Le stock est débité au moment de l'acceptation ; il est revérifié afin d'éviter les ventes en rupture.
5. Le client retrouve le suivi dans **Mes commandes**. Les changements créent des notifications dans l'application et utilisent l'envoi push déjà configuré. Une commande terminée rapporte 1 point par TND entier de produits payés après réductions.

## Améliorations avancées des commerces
1. **Supabase** > SQL Editor : exécuter `027_commerce_advanced_features.sql` (après 026).
2. Les commerçants peuvent annuler une commande déjà acceptée/préparée/prête avec un motif ; le stock débité, les points utilisés et l'utilisation du coupon sont rétablis dans la même transaction.
3. Les clients peuvent échanger leurs points au taux de **100 points = 1 TND**, jusqu'à 50 % du montant des produits. Les utilisations, gains et remboursements sont visibles dans l'historique.
4. Les produits peuvent recevoir des variantes nommées (taille, couleur, etc.), chacune avec son prix et son stock. Le panier, les commandes et les factures conservent la variante choisie.
5. Pour une livraison, le commerçant peut affecter manuellement un livreur (nom et téléphone), puis suivre **Récupérée par le livreur**, **En route** et **Terminée**. Il n'y a pas encore de compte chauffeur ni de géolocalisation.
6. Après une commande terminée, le client peut laisser un avis vérifié sur la boutique et les produits achetés. Les notes sont visibles sur le catalogue ; le commerçant les retrouve dans les statistiques.
7. **Statistiques boutique** affiche ventes du jour/mois, commandes terminées/en cours, meilleurs produits et alertes de stock (seuil de 5 unités).

## Administration des commerces
1. **Supabase** > SQL Editor : exécuter `028_admin_commerce_dashboard.sql` après la migration 027.
2. Le menu **Commerces** du back-office affiche les commandes, les étapes de livraison et le livreur, les annulations, les points et coupons, les produits/variantes à faible stock, les meilleures ventes et les avis vérifiés.
3. Les commandes sont consultables sans action de modification ; les administrateurs autorisés peuvent masquer ou rétablir les avis commerce. L'accès est réservé aux rôles admin principal et opérations et reste soumis à la double authentification.

## Expérience client, fidélité et rapports
1. **Supabase** > SQL Editor : exécuter `029_customer_and_merchant_experience.sql` après 028, puis `030_loyalty_delivery_reports.sql`.
2. Cette étape active la reprogrammation des rendez-vous, les rappels, l’assistance/retours, les listes enregistrées, les politiques boutique et les filtres de recherche avancés.
3. Les clients peuvent obtenir un niveau Bronze, Argent ou Or, partager un code de parrainage et cumuler des points bonus.
4. Les commerces peuvent afficher une durée estimée de livraison. La section Rapports du back-office fournit les ventes mensuelles, les meilleures boutiques, les demandes d’assistance et les stocks faibles, avec export CSV.

## Opérations, accessibilité et sécurité étendues
1. **Supabase** > SQL Editor : exécuter `032_operations_language_security.sql` après 031.
2. Cette migration ajoute les QR boutiques, les employés et permissions, les mouvements d’inventaire, le fonctionnement de caisse hors paiement en ligne, les affectations chauffeur, les prévisions simples, les préférences personnalisées, le mode hors ligne et les indicateurs de sécurité.
3. Le français, l’arabe et l’anglais sont préparés comme choix de langue. Les préférences incluent la taille du texte, le contraste élevé, la réduction des animations et l’utilisation hors ligne.
4. Les sessions, tentatives de connexion et indicateurs de compte suspect peuvent être suivis côté serveur sans payer ni configurer un prestataire externe.

## Communauté, assistant et analyses
1. **Supabase** > SQL Editor : exécuter `033_hard_delete_user_accounts.sql` après 032, puis `034_community_ai_reservations_analytics.sql`.
2. L’application propose un fil communautaire avec modération préalable et, sur les fiches commerce, des questions à l’assistant boutique ainsi que des demandes de réservation avec décrément atomique du stock.
3. Le retour en stock après annulation/expiration est géré côté base. Configurer un appel planifié de `expire_commerce_product_reservations()` pour traiter automatiquement les réservations arrivées à échéance.
4. Les notifications intelligentes, ambassadeurs, recherche vocale/photo, wishlists, analyses, qualité de livraison, circuits touristiques et éco-score disposent de bases de données/RPC, mais demandent encore des écrans ou traitements dédiés. Aucun paiement en ligne n’est intégré.

## Plateforme étendue des commerces
1. **Supabase** > SQL Editor : exécuter `031_extended_houmti_platform.sql` après 030.
2. Cette migration active les conversations boutique, les histoires temporaires, les profils de livreurs, la position GPS, les preuves de livraison, les précommandes, les créneaux de retrait et les succursales.
3. Elle ajoute les formules Starter/Pro/Premium réservées aux fonctionnalités commerce, les paramètres fiscaux avancés, les campagnes marketing hors paiement, la vérification d’identité et les demandes d’export ou de suppression des données.
4. Aucun paiement en ligne n’est intégré par cette migration : les paiements, remboursements et paiements aux livreurs restent hors plateforme tant qu’un prestataire n’est pas configuré.

## M12 — Sécurité et publication
Voir `PUBLICATION.md` (2FA admin, suppression de compte, signature Google Play, icône, politique de confidentialité, fiche Play Store)
et `FIREBASE.md` (notifications push, identifiant Android `tn.houmti.app`).

## Héberger l'application web sur Firebase
1. Installer Firebase CLI (`npm install -g firebase-tools`), puis se connecter : `firebase login`.
2. Associer le projet Firebase : `firebase use --add` (choisir le projet existant).
3. Construire la version web en passant l'URL Supabase et la clé publishable/anon :
   ```powershell
   flutter build web --release --dart-define=SUPABASE_URL=https://VOTRE-PROJET.supabase.co --dart-define=SUPABASE_ANON_KEY=VOTRE_CLE_PUBLISHABLE
   ```
4. Publier : `firebase deploy --only hosting`.

La configuration `firebase.json` publie `build/web` et redirige les routes vers `index.html`.
Si Firebase Hosting n'a pas encore été activé pour le projet, l'activer dans la console Firebase avant le premier déploiement.
Ne jamais utiliser la clé `service_role` dans l'application web.

### Installer Houmti comme une application
Après le déploiement sur Firebase Hosting (HTTPS), ouvrir le site dans Chrome. Sur ordinateur, utiliser l'icône d'installation dans la barre d'adresse ou le menu ⋮ > **Installer Houmti**. Sur Android, ouvrir le menu ⋮ > **Installer l'application** ou **Ajouter à l'écran d'accueil**. Sur iPhone/iPad, ouvrir le site dans Safari, toucher **Partager**, puis **Sur l'écran d'accueil**.
