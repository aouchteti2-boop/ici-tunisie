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
