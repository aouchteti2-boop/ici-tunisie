-- 088 : dossier public « downloads » pour l'APK Android téléchargeable depuis lena.tn
-- (Firebase Hosting gratuit refuse les fichiers .apk). Lecture publique, écriture réservée au serveur
-- (fonction apk-upload, appelée par GitHub Actions avec un mot secret).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('downloads', 'downloads', true, 52428800, array['application/vnd.android.package-archive'])
on conflict (id) do update set public = true, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;
