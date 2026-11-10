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
