# Notifications push (Firebase) — mise en place

## A. Firebase (console.firebase.google.com)
1. Ajouter un projet « ICI TUNISIE » (Google Analytics : désactivé).
2. Icône Android : nom du package `tn.houmti.app`, puis télécharger `google-services.json`.
3. Dans `google-services.json`, relever : `current_key` (API key), `mobilesdk_app_id` (App ID), `project_number` (Sender ID), `project_id` (Project ID).
4. Paramètres du projet > Comptes de service > « Générer une nouvelle clé privée » (fichier JSON, à garder secret).

## B. GitHub > Settings > Secrets and variables > Actions
`FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_SENDER_ID`, `FIREBASE_PROJECT_ID`.

## C. Supabase
1. Edge Functions > Deploy a new function > Via editor : nom `push`, coller `supabase/functions/push/index.ts`, Deploy.
   Dans les réglages de la fonction : désactiver « Verify JWT » (la base l'appelle avec un mot secret).
2. Edge Functions > Secrets : `FCM_SERVICE_ACCOUNT` (tout le contenu du fichier JSON de l'étape A4) et `PUSH_SECRET` (un mot secret).
3. SQL Editor : exécuter `019_push.sql`, puis :
   ```sql
   insert into public.push_config (id, function_url, secret)
   values (1, 'https://VOTRE-PROJET.supabase.co/functions/v1/push', 'LE-MEME-MOT-SECRET')
   on conflict (id) do update set function_url = excluded.function_url, secret = excluded.secret;
   ```

## D. Application
Renvoyer `lib`, `supabase`, `pubspec.yaml` et `.github/workflows/build-apk.yml`, puis installer le nouvel APK.
Au premier lancement, accepter les notifications.
