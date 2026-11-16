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

## M12 — Sécurité et publication
Voir `PUBLICATION.md` (2FA admin, suppression de compte, signature Google Play, icône, politique de confidentialité, fiche Play Store)
et `FIREBASE.md` (notifications push, identifiant Android `tn.houmti.app`).
