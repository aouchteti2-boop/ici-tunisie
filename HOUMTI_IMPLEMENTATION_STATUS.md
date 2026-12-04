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
| 3 — Flash, Trust, Deals | Quantité limitée, partage, badges calculés, stock « à confirmer », comparaison de prix, retour en stock | ✅ Fait (054) |
| 4 — Daily + Points | Page du jour (contenu réel), portefeuille de points | ✅ Fait (054) |
| 5 — SOS | Parcours urgent dédié + avertissement 190 / 197 / 198 | ✅ Fait (054) |
| 6 — Recherche intelligente | Reportée (décision : rester sans IA payante) | ⏸️ Reportée |
| 7 — Admin + anglais | Statistiques, modération Live, campagnes, traduction EN | ✅ Fait (054 + app en anglais ; admin web reste FR / AR) |
| 8 — Tests complets | Nouveau plan de test 4 rôles, tests SQL, revue sécurité | ✅ Tests SQL + tests Flutter + revue sécurité ; tests sur téléphone à faire par Yassine |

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

## Phases 3, 4, 5, 7, 8 (fait le 30/11)
Migration **054_phases_3_4_5_7** (prod), testée sur base locale (`supabase/tests/054_phases_3_4_5_7_test.sql`).

- **Flash** : `flash_offers.quantity / sold`, `create_flash_offer(…, p_quantity)`, la commande compte les pièces vendues et refuse au-delà, « Plus que N pièces » sur la fiche flash, Daily et carte. Partage WhatsApp / copier (`shareText`).
- **Confiance** : `pro_trust()` calcule les badges (vérifié, très bien noté, fiable, répond vite, actif, nouveau, +1 an). Affichés sur la fiche (`TrustBadges`), avec l'explication de chaque badge.
- **Deals** : `compare_prices()` (même produit dans le gouvernorat, moins cher d'abord) → bouton « Comparer » sur chaque produit + encadré dans la vente flash.
- **Retour en stock** : `stock_alerts`, `toggle_stock_alert`, déclencheur `back_in_stock` → notification. Bouton « Prévenez-moi » quand le produit est épuisé.
- **Daily** : `my_daily()` (mes RDV du jour, flash, promos, Live 24 h, nouveaux commerces, points) → écran « Houmti Daily » + carte sur l'accueil.
- **Points** (par boutique) : `my_points()` → écran « Mes points » (profil + Daily).
- **SOS** : `sos_candidates`, `create_sos_request` (5 pros max de la catégorie dans le gouvernorat, « en ligne » d'abord, urgence = urgent, notification `sos_request`). Écran SOS avec 190 / 197 / 198 en haut. Bouton rouge sur l'accueil.
- **Admin** : `admin_stats` (onglet Statistiques, graphiques par jour), `admin_campaigns` + `admin_send_campaign` (onglet Campagnes, admin principal seulement, 1 campagne / 10 min).
- **Anglais** : `lib/core/l10n_en.dart` (1354 textes), choix « English » à l'accueil et dans le profil. Le serveur garde fr / ar (les notifications push d'un utilisateur anglais arrivent en français).
- Notifications : `back_in_stock`, `sos_request`, `campaign` (app + push v23).
- Tests : `test/l10n_test.dart` ; revue sécurité Supabase : aucune nouvelle alerte.

### Limites connues
- Une commande flash annulée ne rend pas la pièce au stock flash.
- Comparaison de prix par mots du titre (pas d'IA) : peut rater des produits écrits autrement.
- Admin web : pas encore en anglais.

## Finitions (055 + 056, 30/11)
- **Chat** : photos dans le chat boutique, bouton « Bloquer » (les deux sens, pour les devis et les boutiques), une seule liste « Messages » (devis 🛠️ + boutiques 🛍️).
- **Récompenses des boutiques** (points par boutique) : le commerçant crée ses récompenses (Réglages boutique → Récompenses fidélité) et saisit le code du client ; le client échange ses points depuis la fiche de la boutique et retrouve ses codes dans Mes points → Mes codes. Code valable 30 jours (sinon points rendus). Points perdus après 12 mois sans activité, avec préavis 30 jours (tâche `houmti-loyalty`).
- **Stock « À confirmer »** (état `unknown`).
- **Flash** : photo propre à l'offre ; écran « toutes les ventes flash » avec filtre par catégorie (depuis Daily).
- **Daily** : produits du jour (le commerçant en choisit 3 max, menu ⋮ d'un produit), « dernier jour aujourd'hui », centres d'intérêt mis en avant.
- **Express** : budget facultatif dans la demande de devis ; « Qui a ce produit ? » (le client demande, les commerces de sa zone répondent pendant 24 h).
- **Trust** : date d'expiration des documents du dossier + rappel 30 jours avant (tâche `houmti-document-expiry`) ; photo dans les avis.
- **Profil** : centres d'intérêt, confidentialité (cacher mon nom dans les commentaires, pas de campagnes).
- **Carte** : badge « Vérifié » sur les fiches.
- **Admin** : clients actifs (jour / 7 j / 30 j), vue des points et récompenses, admin en anglais (FR / AR / EN).
- **Notifications** : push en anglais pour les comptes en anglais (v24) ; nouveaux types `reward_*`, `points_expiring`, `product_ask*`, `document_expiring`.

## Retours du 30/11 (soir)
- **Houmti Live dans la barre du bas** : client = Accueil · Promos · Live · Mes demandes · Favoris · Profil ; pastille avec le nombre de nouvelles publications de la 7ouma depuis la dernière visite (mise à jour toutes les 2 min).
- **Pro / commerçant** : l'onglet Promos est remplacé par **Live**, qui contient Ma 7ouma · Suivis · Mes publications · **Mes promos** (mêmes fonctions qu'avant).
- **Commande en 3 gestes** (migration 057) : Accepter → Prête → Terminée, retrait ou livraison ; plus d'étapes « préparation », « récupérée », « en route ».

## 1er décembre 2026
- **Nettoyage (058)** : 34 anciennes tables jamais utilisées par l'app et 37 fonctions mortes supprimées,
  après copie dans le schéma privé `backup_20261201` (on peut tout remettre). Tâche planifiée des réservations retirée.
  Gardées : commerce_branches, commerce_drivers, commerce_pickup_slots, offline_sync_queue.
- **Photos orphelines** : 87 fichiers (133 Mo) qu'aucune fiche ne référence plus, déplacés vers le bucket privé
  `orphans-backup-20261201` (liste dans `backup_20261201.storage_orphans`). Les fichiers de moins de 2 jours sont ignorés.
  Après vérification (30 jours conseillés), on peut vider ce bucket dans Supabase → Storage.
  La fonction temporaire `storage-cleanup` (protégée par PUSH_SECRET) peut être supprimée.
- **Thème rouge** : tout le vert / vert citron devient rouge (#E53139, un peu plus foncé à la demande), texte blanc sur les boutons ;
  erreurs en rouge très foncé (#8E1219) pour rester différentes. Logo, icônes, illustrations des catégories, splash web
  et couleur des notifications Android recolorés.
- **Boutons illustrés** : `lib/core/art.dart` (ArtIcon / ArtTile) : chaque bouton de liste (profil, réglages pro,
  activité pro, suivi, partage…) a une image (illustration Houmti ou image couleur sur tuile pastel).
- **Live (client)** : « Houmti Daily », « Qui a ce produit ? », « SOS » et « Mes centres d'intérêt » sont en haut
  de l'onglet Live (Ma 7ouma) ; retirés de l'accueil (sous les promos) et du profil.
- **Encore plus d'images** : barre du bas (🏠 🏷️ 📣 🧾 ❤️ 👤), boutons ronds du haut (panier, messages, notifications),
  « Comment ça marche », onglets de « Mon espace » : tout est en images (ArtGlyph / ArtIcon).

## 1er décembre 2026 (nuit) — réorganisation
- **Icône du téléphone** : fond noir, H blanc, petite touche rouge (web, Android, App Store). Dans l'app : H noir + rouge (blanc + rouge en thème sombre).
- **Client** : barre du bas = Accueil · Live · Mes demandes · Profil. Promos et Favoris sont des onglets de Live.
  Daily, « Qui a ce produit ? », SOS et Mes centres d'intérêt sont revenus sur l'accueil (raccourcis illustrés).
- **Maps** : le bouton « Carte » devient « Maps » avec une image de carte + épingle (assets/brand/maps.png).
- **Plus de vert** : badges, WhatsApp, fonds de catégories, ✅ → ✔️.
- **Pro / commerçant** : « Je suis en ligne » + « Mes offres flash » en haut de Live ; l'accueil garde « À faire » et
  « Mon activité » avec **Questions des clients** (nombre sans réponse) et Récompenses.
- **Notifications regroupées par endroit** (conversation, commande, réservation, demande, question, boutique) :
  dans l'app une carte par endroit (la plus récente en haut, les précédentes dessous) ; sur le téléphone une notification
  par endroit (tag), qui se remplace et liste les précédentes non lues dessous. Fonction push v26.
- Parcours SQL 1 à 4 rejoués sur la base locale : commande, livraison, réservation, devis, annulations, avis, chat, promos,
  abonnement, factures, paiement : tout passe.
- CI : APK gardés 3 jours, AAB 7 jours (stockage GitHub Actions).
- **Icônes web renommées** (icons/houmti-icon-*.png, houmti-apple-icon.png, manifest?v=2) : l'iPhone gardait l'ancienne icône en cache.
- **Messages** : les notifications de messages (devis + boutiques) ne sont plus dans la cloche, seulement sur le bouton Messages ;
  migration 059 : ouvrir une discussion boutique la marque « lue ».
- **Raccourcis pro / commerçant** (pro_shortcuts.dart) : « Mes raccourcis » + bouton « + » sur l'accueil (Livraison, Produits,
  Horaires, Promos, Factures, Statistiques…), appui long pour retirer, enregistré sur le téléphone.
- **La zone choisie décide de tout (060)** : promos, offres flash, « Qui a ce produit ? », Maps, Live, Daily, recherche :
  tout suit le gouvernorat + la délégation choisis (pro_in_zone = installé ou dessert la zone). Le GPS ne sert plus
  qu'aux distances quand aucune zone n'est choisie (sinon on prend le centre de la zone : LocationController.center()).
  Changer de zone recharge aussi la page Promos (qui a maintenant le sélecteur de zone).
- **« Qui a ce produit ? » ciblé (061)** : la question part seulement aux commerces qui ont le produit dans leur catalogue
  ou dont le métier correspond (mots par catégorie dans category_keywords, FR / derja / arabe) ; sinon épiceries,
  supérettes, autres commerces. Jamais chez un coiffeur, un lavage auto… (catégories sans commandes). Les cibles sont
  gardées dans product_ask_targets : chaque commerçant ne voit que les questions qui lui ont été envoyées.
- **Historique pour tous (061)** : commerçant et pro ont aussi la poubelle + « Tout effacer » sur ce qui est terminé
  (commandes, réservations, rendez-vous, demandes de devis refusées / fermées = 'assignment'). Rien n'est supprimé chez l'autre.
- **Mes raccourcis** déplacés sous « Mon activité », mêmes cartes (2 par ligne), petit « + ».

## Audit avant lancement (1er décembre 2026)
- Migrations 020 → 062 toutes présentes en production (supabase/verifier_migrations.sql).
- 7 tâches planifiées actives, aucune erreur sur 7 jours (houmti-loyalty et houmti-document-expiry : premier passage cette nuit).
- Sécurité : RLS partout, aucune table ouverte, buckets privés pour documents / chat / demandes ; fonctions internes non
  utilisées fermées (062). Reste : activer « Leaked password protection » (Supabase → Authentication → Passwords).
- Vitesse (062) : 86 règles RLS optimisées (auth.uid() une fois par requête), 68 index ajoutés sur les clés étrangères.
- **Bug trouvé : 0 téléphone enregistré pour les notifications.** Le secret GitHub FIREBASE_WEB_API_KEY avait été collé
  avec `",` à la fin → la clé était invalide dans la version web. La CI nettoie maintenant les clés (web, APK, AAB).
  Il faut que chacun rouvre l'app et appuie sur « Activer les notifications » (iPhone : depuis l'écran d'accueil).
- Parcours rejoués sur une copie locale après 062 : commande, livraison, réservation, devis, annulations, avis, chat,
  promos, abonnement, factures, paiement, fidélité, flash, questions produit : tout passe.
- Données de test encore en production : 8 comptes, 10 commandes, 6 réservations, 3 demandes (à effacer avant le lancement
  si le propriétaire le demande).

## Nouvelle charte (1er décembre 2026, midi)
- Couleurs : **bordeaux #6D1F37**, **crème #FFF8E8**, **gris #898989**, **blanc** (AppColors.accent / cream / grey).
  Apparence par défaut : crème (le noir reste au choix dans Profil). Erreurs en rouge vif #D92D20 pour rester distinctes.
- Logo : H noir + bordeaux (fond clair), blanc + vin clair (thème noir) ; icône du téléphone : fond bordeaux, H blanc,
  trait crème ; écran d'ouverture web bordeaux avec logo blanc / crème.
- Illustrations des catégories, image Maps, visuels du store, admin web et couleur des notifications Android recolorés.

## Actualité qui se renouvelle + place (063)
- Tâche houmti-cleanup (02:45) : Live > 30 jours, flash finies > 3 jours, promos finies > 7 jours, questions produit
  expirées > 7 jours, favoris orphelins, jours d'activité > 400 jours ; photos plus utilisées (> 2 jours) effacées du
  Storage par storage-cleanup (même secret que push), sauvegarde du 1er décembre effacée après 30 jours.
  Jamais effacés : commandes, réservations, factures, paiements, avis, messages.
- Notifications : déjà effacées après 30 jours (houmti-purge-notifications).
- Photos allégées avant l'envoi (lib/core/image_shrink.dart, paquet image) : 1600 px max, JPEG 80 → ~200-400 Ko au lieu
  de 3-8 Mo ; on accepte maintenant jusqu'à 20 Mo à l'origine.
- Live : bouton « Nouvelles publications (n) » en haut du fil quand il y a du neuf ; rappel « 30 jours » dans le formulaire.

## Refonte visuelle « style Apple » (1er décembre 2026, après-midi)
- Thème : courbes partout (champs 18, cartes 22, fenêtres et feuilles 28, boutons en pilule), transitions iOS (glissement)
  sur tous les appareils, flèche de retour iOS, onglets avec soulignement arrondi, interrupteurs iOS, titres resserrés.
- Icônes style Apple (paquet cupertino_icons) : ~230 icônes remplacées (lib, `Icon(Icons.x)` → `CupertinoIcons.y`) ;
  les tuiles illustrées (ArtIcon / ArtTile) gardent leurs images.
- Verre dépoli : lib/core/glass.dart (Glass, GlassNavBar, brandGradient). Barre du bas flottante en verre, arrondie.
- Boutons du haut (panier, messages, notifications) : sans cercle rose, icônes fines + pastille bordeaux.
- Visite guidée à la première connexion (lib/core/guided_tour.dart) : voile sombre + « trou » arrondi qui glisse sur chaque
  onglet / bouton, carte en verre, Passer / Suivant ; client et pro ont leurs propres étapes ; « Revoir la visite guidée »
  dans Profil → Aide. Mémorisée par compte sur le téléphone (houmti_tour_done_<uid>).
- Profil refait : en-tête en dégradé bordeaux (photo / initiales, rôle, téléphone, « membre depuis »), 3 raccourcis en verre
  (client), groupes arrondis façon Réglages iPhone (Mon compte, Préférences, Aide), infos personnelles dans une feuille
  qui glisse du bas. Mêmes enregistrements qu'avant (profiles : prénom, nom, téléphone, langue).
- Accueil client : carte « Commerces » en dégradé bordeaux avec ombre.

## Style Apple partout + YouTube (1er décembre 2026, 16 h)
- ArtIcon = tuile d'icône iOS (symbole blanc fin sur carré arrondi coloré, couleurs système iOS sans vert : bleu, indigo,
  violet, rose, rouge, orange, jaune, turquoise, gris, marron + bordeaux de la marque). Les tuiles emoji de l'accueil pro
  et les icônes des notifications passent au même style. appleGlyph() convertit les icônes Material restantes.
- Icône Maps animée (épingle bordeaux qui saute avec son ombre, fond assets/brand/maps_bg.png) partout où il y a Maps.
- Logo animé (ShinyLogo) : respiration + reflet lumineux toutes les ~4 s (barre du haut, écran d'ouverture, profil).
- Transparence : l'accueil passe sous la barre du bas en verre (extendBody) ; les listes des onglets ajoutent la hauteur
  de la barre en bas (MediaQuery.paddingOf(context).bottom) pour que rien ne soit caché.
- Style YouTube : puces de filtre grises arrondies (la choisie en foncé), cartes Live = grande vignette 16:9 (photo ou
  dégradé bordeaux avec le titre), étiquette du type en bas à droite, avatar + titre + « boutique · il y a 2 h · ♥ »,
  menu ⋮, actions en pilules grises (J'aime, commentaires, suivre, enregistrer).

## 2026-12-01 — White + red
- Palette: white bg, red accent #E62117, greys #F2F2F2/#E5E5E5/#606060, text #0F0F0F; dark mode #0F0F0F/#1C1C1C/#272727. Cream removed everywhere (app, web splash, manifest, admin, illustrations, Maps icon).
- Logo: red H on white in the app, white H on red; phone/PWA icon = red square + white H (files houmti-v4-*).
- All icons switched from CupertinoIcons to Material rounded icons (font always bundled) — fixes invisible SOS/Daily icons. cupertino_icons dependency removed.
- push function: color updated to #E62117 in the repo (deploy with the next push change).
- Theme follows the phone by default (Profile → Appearance: Auto / Light / Dark), switches live when the phone changes.
- Full red / white / black: icon tiles are red or black only (glass shine on top), stars red, "pending" grey, verified badge red,
  category backgrounds light red / light grey, map "me" dot black, deals badges red/black.
- Glass top bars on every screen (GlassAppBar: blur + translucent white/black + thin line), glass bottom bar, glass tour card.

## Monochrome (1er décembre 2026, soir)
- Palette monochrome (noir / blanc / gris) qui suit le téléphone ; petite touche de rouge #E62117 : pastilles,
  SOS / favoris, LIVE, fenêtres du logo. `MonoColor` (theme.dart) : couleur « const » qui donne la version claire ou sombre
  au moment du dessin (comme CupertinoDynamicColor), donc AppColors.accent / onAccent / green restent utilisables partout.
- Logo : H noir (blanc en sombre) avec les 4 fenêtres rouges ; icône du téléphone noire, H blanc, fenêtres rouges (houmti-v5-*).
- Illustrations des catégories et Maps en niveaux de gris ; splash web, manifest, admin noirs.
- Icônes « pro » : tuiles sobres (gris clair / graphite), symbole fin noir ou blanc ; rouge seulement pour SOS / favoris.
- Accueil client : grande carte de la 7ouma (ExploreView intégrée, ~62 % de l'écran) + bouton Plein écran ;
  la page arrête de défiler pendant qu'on touche la carte.
- Connexion / inscription refaites : logo, grand titre, champs avec icônes, œil pour le mot de passe, remplissage auto,
  choix Client / Pro en deux cartes, prénom + nom côte à côte, règles du mot de passe, lien « Lire » les conditions.
- Bouton « Activer les notifications » sur l'accueil (client + pro) tant que l'appareil n'est pas enregistré, avec l'erreur exacte.

## Livreurs (064 + 065, 1er décembre 2026, soir)
- Nouveau rôle `driver` (inscription : 3e carte « Livreur »). Fiche : véhicule, zone (gouvernorat + délégation facultative),
  prix de base, présentation, CIN + permis (bucket privé driver-documents). Validation par l'admin (onglet Livreurs).
- Client / commerçant : tuile « Livreurs » (raccourcis de l'accueil) → livreurs de la zone (en ligne d'abord, note,
  nombre de livraisons, prix) : Appeler, WhatsApp, Demander. « Demander à tous les livreurs » = diffusion aux livreurs
  en ligne de la zone (le premier qui accepte la prend, 45 min de validité). Commerçant : bouton « Appeler un livreur
  Houmti » dans une commande en livraison (le nom / téléphone du livreur s'ajoutent à la commande quand il accepte).
- Livreur : interrupteur en ligne, gains (jour / 7 j / 30 j), courses disponibles (accepter / refuser), en cours,
  Récupéré → Livré, annulation avec motif, historique. Téléphone du demandeur visible seulement après acceptation.
- Avis 1-5 sur le livreur après livraison. Notifications delivery_* / driver_* (app + push v28).
- Paiement en direct (espèces), Houmti ne prend pas de commission.
- Sonnerie « vieux téléphone » qui se répète + vibration (30 s max, jusqu'à ce qu'on touche la bannière) pour :
  nouvelle commande, réservation, demande, SOS, course (application ouverte).
- Thème : gris iOS (moins noir) ; puces de la carte façon Google Maps ; bouton Maps retiré de l'accueil client.
- Tests : supabase/tests/065_livreurs_test.sql (base locale) : tout passe.

## Livraisons + (066, 1er décembre 2026, nuit)
- Position du livreur en direct (toutes les 20 s pendant une course acceptée / récupérée) : carte avec départ, arrivée et livreur
  pour le demandeur et pour le client d'une commande liée (« Suivre le livreur » dans la commande).
- Adresses sur la carte (épingle au centre) → distance et prix conseillé (base + prix au km, réglables dans l'admin → Paramètres).
- Course « Plus tard » (jusqu'à 14 jours), affichée « Prévue le … » chez les livreurs.
- Code de remise à 4 chiffres (vu par le demandeur et le client, jamais par le livreur) obligatoire pour « Livré »,
  sinon photo de remise (bucket privé delivery-proofs), visible par le demandeur.
- Commission Houmti (% réglable, 0 par défaut) : calculée à chaque livraison ; admin → Livreurs : commissions à encaisser
  + « Marquer réglé » ; le livreur voit ce qu'il doit.
- Le livreur note le demandeur (client ou commerce) ; la note est affichée aux livreurs sur les courses.
- Admin → Livreurs : chiffres 30 jours (commandes, courses, livrées, livreurs validés / en ligne) et tableau par gouvernorat.
- Livreur mis hors ligne automatiquement après 3 h sans activité (tâche houmti-drivers-offline).
- Raccourcis de l'icône (appui long, version installée) : Appeler un livreur, Mes commandes, Mes courses.
- Sonnerie urgente remplacée par une sonnette de comptoir (« ding ding » de réception).
- Tests : supabase/tests/066_livraison_plus_test.sql (base locale).

## Audit + livraisons complètes (067 + 068, 1er décembre 2026, nuit) — appliquées en production
- 067 : code de remise limité à 5 essais (puis photo obligatoire), expiration « aucun livreur » + rappel 30 min des courses planifiées
  (tâche houmti-deliveries toutes les 10 min), envoi de pièces réservé aux livreurs, fonctions internes fermées, search_path fixé.
- 068 : discussion livreur ↔ demandeur dans l'app (réponses rapides), signaler un problème (7 motifs) + réponse de l'admin,
  livreur suspendu / supprimé → ses courses annulées et les demandeurs prévenus, onglet admin « Courses » (liste, détail,
  discussion, problèmes, photo de remise), date d'expiration du permis (rappel 30 j, hors ligne si expiré), plafond de prix
  (3 × prix conseillé + 10 DT), « Mes adresses » dans la demande de course.
- push v29 : textes delivery_expired / reminder / message / issue_resolved / driver_license_expiring.
- Restent côté propriétaire : Leaked password protection, SMTP (Resend / Brevo), sauvegardes (plan Pro), Konnect.

## À la une + niveaux livreurs (069, 3 décembre 2026)
- Admin → fiche d'un pro approuvé → « Mettre à la une » : Accueil (rangée « À la une ») ou haut des recherches, zone
  (ou toute la Tunisie), nombre de jours, montant payé, note. Liste des mises en avant en haut de l'onglet Professionnels
  avec « Arrêter ». Toujours étiqueté « Sponsorisé » dans l'app. Payé hors ligne (pas de paiement en ligne pour l'instant).
- Livreurs : niveaux Nouveau / Bronze (5 livraisons) / Argent (30 + 4,5★) / Or (100 + 4,7★). Annuaire trié par niveau ;
  s'il y a un livreur Or / Argent en ligne dans le gouvernorat, les autres voient les courses diffusées 2 min après.

## 070 — Commandes régulières + commandes de groupe, nouveau logo
- **Commandes régulières (A)** : depuis une commande terminée → « Commander régulièrement » (jours + heure). Écran « Mes commandes régulières » (pause, sauter la prochaine, modifier, supprimer). Cron `houmti-recurring-orders` (5 min) passe la commande via `create_commerce_order`; 3 échecs → pause. Notifs `recurring_order_placed/failed`.
- **Commandes de groupe (B)** : panier → « Commande de groupe » (code 6 caractères, lien `?group=CODE`, 30 min → 4 h, 15 pers. max). Chacun ajoute son panier, l'organisateur passe une seule commande (`group_order_combined` → checkout → `group_order_attach`), chacun reçoit sa part (+ livraison partagée). Notifs `group_order_joined/placed/cancelled`. Accès : haut de « Mes commandes » et panier vide (« Rejoindre avec un code »).
- **Logo v6** : H animé (piliers, toit, fenêtres, swoosh) dessiné en Flutter (`lib/core/houmti_logo.dart`), splash SVG animé, icônes PWA/Android régénérées (houmti-v6-*).
- Carte de l'accueil client réduite (34 % de l'écran, 240–320 px) pour défiler facilement.
- Push v30 : textes des nouvelles notifications.

## 071 — Vérification de bout en bout + 2 corrections
- Test `supabase/tests/e2e_complet.sql` : 165 étapes (client, commerçant, pro, livreur, admin, sécurité) → 165 PASS.
- Corrigé : une commande livrée par un livreur Houmti restait « acceptée » → suit maintenant la course (récupérée → terminée + points).
- Corrigé : les pièces d'une offre flash reviennent quand la commande est annulée ou refusée.

## 072 — « Quartier + » : 16 nouveautés (4 décembre 2026)
- **Client** : paniers de la semaine (couffin), commande cadeau (destinataire + message), précommande / heure souhaitée (iftar, pain du matin), mode Ramadan / Aïd (bandeau + compte à rebours de l'iftar calculé pour la zone + produits « Spécial Ramadan / Aïd », activé par l'admin → Paramètres), liste de courses partagée (code, famille, envoi à une boutique dans Messages), « Ouvert maintenant » (500 m / 1 km / 2 km, temps à pied, heure de fermeture), alertes baisse de prix (📉 sur un produit).
- **Commerce** : happy hours (remise auto par jours / heures, bandeau rouge, prix réduit au panier et au serveur), packs entre voisins (proposer → le voisin accepte), carnet de crédit « kridi » (clients, achats / remboursements, plafond, le client voit son solde s'il a un compte avec ce numéro), événements (abonnés prévenus, inscriptions, places).
- **Pro** : contrats d'entretien (demande client → acceptation + prix, rappel 3 jours avant, « visite faite » → prochaine date), avant / après dans les photos (curseur), prestations à prix fixe réservables directement (sans devis).
- **Livreur** : 9adhia (liste + budget, le livreur envoie le montant + photo du ticket, total = ticket + course), carte des commandes (zones de demande, sans données personnelles).
- Accès : accueil client → « Quartier + » ; pro / commerçant → Mes raccourcis (+) : Happy hours, Kridi, Packs, Mes événements, Entretien.
- Tâche planifiée `houmti-maintenance` (07:20). Push v31. Test bout en bout : 224 / 224.

## 073 — Audit livreurs (4 décembre 2026)
- La délégation n'exclut plus : un livreur couvre tout son gouvernorat (sa délégation passe en premier). Avant, un client d'une autre délégation ne voyait aucun livreur et le livreur ne recevait pas les courses diffusées.
- Prix de course obligatoire (sinon prix conseillé calculé avec la carte ; refus clair si ni prix ni carte).
- Course acceptée / récupérée depuis plus de 3 h : livreur et demandeur prévenus une fois (`delivery_stale`).
- Gains « aujourd'hui » du livreur à l'heure de Tunis.
- App : carte « Activer les notifications » en haut de l'accueil livreur (0 téléphone livreur enregistré en production).
- Test bout en bout : 233 / 233.

## 074 — Suivi du livreur en temps réel (4 décembre 2026)
- Le téléphone du livreur lit le GPS en continu et diffuse sa position **chaque seconde** sur un canal Realtime privé `delivery:<course>` (règles sur realtime.messages : envoi = livreur de la course en cours, lecture = livreur, demandeur, client de la commande).
- Points enregistrés par lots toutes les 5 s (`delivery_track`, `delivery_track_push`) : le trajet réel s'affiche en bleu, même en ouvrant la carte en cours de route ; secours automatique (relecture toutes les 4 s) si le temps réel est coupé. Points effacés après 30 jours (`houmti-track-cleanup`).
- Client : marqueur animé en douceur entre les positions, flèche tournée dans le sens de la route, caméra qui suit (bouton « Suivre »), bandeau « En direct · à l'instant · 32 km/h », durée restante recalculée tous les 150 m / 30 s.
- Limite : sur la version web (PWA), le navigateur ne donne pas la position quand l'écran du livreur est éteint ou l'onglet en arrière-plan ; l'APK Android suit tant que l'application est ouverte.
- Test bout en bout : 242 / 242.

## 075 — Livraison avancée (4 décembre 2026)
1. **Suivi écran verrouillé (APK Android)** : service au premier plan de geolocator (notification permanente « Houmti · course en cours », verrou de veille) ; permissions FOREGROUND_SERVICE, FOREGROUND_SERVICE_LOCATION, WAKE_LOCK ajoutées dans les workflows APK / AAB. La PWA reste limitée par le navigateur.
2. **Alertes d'approche** : colis récupéré + à 600 m de l'arrivée → « Votre livreur arrive dans ≈ N min » ; à 80 m → « Votre livreur est arrivé · code de remise » (au client de la commande, sinon au demandeur ; une seule fois chacune).
3. **Lien de suivi partageable** : bouton « Partager le suivi en direct » → `web/track.html?t=…` (carte Leaflet, sans compte, sans téléphone / adresse / code ; position toutes les 2 s, expire 1 h après la livraison).
4. **Rejeu admin** : Courses → détail → « Rejouer le trajet » (carte, curseur, lecture, vitesse, km, durée).
5. **Dispatch intelligent** : course immédiate avec point de départ et plus de 3 livreurs en ligne → d'abord les 3 plus proches (position GPS de moins de 15 min, envoyée par le livreur en ligne toutes les 30 s), puis tous les autres après 60 s (tâche `houmti-dispatch` toutes les 15 s) ou dès que les 3 ont refusé. Badge « Vous êtes parmi les plus proches · 800 m de vous ».
6. **Arrivée selon la vitesse réelle** : moyenne sur les 3 dernières minutes de trajet réel (sinon temps de la route).
7. **Relevé hebdomadaire PDF** (onglet Courses du livreur) : courses, km du trajet réel, montant, commission, net.
8. **Zone de livraison dessinée** (Réglages livraison du commerce) : le client place son adresse sur la carte (obligatoire si zone) ; hors zone = refus ; la position est gardée sur la commande et sert d'arrivée au livreur Houmti.
- **Marqueur selon le véhicule** : moto, voiture, camionnette, vélo, à pied (+ petite flèche qui tourne avec le cap).
- **Faille corrigée** : un livreur d'un autre gouvernorat pouvait accepter une course diffusée (comparaison NULL dans delivery_respond).
- Test bout en bout : 268 / 268.
