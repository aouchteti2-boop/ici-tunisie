# Houmti — Mise en ligne (M12)

## 1. Supabase
1. SQL Editor : exécuter `022_security_m12.sql` (sécurité + 2FA admin + suppression de compte).
2. Après les migrations jusqu'à `032_operations_language_security.sql`, exécuter `033_hard_delete_user_accounts.sql` pour activer la suppression définitive des données du compte.
3. Edge Functions > Deploy a new function > Via editor : nom `delete-account`, coller `supabase/functions/delete-account/index.ts`, Deploy.
   « Verify JWT » peut rester désactivé (la fonction vérifie elle-même la connexion).
4. Authentication > Sign In / Providers > Multi-Factor : vérifier que « TOTP » est activé (il l'est par défaut).
5. Site admin : à la prochaine connexion, scanner le QR code avec Google Authenticator, puis taper le code.
   Si un admin perd son téléphone (SQL Editor) :
   `delete from auth.mfa_factors where user_id = (select id from auth.users where email = 'admin@exemple.com');`

## 2. GitHub
1. Renvoyer `lib`, `assets`, `supabase`, `admin`, `docs`, `store`, `pubspec.yaml`.
2. Remplacer `.github/workflows/build-apk.yml` et ajouter `.github/workflows/build-aab.yml`.
3. Secrets (Settings > Secrets and variables > Actions) : `UPLOAD_KEYSTORE_BASE64`, `UPLOAD_STORE_PASSWORD`,
   `UPLOAD_KEY_PASSWORD`, `UPLOAD_KEY_ALIAS` (voir le fichier HOUMTI_CLE_SIGNATURE.txt, à garder secret).
4. L'identifiant Android devient `tn.houmti.app` : désinstaller l'ancienne application avant d'installer le nouvel APK.

## 3. Politique de confidentialité (obligatoire)
1. E-mail de support : aouchteti2@gmail.com (déjà dans `web/privacy.html` et `docs/privacy.html`).
2. Créer un dépôt GitHub PUBLIC `houmti-legal`, y déposer `privacy.html` renommé en `index.html`.
3. Settings > Pages > Branch : main > Save. L'adresse ressemble à `https://VOTRE-NOM.github.io/houmti-legal/`.

## 4. Google Play
1. Créer un compte développeur (25 $ une seule fois) : play.google.com/console.
2. Créer l'application « Houmti – حومتي », gratuite, catégorie Style de vie.
3. GitHub > Actions > « Build AAB (Google Play) » > Run workflow, télécharger `houmti-google-play-aab`.
4. Test interne : créer une version, envoyer `app-release.aab` (Play App Signing : accepter).
5. Fiche : textes et images du dossier `store/`, captures d'écran depuis le téléphone, lien de confidentialité,
   lien de suppression de compte (`…/houmti-legal/#suppression`), questionnaire « Sécurité des données ».
6. Nouveau compte développeur personnel : 12 testeurs pendant 14 jours avant la production (règle Google).
