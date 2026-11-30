import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Langue de l'application : arabe (RTL), français ou anglais (LTR). Le choix est mémorisé.
class L10n extends ChangeNotifier {
  L10n._();
  static final L10n i = L10n._();

  Locale locale = const Locale('fr');
  bool hasChosen = false;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final code = p.getString('lang');
    // L'anglais n'est pas encore traduit : on affiche le français
    if (code == 'ar' || code == 'fr' || code == 'en') {
      locale = Locale(code == 'en' ? 'fr' : code!);
      hasChosen = true;
    }
  }

  Future<void> set(String code) async {
    locale = Locale(code);
    hasChosen = true;
    final p = await SharedPreferences.getInstance();
    await p.setString('lang', code);
    notifyListeners();
  }

  String t(String key) {
    final v = _s[key];
    if (v == null) return key;
    return locale.languageCode == 'ar' ? v[1] : v[0];
  }
}

String tr(String key) => L10n.i.t(key);

// clé: [français, arabe]
const Map<String, List<String>> _s = {
  'pickup_sub': ['Je passe la récupérer', 'نجي نهزها'],
  'payment_method': ['Paiement', 'الخلاص'],
  'pay_cash_pickup': ['Au retrait', 'كي نهز الطلبية'],
  'pay_cash_delivery': ['À la livraison', 'كي توصل الطلبية'],
  'pay_cash_sub': ['En espèces, sur place', 'كاش، في البلاصة'],
  'pay_online': ['Payer en ligne', 'خلاص عبر الأنترنت'],
  'soon': ['Bientôt', 'قريبا'],
  'pay_cash_hint': ['Pour le moment, vous payez au retrait ou à la livraison.', 'توا الخلاص يكون كي تهز الطلبية ولا كي توصلك.'],
  'payment_paid': ['Payé ✅', 'تخلّص ✅'],
  'payment_refunded': ['Remboursé', 'ترجّع'],
  'payment_none': ['Aucun paiement', 'ما فماش خلاص'],
  'payment_to_pay': ['À payer :', 'للخلاص:'],
  'payment_paid_on': ['Payé le', 'تخلّص نهار'],
  'payment_mark_paid': ["J'ai encaissé", 'قبضت الفلوس'],
  'payment_marked': ['Encaissé : ajouté à vos revenus', 'تسجّل في مداخيلك'],
  'payment_unpaid_short': ['À payer', 'للخلاص'],
  'payment_paid_short': ['Payé', 'تخلّص'],
  'pm_cash_on_pickup': ['en espèces au retrait', 'كاش كي تهز الطلبية'],
  'pm_cash_on_delivery': ['en espèces à la livraison', 'كاش كي توصل الطلبية'],
  'pm_online': ['en ligne', 'عبر الأنترنت'],
  'see_invoice': ['Voir la facture', 'شوف الفاتورة'],
  'n_commerce_order_paid': ['Paiement reçu pour votre commande', 'تم استلام خلاص طلبيتك'],
  // Houmti Now / Flash / confiance / Find
  'today_offers_title': ['🔥 Offres du jour dans votre 7ouma', '🔥 عروض اليوم في حومتك'],
  'today_offers_sub': ['Promos et ventes flash des commerces près de chez vous', 'عروض وبيع فلاش متاع المحلات القريبة منك'],
  'n_offer_nearby': ['Nouvelle offre près de chez vous', 'عرض جديد قريب منك'],
  'n_daily_digest': ['nouvelles offres dans votre 7ouma aujourd\'hui', 'عروض جديدة في حومتك اليوم'],
  'offers_nearby_switch': ['Offres de ma 7ouma', 'عروض حومتي'],
  'offers_nearby_switch_sub': ['Notification quand un commerce près de chez moi publie une offre', 'إشعار كي محل قريب مني ينشر عرض'],
  'hist_title': ['Historique', 'التاريخ'],
  'hist_delete': ['Effacer', 'امسح'],
  'hist_clear': ['Tout effacer', 'امسح الكل'],
  'hist_delete_one_title': ['Effacer de l\'historique ?', 'تمسحو من التاريخ؟'],
  'hist_delete_one_body': ['Il disparaît de votre historique. Le commerçant ou le pro garde sa trace.', 'يتمسح من التاريخ متاعك. التاجر ولا الحرفي يبقالو عندو.'],
  'hist_clear_title': ['Tout effacer ?', 'تمسح الكل؟'],
  'hist_clear_body': ['Tout ce qui est terminé ou annulé sera effacé de votre historique. Ce qui est en cours reste.', 'الكل اللي كمل ولا تبطّل يتمسح. اللي ماشي يبقى.'],
  'hist_clear_notif_title': ['Effacer toutes les notifications ?', 'تمسح الإشعارات الكل؟'],
  'hist_clear_notif_body': ['Elles seront supprimées définitivement.', 'يتمسحو نهائيا.'],
  'hist_deleted': ['Effacé ✅', 'تمسح ✅'],
  'hist_cleared': ['Historique effacé ✅', 'التاريخ تمسح ✅'],
  'budget_title': ['Mon budget', 'الميزانية متاعي'],
  'budget_intro': ['Fixez votre budget (ex. 200 DT par mois) : Houmti suit vos dépenses et vous montre ce qui reste.', 'حط ميزانيتك (مثلا 200 دينار في الشهر): حومتي يتبع مصروفك ويوريك قداش باقي.'],
  'budget_set': ['Fixer mon budget', 'حط ميزانيتي'],
  'budget_set_hint': ['Le montant que vous voulez dépenser au maximum.', 'أكبر مبلغ تحب تصرفو.'],
  'budget_amount': ['Montant', 'المبلغ'],
  'budget_p_week': ['Par semaine', 'في الجمعة'],
  'budget_p_month': ['Par mois', 'في الشهر'],
  'budget_p_total': ['Au total', 'في المجموع'],
  'budget_left': ['Il reste', 'باقي'],
  'budget_over': ['Dépassé de', 'فات بـ'],
  'budget_spent': ['Dépensé', 'صرفت'],
  'budget_add_expense': ['Ajouter une dépense', 'زيد مصروف'],
  'budget_add_expense_hint': ['Une dépense faite hors Houmti (marché, essence…).', 'مصروف عملتو برّا حومتي (سوق، essence…).'],
  'budget_expense_label': ['Pour quoi ?', 'على شنوّة؟'],
  'budget_manual': ['Ajoutée à la main', 'زدتها بيدك'],
  'budget_saved': ['Budget enregistré ✅', 'الميزانية تسجلت ✅'],
  'budget_invalid': ['Vérifiez le montant.', 'ثبّت في المبلغ.'],
  'budget_remove': ['Supprimer le budget', 'امسح الميزانية'],
  'landing_enter': ['Entrer', 'ادخل'],
  'panel_title': ['Mon espace', 'المساحة متاعي'],
  'panel_tracking': ['Mon suivi', 'المتابعة'],
  'panel_trusted': ['Confiance', 'ثقة'],
  'panel_reco': ['Recommandés', 'مقترحين'],
  'panel_empty_now': ['Personne n\'est « disponible maintenant » pour l\'instant.', 'حتى حد مش « متوفر توّا » للحظة.'],
  'panel_empty_trusted': ['Vos pros de confiance apparaîtront ici après votre première commande ou réservation.', 'الناس اللي تثق فيهم يطلعو هنا بعد أول طلبية ولا حجز.'],
  'panel_empty_reco': ['Choisissez votre zone pour voir les recommandations.', 'اختار المنطقة متاعك باش تشوف المقترحين.'],
  'choose_zone': ['Votre zone', 'المنطقة متاعك'],
  'landing_question': ['Qu\'est-ce que vous cherchez ?', 'شنوّة تلوّج؟'],
  'landing_intro': ['Tout votre quartier dans une seule app : commerces, pros et offres près de chez vous.', 'حومتك الكل في تطبيق واحد: محلات، حرفيين وعروض قريب منك.'],
  'landing_shops_sub': ['Commandez, réservez, récupérez près de chez vous', 'اطلب، احجز وخوذ قريب منك'],
  'landing_services_sub': ['Un pro chez vous : devis, rendez-vous, dépannage', 'حرفي لدارك: devis، موعد، dépannage'],
  'landing_ex_grocery': ['Épicerie', 'عطّار'],
  'landing_ex_electric': ['Électricien', 'تريسيان'],
  'landing_ex_cleaning': ['Ménage', 'تنظيف'],
  'tracking_sub': ['Vos commandes, réservations et devis en cours', 'الطلبيات، الحجوزات والـdevis اللي ماشين'],
  'more_categories': ['Plus', 'أكثر'],
  'all_shops_cats': ['Toutes les catégories de commerces', 'كل أنواع المحلات'],
  'all_services_cats': ['Toutes les catégories de services', 'كل أنواع الخدمات'],
  'map_button': ['Carte', 'الخريطة'],
  'needs_services_title': ['Besoins fréquents', 'حاجات متكررة'],
  'needs_services_sub': ['Le bon pro près de chez vous', 'الحرفي المناسب قريب منك'],
  'need_ac': ['Climatiseur', 'كليماتيزور'],
  'need_locksmith': ['Serrurier', 'سرّاج'],
  'need_mechanic': ['Mécanicien', 'ميكانيسيان'],
  'avail_available': ['Disponible', 'موجود'],
  'avail_limited': ['Stock limité', 'كمية قليلة'],
  'avail_out': ['Non disponible', 'مش موجود'],
  'one_req_title': ['Chnowa t7tej lyoum ?', 'شنوّة تحتاج اليوم؟'],
  'one_req_sub': ['Écrivez comme vous parlez, Houmti s\'occupe du reste.', 'اكتب كيما تحكي، وحومتي تتصرّف.'],
  'one_req_hint': ['Ex. N7eb mécanicien ghodwa, 9rib menni', 'مثلا: نحب ميكانيسيان غدوة قريب منّي'],
  'one_req_go': ['Trouver la solution', 'نلقى الحل'],
  'one_req_empty': ['Écrivez ce dont vous avez besoin', 'اكتب شنوّة تحتاج'],
  'needs_title': ['Besoins du jour', 'حاجات اليوم'],
  'needs_sub': ['Qui l\'a près de chez vous, maintenant', 'شكون عندو قريب منك توّا'],
  'need_bread': ['Pain', 'خبز'],
  'need_milk': ['Lait', 'حليب'],
  'need_water': ['Eau', 'ماء'],
  'need_gas': ['Gaz', 'غاز'],
  'need_eggs': ['Œufs', 'عظم'],
  'need_pharmacy': ['Pharmacie', 'فرمسية'],
  'rem_title': ['Mes rappels', 'التذكيرات متاعي'],
  'rem_tile_sub': ['Voiture et maison : vidange, assurance, climatiseur…', 'الكرهبة والدار: vidange، assurance، climatiseur…'],
  'rem_intro': ['Houmti vous prévient 7 jours avant et le jour même.', 'حومتي يفكّرك 7 أيام قبل ونهارها.'],
  'rem_empty': ['Aucun rappel. Ajoutez votre vidange, votre assurance…', 'ما فماش تذكير. زيد vidange، assurance…'],
  'rem_add': ['Ajouter un rappel', 'زيد تذكير'],
  'rem_car': ['Voiture', 'الكرهبة'],
  'rem_home': ['Maison', 'الدار'],
  'rem_late': ['En retard', 'فات وقتو'],
  'rem_today': ['C\'est aujourd\'hui', 'اليوم'],
  'rem_in': ['Dans', 'بعد'],
  'rem_days': ['jours', 'أيام'],
  'rem_every': ['Tous les', 'كل'],
  'rem_months': ['mois', 'شهر'],
  'rem_once': ['Une seule fois', 'مرة برك'],
  'rem_repeat': ['Répéter', 'عاود'],
  'rem_date': ['Date de l\'échéance', 'تاريخ الموعد'],
  'rem_name': ['Nom (facultatif)', 'الاسم (اختياري)'],
  'rem_name_hint': ['Ex. Vidange Clio', 'مثلا: Vidange Clio'],
  'rem_find_pro': ['Trouver un pro', 'لوّج على حرفي'],
  'rem_done': ['C\'est fait', 'تعمل'],
  'rem_done_msg': ['Noté ✅ Prochain rappel programmé.', 'تسجّل ✅ التذكير الجاي مبرمج.'],
  'rk_oil_change': ['Vidange', 'Vidange'],
  'rk_insurance': ['Assurance', 'Assurance'],
  'rk_technical_visit': ['Visite technique', 'Visite technique'],
  'rk_vignette': ['Vignette', 'Vignette'],
  'rk_tires': ['Pneus', 'العجلات'],
  'rk_air_conditioner': ['Climatiseur', 'Climatiseur'],
  'rk_water_heater': ['Chauffe-eau', 'Chauffe-eau'],
  'rk_plumbing': ['Plomberie', 'Plomberie'],
  'rk_other': ['Autre', 'أخرى'],
  'available_now_sub': ['Prêts à vous servir tout de suite', 'حاضرين يخدموك توّا'],
  'trusted_sub': ['Ils vous ont déjà servi : refaites en 1 clic', 'خدموك قبل: عاود في نقرة'],
  'categories_sub': ['Choisissez ce que vous cherchez', 'اختار شنوّة تلوّج'],
  'recommended_sub': ['Les mieux notés près de chez vous', 'الأحسن قريب منك'],
  'home_how_title': ['Comment ça marche ?', 'كيفاش تخدم؟'],
  'home_how_1': ['Cherchez', 'لوّج'],
  'home_how_1_sub': ['Un commerce, un pro ou un produit', 'محل، حرفي ولا منتج'],
  'home_how_2': ['Commandez', 'اطلب'],
  'home_how_2_sub': ['Commande, réservation ou devis', 'طلبية، حجز ولا devis'],
  'home_how_3': ['Suivez', 'تابع'],
  'home_how_3_sub': ['Notifications + paiement sur place', 'إشعارات + خلاص في البلاصة'],
  'appearance': ['Apparence', 'المظهر'],
  'theme_dark': ['Noir', 'أسود'],
  'theme_light': ['Blanc', 'أبيض'],
  'see': ['Voir', 'شوف'],
  'recommended_for_you': ['Recommandés pour vous', 'مقترحين ليك'],
  'map_around_me_short': ['Autour de moi', 'حولي'],
  'available_now_title': ['Disponibles maintenant', 'متوفرين توّا'],
  'available_now_chip': ['Dispo tawa', 'متوفر توّا'],
  'available_now_badge': ['● Disponible maintenant', '● متوفر توّا'],
  'filter_available_now': ['Seulement les disponibles maintenant', 'كان اللي متوفرين توّا'],
  'available_until': ['Disponible jusqu\'à', 'متوفر حتى'],
  'available_off_hint': ['Activez pour apparaître en tête chez les clients', 'فعّلها باش تطلع الأول عند الحرفاء'],
  'available_24h': ['24 h (toute la journée)', '24 سوايع (النهار الكل)'],
  'available_for': ['Disponible pendant…', 'متوفر لمدة…'],
  'available_on_msg': ['Vous êtes visible « Disponible maintenant » ✅', 'ولّيت تبان « متوفر توّا » ✅'],
  'available_off_msg': ['Vous n\'êtes plus affiché disponible', 'ما عادش تبان متوفر'],
  'flash_word': ['Flash', 'فلاش'],
  'flash_left': ['encore', 'باقي'],
  'flash_ended': ['terminée', 'وفات'],
  'flash_mine': ['Mes offres flash', 'عروض الفلاش متاعي'],
  'flash_new': ['Nouvelle offre flash', 'عرض فلاش جديد'],
  'flash_new_short': ['Offre flash', 'عرض فلاش'],
  'flash_new_hint': ['Visible tout de suite, pour quelques heures. Vos clients fidèles sont prévenus.', 'يبان توّا لمدة سوايع. الحرفاء اللي حاطينك في المفضلة يوصلهم خبر.'],
  'flash_title_label': ['Titre de l\'offre', 'عنوان العرض'],
  'flash_title_hint': ['Ex. Happy hour -20 % jusqu\'à 18h', 'مثلا: Happy hour -20% حتى 18:00'],
  'flash_details_label': ['Détails (facultatif)', 'تفاصيل (اختياري)'],
  'flash_duration': ['Durée', 'المدة'],
  'flash_publish': ['Publier l\'offre', 'انشر العرض'],
  'flash_published': ['Offre flash publiée ⚡', 'العرض تنشر ⚡'],
  'flash_none': ['Aucune offre flash en cours.', 'ما فماش عرض فلاش توّا.'],
  'flash_stop': ['Arrêter', 'وقّف'],
  'n_flash_offer': ['Offre flash chez un favori', 'عرض فلاش عند محل مفضل'],
  'banner_welcome_title': ['Tout votre quartier dans une seule app', 'حومتك الكل في تطبيق واحد'],
  'banner_welcome_sub': ['Commerces, pros, offres du jour : cherchez, commandez, réservez.', 'محلات، حرفيين، عروض اليوم: لوّج، اطلب، احجز.'],
  'trusted_title': ['Mes pros de confiance', 'الناس اللي نثق فيهم'],
  'trusted_times': ['servi', 'خدمني'],
  'rebook': ['Refaire', 'عاود'],
  'find_title': ['Produits trouvés près de vous', 'منتجات لقيناها قريب منك'],
  'find_available': ['Disponible', 'موجود'],
  'find_ask': ['À demander', 'اسأل عليه'],
  'n_commerce_order_paid_online': ['Une commande a été payée en ligne', 'طلبية تخلصت أونلاين'],
  'pay_online_now': ['Payer en ligne (carte, e-DINAR)', 'خلّص أونلاين (كارطة، e-DINAR)'],
  'pay_online_sub': ['Carte bancaire, e-DINAR ou Konnect', 'كارطة بنكية، e-DINAR ولا Konnect'],
  'pay_online_after_accept': ['Le paiement en ligne s\'ouvre dès que le commerçant accepte.', 'الخلاص أونلاين يتحل كيف التاجر يقبل الطلبية.'],
  'pay_online_opening': ['Ouverture du paiement sécurisé…', 'نحلّو صفحة الخلاص الآمنة…'],
  'pay_back_ok': ['Paiement terminé. Merci !', 'الخلاص تمّ. يعيشك!'],
  'pay_back_fail': ['Paiement non abouti. Vous pouvez réessayer.', 'الخلاص ما تمّش. تنجم تعاود.'],
  'notif_enable': ['Activer les notifications', 'فعّل الإشعارات'],
  'notif_enable_sub': ['Pour être prévenu des commandes et des messages, même appli fermée.', 'باش يوصلك خبر الطلبيات والميساجات حتى كي التطبيق مسكّر.'],
  'notif_enabled_ok': ['Notifications activées ✅', 'الإشعارات تفعّلت ✅'],
  'notif_blocked': ['Notifications bloquées : autorisez-les dans les réglages du navigateur.', 'الإشعارات مسكّرة: حلّها من إعدادات المتصفح.'],
  'notif_ios_install': ['Sur iPhone : touchez Partager puis « Sur l\'écran d\'accueil », ouvrez Houmti depuis l\'icône, puis activez les notifications.', 'في iPhone: إضغط Partager ومبعد « Sur l\'écran d\'accueil »، حلّ Houmti من الأيقونة ومبعد فعّل الإشعارات.'],
  'my_wallet': ['Mon portefeuille', 'محفظتي'],
  'my_wallet_sub': ['Ce que vous avez payé et ce qu\'il reste à payer', 'شنوة خلّصت وشنوة باقي'],
  'wallet_total_paid': ['Total payé', 'المجموع المخلّص'],
  'wallet_month': ['Ce mois-ci', 'هالشهر'],
  'wallet_to_pay': ['Reste à payer', 'باقي للخلاص'],
  'wallet_history': ['Mes dépenses', 'مصاريفي'],
  'wallet_empty': ['Pas encore de dépense.', 'ما فماش مصاريف للتوا.'],
  'quick_access': ['Accès rapide', 'وصول سريع'],
  'my_tracking': ['Mon suivi', 'متابعتي'],
  'track_orders': ['Commandes en cours', 'طلبيات جارية'],
  'track_bookings': ['Réservations à venir', 'حجوزات قادمة'],
  'track_quotes': ['Devis à voir', 'عروض للمشاهدة'],
  'calls_only': ['Les clients vous appellent', 'الحرفاء يكلموك'],
  'no_online_modules': ["Pour votre type de commerce, les clients vous appellent ou passent sur place. Gardez votre téléphone, vos horaires et votre position à jour.", 'في نوع محلك، الحرفاء يكلموك ولا يجيو للمحل. خلي الهاتف والأوقات والموقع ديما محينين.'],
  'idea_coffee': ['Café', 'قهوة'],
  'idea_wash': ['Lavage auto', 'غسيل كرهبة'],
  'idea_plumber': ['Plombier', 'سبّاك'],
  'idea_bread': ['Pain', 'خبز'],
  'idea_hair': ['Coiffeur', 'حجّام'],
  'clear_history': ['Effacer', 'مسح'],
  'map_around_me': ['Voir sur la carte', 'شوف على الخريطة'],
  'map_around_me_sub': ['Les commerces et pros autour de vous', 'المحلات والمهنيين اللي قريب منك'],
  'top_rated': ['4★ et plus', '4★ وأكثر'],
  'delivery_short': ['Livraison', 'توصيل'],
  'searching': ['Recherche…', 'جاري البحث…'],
  'results_near': ['Commerces et pros', 'المحلات والمهنيين'],
  'no_results_try': ['Rien trouvé dans votre zone. Essayez un autre mot ou regardez la carte.', 'ما لقينا شي في منطقتك. جرّب كلمة أخرى ولا شوف الخريطة.'],
  'see_all_results': ['Voir tous les résultats', 'شوف كل النتائج'],
  'search_hint_smart': ['Café, lavage, plombier, pain…', 'قهوة، غسيل كرهبة، سبّاك، خبز…'],
  'near_you': ['Près de chez vous', 'قريب منك'],
  'quick_open': ['Ouvert', 'محلول'],
  'quick_delivery': ['Livraison', 'توصيل'],
  'my_requests_tab': ['Mes demandes', 'طلباتي'],
  'seg_quotes': ['Devis', 'عروض الأسعار'],
  'seg_appointments': ['Rendez-vous', 'المواعيد'],
  'seg_orders': ['Commandes', 'الطلبيات'],
  'todo_now': ['À faire maintenant', 'للقيام به الآن'],
  'new_orders': ['Nouvelles commandes', 'طلبيات جديدة'],
  'pending_bookings': ['Réservations à confirmer', 'حجوزات للتأكيد'],
  'settings_listing': ['Ma fiche', 'بطاقتي'],
  'settings_shop': ['Réglages de la boutique', 'إعدادات المحل'],
  'settings_subscription': ['Abonnement et revenus', 'الاشتراك والمداخيل'],
  'settings_account': ['Mon compte', 'حسابي'],
  'close': ['Fermer', 'إغلاق'],
  'welcome_title': [
    'Les pros et les commerces de votre quartier, au même endroit.',
    'المهنيون ومحلات حومتك، في مكان واحد.'
  ],
  'welcome_sub': ['Partout en Tunisie.', 'في كامل تونس.'],
  'login': ['Connexion', 'تسجيل الدخول'],
  'register': ['Créer un compte', 'إنشاء حساب'],
  'email': ['E-mail', 'البريد الإلكتروني'],
  'password': ['Mot de passe', 'كلمة المرور'],
  'first_name': ['Prénom', 'الاسم'],
  'last_name': ['Nom', 'اللقب'],
  'phone': ['Téléphone (ex. 22 123 456)', 'الهاتف (مثال: 22 123 456)'],
  'i_am_pro': ['Je suis un professionnel', 'أنا مهني'],
  'accept_terms': [
    "J'accepte les conditions d'utilisation",
    'أوافق على شروط الاستخدام'
  ],
  'accept_terms_error': [
    'Veuillez accepter les conditions.',
    'يرجى قبول الشروط.'
  ],
  'terms_read': ['Lire les conditions d’utilisation', 'قراءة شروط الاستخدام'],
  'terms_title': ['Conditions d’utilisation', 'شروط الاستخدام'],
  'terms_version': ['Version', 'الإصدار'],
  'terms_draft_notice': [
    'Projet de conditions : à faire vérifier avant publication.',
    'مسودة شروط: يجب مراجعتها قبل النشر.'
  ],
  'sort_results': ['Trier les résultats', 'ترتيب النتائج'],
  'sort_recommended': ['Recommandés', 'مقترح'],
  'sort_rating': ['Meilleure note', 'الأعلى تقييما'],
  'sort_price_low': ['Prix croissant', 'السعر تصاعديا'],
  'sort_price_high': ['Prix décroissant', 'السعر تنازليا'],
  'sort_distance': ['Plus proches', 'الأقرب'],
  'sort_open_now': ['Ouverts maintenant', 'مفتوح الآن'],
  'delivery_available_only': [
    'Boutiques avec livraison uniquement',
    'المتاجر التي توفر التوصيل فقط'
  ],
  'merchant_verified': ['Commerce vérifié', 'متجر موثوق'],
  'average_response': ['Temps de réponse moyen', 'متوسط وقت الرد'],
  'delivery_available': ['Livraison disponible', 'التوصيل متاح'],
  'returns_policy': ['Politique de retour', 'سياسة الإرجاع'],
  'delivery_policy': ['Politique de livraison', 'سياسة التوصيل'],
  'cancellation_policy': ['Politique d’annulation', 'سياسة الإلغاء'],
  'merchant_policies': ['Mes politiques', 'سياساتي'],
  'merchant_policies_hint': [
    'Décrivez clairement vos conditions de retour, de livraison et d’annulation. Elles seront visibles sur votre boutique.',
    'وضّح شروط الإرجاع والتوصيل والإلغاء. ستظهر هذه المعلومات في متجرك.'
  ],
  'order_problem': ['Signaler un problème', 'الإبلاغ عن مشكلة'],
  'return_request': ['Demander un retour', 'طلب إرجاع'],
  'support_reason': ['Motif', 'السبب'],
  'support_description': ['Décrivez la situation', 'صف المشكلة'],
  'support_offline_notice': [
    'La demande sera examinée par le commerçant. Aucun remboursement automatique n’est effectué.',
    'سيراجع التاجر الطلب. لا يتم تنفيذ أي استرداد تلقائي.'
  ],
  'support_fields_invalid': [
    'Le motif doit contenir 3 caractères et la description 5 caractères minimum.',
    'يجب أن يتكون السبب من 3 أحرف والوصف من 5 أحرف على الأقل.'
  ],
  'support_request_sent': ['Demande envoyée.', 'تم إرسال الطلب.'],
  'support_merchant_response': ['Répondre à la demande', 'الرد على الطلب'],
  'support_response': ['Réponse du commerçant', 'رد التاجر'],
  'support_response_invalid': [
    'La réponse doit contenir au moins 5 caractères.',
    'يجب أن يتكون الرد من 5 أحرف على الأقل.'
  ],
  'support_case': ['Demande', 'الطلب'],
  'support_status_open': ['Ouverte', 'مفتوحة'],
  'support_status_merchant_replied': ['Réponse reçue', 'تم الرد'],
  'support_status_resolved': ['Résolue', 'تم الحل'],
  'support_status_declined': ['Refusée', 'مرفوضة'],
  'support_action_reply': ['Répondre', 'الرد'],
  'support_action_resolve': ['Marquer comme résolue', 'تحديد كمحلولة'],
  'support_action_decline': ['Refuser et clôturer', 'رفض وإغلاق'],
  'save_shopping_list': ['Enregistrer la liste', 'حفظ القائمة'],
  'load_shopping_list': ['Charger une liste', 'تحميل قائمة'],
  'saved_shopping_lists': ['Mes listes enregistrées', 'قوائمي المحفوظة'],
  'shopping_list_name': ['Nom de la liste', 'اسم القائمة'],
  'shopping_list_saved': ['Liste enregistrée.', 'تم حفظ القائمة.'],
  'shopping_list_loaded': ['Liste chargée.', 'تم تحميل القائمة.'],
  'no_saved_lists': ['Aucune liste enregistrée.', 'لا توجد قوائم محفوظة.'],
  'shopping_list_products': ['produits', 'منتجات'],
  'reorder': ['Commander à nouveau', 'إعادة الطلب'],
  'products': ['produits', 'منتجات'],
  'forgot': ['Mot de passe oublié ?', 'نسيت كلمة المرور؟'],
  'send_code': ['Envoyer le code', 'إرسال الرمز'],
  'code': ['Code reçu par e-mail', 'الرمز المستلم عبر البريد'],
  'verify': ['Vérifier', 'تأكيد'],
  'verify_title': ['Vérification', 'التحقق'],
  'verify_sub': ['Entrez le code envoyé à', 'أدخل الرمز المرسل إلى'],
  'resend': ['Renvoyer le code', 'إعادة إرسال الرمز'],
  'resend_in': ['Renvoyer dans', 'إعادة الإرسال بعد'],
  'new_password': ['Nouveau mot de passe', 'كلمة مرور جديدة'],
  'reset_title': ['Réinitialiser le mot de passe', 'إعادة تعيين كلمة المرور'],
  'no_account': ['Pas de compte ?', 'ليس لديك حساب؟'],
  'have_account': ['Déjà un compte ?', 'لديك حساب؟'],
  'home': ['Accueil', 'الرئيسية'],
  'profile': ['Profil', 'الملف الشخصي'],
  'save': ['Enregistrer', 'حفظ'],
  'saved': ['Enregistré', 'تم الحفظ'],
  'logout': ['Se déconnecter', 'تسجيل الخروج'],
  'required': ['Champ obligatoire', 'حقل إجباري'],
  'invalid_email': ['E-mail invalide', 'بريد غير صالح'],
  'invalid_phone': ['Numéro tunisien invalide', 'رقم تونسي غير صالح'],
  'pwd_short': ['8 caractères minimum', '8 أحرف على الأقل'],
  'pwd_weak': ['Mettez au moins une lettre et un chiffre', 'حط على الأقل حرف ورقم'],
  'pwd_common': ['Mot de passe trop courant, choisissez-en un autre', 'كلمة السر هذي معروفة برشا، بدّلها'],
  'error_generic': [
    'Une erreur est survenue. Réessayez.',
    'حدث خطأ، حاول مرة أخرى.'
  ],
  'hello': ['Bonjour', 'مرحبا'],
  'role_client': ['Client', 'حريف'],
  'role_pro': ['Professionnel', 'مهني'],
  'soon_client': [
    'La recherche de services arrive avec le module M04.',
    'البحث عن الخدمات قادم مع الوحدة M04.'
  ],
  'soon_pro': [
    'Votre espace professionnel arrive avec le module M10.',
    'فضاؤك المهني قادم مع الوحدة M10.'
  ],
  'retry': ['Réessayer', 'إعادة المحاولة'],
  'categories': ['Catégories', 'الفئات'],
  'search_category': ['Rechercher un service…', 'ابحث عن خدمة…'],
  'subcategories': ['Services proposés', 'الخدمات المتوفرة'],
  'pros_soon': [
    'Les professionnels de cette catégorie arrivent avec le module M04.',
    'مهنيّو هذه الفئة قادمون مع الوحدة M04.'
  ],
  'no_results': ['Aucun résultat', 'لا توجد نتائج'],
  'my_addresses': ['Mes adresses', 'عناويني'],
  'add_address': ['Ajouter une adresse', 'إضافة عنوان'],
  'edit_address': ['Modifier l\'adresse', 'تعديل العنوان'],
  'no_addresses': ['Aucune adresse enregistrée.', 'لا توجد عناوين محفوظة.'],
  'delete': ['Supprimer', 'حذف'],
  'delete_confirm': ['Supprimer cette adresse ?', 'هل تريد حذف هذا العنوان؟'],
  'cancel': ['Annuler', 'إلغاء'],
  'address_label': ['Nom (ex. Maison, Bureau)', 'الاسم (مثال: المنزل، العمل)'],
  'governorate': ['Gouvernorat', 'الولاية'],
  'delegation': ['Délégation', 'المعتمدية'],
  'all_delegations': ['Toutes les délégations', 'كل المعتمديات'],
  'locality': ['Localité', 'المنطقة'],
  'street': ['Rue', 'الشارع'],
  'complement': [
    'Complément (bâtiment, étage…)',
    'تفاصيل إضافية (عمارة، طابق…)'
  ],
  'instructions': ['Instructions d\'accès', 'تعليمات الوصول'],
  'default_address': ['Adresse par défaut', 'العنوان الافتراضي'],
  'default_badge': ['Par défaut', 'افتراضي'],
  'choose_location': ['Choisir ma zone', 'اختر منطقتك'],
  'location_none': ['Choisir une zone', 'اختر منطقة'],
  'confirm': ['Valider', 'تأكيد'],
  'pro_dossier': ['Mon dossier professionnel', 'ملفي المهني'],
  'status_draft': ['Brouillon', 'مسودة'],
  'status_pending': ['En attente', 'قيد المراجعة'],
  'status_correction_requested': ['Correction demandée', 'مطلوب تصحيح'],
  'status_approved': ['Approuvé', 'مقبول'],
  'status_rejected': ['Refusé', 'مرفوض'],
  'status_suspended': ['Suspendu', 'معلّق'],
  'status_msg_draft': [
    'Complétez votre dossier puis soumettez-le pour vérification.',
    'أكمل ملفك ثم أرسله للمراجعة.'
  ],
  'status_msg_pending': [
    'Votre dossier est en cours de vérification.',
    'ملفك قيد المراجعة.'
  ],
  'status_msg_correction_requested': [
    'Des corrections sont demandées. Modifiez votre dossier puis soumettez-le à nouveau.',
    'مطلوب تصحيحات. عدّل ملفك ثم أعد إرساله.'
  ],
  'status_msg_approved': [
    'Votre profil est approuvé. La gestion de vos services arrive avec la prochaine mise à jour.',
    'تمت الموافقة على ملفك. إدارة خدماتك قادمة في التحديث القادم.'
  ],
  'status_msg_rejected': ['Votre dossier a été refusé.', 'تم رفض ملفك.'],
  'status_msg_suspended': [
    'Votre compte professionnel est suspendu.',
    'حسابك المهني معلّق.'
  ],
  'review_note': ["Message de l'équipe", 'رسالة الفريق'],
  'complete_file': ['Compléter mon dossier', 'إكمال ملفي'],
  'open_file': ['Voir mon dossier', 'عرض ملفي'],
  'items_left': ['Éléments restants :', 'العناصر المتبقية:'],
  'activity_section': ['Activité', 'النشاط'],
  'independent': ['Indépendant', 'مستقل'],
  'company': ['Entreprise', 'شركة'],
  'business_name': ['Nom commercial', 'الاسم التجاري'],
  'manager_name': ['Nom du responsable', 'اسم المسؤول'],
  'description': ['Description de votre activité', 'وصف نشاطك'],
  'base_address': ['Adresse de base', 'العنوان الأساسي'],
  'address_text': ['Rue et numéro', 'الشارع والرقم'],
  'categories_section': ['Catégories de services', 'فئات الخدمات'],
  'areas_section': ["Zones d'intervention", 'مناطق التدخل'],
  'add_area': ['Ajouter une zone', 'إضافة منطقة'],
  'whole_governorate': ['tout le gouvernorat', 'كامل الولاية'],
  'documents_section': ['Documents justificatifs', 'الوثائق'],
  'doc_required': ['Obligatoire', 'إجباري'],
  'doc_optional': ['Facultatif', 'اختياري'],
  'upload': ['Téléverser', 'رفع'],
  'replace': ['Remplacer', 'استبدال'],
  'doc_sent': ['Envoyé', 'تم الإرسال'],
  'doc_accepted': ['Accepté', 'مقبول'],
  'doc_rejected': ['Refusé : à remplacer', 'مرفوض: يجب استبداله'],
  'file_too_big': [
    'Fichier trop lourd (10 Mo maximum).',
    'الملف كبير جدا (10 ميغابايت كحد أقصى).'
  ],
  'file_type': [
    'Formats acceptés : JPG, PNG, PDF.',
    'الصيغ المقبولة: JPG وPNG وPDF.'
  ],
  'save_draft': ['Enregistrer le brouillon', 'حفظ المسودة'],
  'submit_file': ['Soumettre mon dossier', 'إرسال ملفي'],
  'submit_confirm': [
    'Soumettre le dossier pour vérification ? Vous ne pourrez plus le modifier pendant la vérification.',
    'إرسال الملف للمراجعة؟ لن تتمكن من تعديله أثناء المراجعة.'
  ],
  'missing_title': ['Il manque :', 'ينقص:'],
  'submitted': ['Dossier soumis.', 'تم إرسال الملف.'],
  'activity': ['Mon activité', 'نشاطي'],
  'activity_after_approval': [
    "Cette section sera disponible après l'approbation de votre dossier.",
    'سيتوفر هذا القسم بعد الموافقة على ملفك.'
  ],
  'services': ['Mes services', 'خدماتي'],
  'add_service': ['Ajouter un service', 'إضافة خدمة'],
  'edit_service': ['Modifier le service', 'تعديل الخدمة'],
  'no_services': ['Aucun service pour le moment.', 'لا توجد خدمات بعد.'],
  'service_title': ['Titre du service', 'عنوان الخدمة'],
  'service_category': ['Catégorie', 'الفئة'],
  'service_subcategory': [
    'Sous-catégorie (facultatif)',
    'الفئة الفرعية (اختياري)'
  ],
  'price_type': ['Type de tarif', 'نوع التسعير'],
  'price_fixed': ['Prix fixe', 'سعر ثابت'],
  'price_from': ['À partir de', 'ابتداء من'],
  'price_hourly': ['Par heure', 'بالساعة'],
  'price_quote': ['Sur devis', 'حسب عرض السعر'],
  'price_tnd': ['Prix (TND)', 'السعر (دينار)'],
  'travel_fee': [
    'Frais de déplacement (TND, facultatif)',
    'معلوم التنقل (دينار، اختياري)'
  ],
  'conditions': [
    'Conditions et frais supplémentaires',
    'الشروط والمصاريف الإضافية'
  ],
  'service_active': ['Service actif', 'الخدمة نشطة'],
  'inactive': ['Inactif', 'غير نشط'],
  'invalid_price': ['Prix invalide', 'سعر غير صالح'],
  'need_category': [
    "Choisissez d'abord vos catégories dans votre dossier.",
    'اختر فئاتك أولا في ملفك.'
  ],
  'max_services': ['Maximum 20 services actifs.', '20 خدمة نشطة كحد أقصى.'],
  'tnd': ['TND', 'د.ت'],
  'products_title': ['Produits', 'المنتجات'],
  'product_add': ['Ajouter un produit', 'إضافة منتج'],
  'product_edit': ['Modifier le produit', 'تعديل المنتج'],
  'product_name': ['Nom du produit', 'اسم المنتج'],
  'product_description': ['Description', 'الوصف'],
  'product_price': ['Prix (TND)', 'السعر (د.ت)'],
  'product_stock': ['Stock', 'المخزون'],
  'product_photo': ['Ajouter une photo', 'إضافة صورة'],
  'product_archived': ['Archivé', 'مؤرشف'],
  'product_variants': ['Variantes', 'الخيارات'],
  'variant_add': ['Ajouter une variante', 'إضافة خيار'],
  'variant_edit': ['Modifier la variante', 'تعديل الخيار'],
  'variant_name': ['Option (taille, couleur…)', 'الخيار (الحجم، اللون...)'],
  'variant_inventory_hint': [
    'Chaque variante possède son propre prix et son stock.',
    'لكل خيار سعر ومخزون خاص به.'
  ],
  'invalid_stock': ['Stock invalide', 'مخزون غير صالح'],
  'archive_product': ['Archiver le produit', 'أرشفة المنتج'],
  'no_products': [
    'Aucun produit. Ajoutez votre premier produit.',
    'لا توجد منتجات. أضف منتجك الأول.'
  ],
  'store_products': ['Produits de la boutique', 'منتجات المحل'],
  'no_products_public': [
    'Aucun produit disponible pour le moment.',
    'لا توجد منتجات متاحة حاليا.'
  ],
  'catalog_unavailable': [
    'Le catalogue est momentanément indisponible.',
    'قائمة المنتجات غير متاحة حاليا.'
  ],
  'sales_invoices': ['Factures', 'الفواتير'],
  'invoice_new': ['Nouvelle facture client', 'فاتورة جديدة للحريف'],
  'client_name': ['Nom du client', 'اسم الحريف'],
  'client_phone': ['Téléphone du client (facultatif)', 'هاتف الحريف (اختياري)'],
  'seller_name': ['Commerce', 'المحل'],
  'invoice_customer_required': [
    'Saisissez le nom du client.',
    'أدخل اسم الحريف.'
  ],
  'invoice_empty_cart': [
    'Ajoutez au moins un produit à la facture.',
    'أضف منتجا واحدا على الأقل للفاتورة.'
  ],
  'invoice_total': ['Total', 'المجموع'],
  'invoice_create': [
    'Créer la facture et déduire le stock',
    'إنشاء الفاتورة وخصم المخزون'
  ],
  'invoice_history': ['Factures récentes', 'الفواتير الأخيرة'],
  'invoice_none': ['Aucune facture pour le moment.', 'لا توجد فواتير حاليا.'],
  'invoice_saved_refresh': [
    'Facture créée et stock déduit. Impossible de l’afficher maintenant : réessayez depuis l’historique, sans recréer la vente.',
    'تم إنشاء الفاتورة وخصم المخزون. تعذر عرضها الآن: أعد المحاولة من السجل دون إعادة البيع.'
  ],
  'invoice_title': ['Facture de vente', 'فاتورة بيع'],
  'invoice_number': ['Facture n°', 'رقم الفاتورة'],
  'invoice_date': ['Date', 'التاريخ'],
  'invoice_quantity': ['Quantité', 'الكمية'],
  'invoice_print': ['Imprimer / enregistrer en PDF', 'طباعة / حفظ PDF'],
  'invoice_share': ['Partager le PDF', 'مشاركة PDF'],
  'increase': ['Augmenter', 'زيادة'],
  'decrease': ['Diminuer', 'إنقاص'],
  'cart_checkout': ['Commander', 'اطلب الآن'],
  'checkout_title': ['Panier et commande', 'السلة والطلب'],
  'cart_title': ['Votre panier', 'سلتك'],
  'cart_empty': [
    'Ajoutez au moins un produit à votre panier.',
    'أضف منتجا واحدا على الأقل إلى سلتك.'
  ],
  'cart_subtotal': ['Sous-total', 'المجموع الفرعي'],
  'cart_discount': ['Réduction', 'التخفيض'],
  'fulfillment_method': ['Mode de retrait', 'طريقة الاستلام'],
  'pickup': ['Retrait en boutique', 'استلام من المحل'],
  'delivery': ['Livraison', 'توصيل'],
  'delivery_fee': ['Frais de livraison', 'مصاريف التوصيل'],
  'delivery_minimum': ['Minimum pour la livraison', 'الحد الأدنى للتوصيل'],
  'delivery_minimum_error': [
    'Le panier n’atteint pas le minimum pour la livraison.',
    'قيمة السلة أقل من الحد الأدنى للتوصيل.'
  ],
  'delivery_zone': ['Zone de livraison', 'منطقة التوصيل'],
  'delivery_address': ['Adresse de livraison', 'عنوان التوصيل'],
  'delivery_unavailable': [
    'La livraison n’est pas proposée par cette boutique.',
    'هذا المحل لا يوفر التوصيل.'
  ],
  'delivery_settings': ['Livraison et coupons', 'التوصيل والقسائم'],
  'delivery_enable': ['Activer la livraison', 'تفعيل التوصيل'],
  'delivery_zones': ['Zones desservies', 'مناطق التوصيل'],
  'delivery_zones_hint': [
    'Saisissez une zone par ligne (ou séparez-les par des virgules).',
    'أدخل منطقة في كل سطر (أو افصل بينها بفواصل).'
  ],
  'pay_on_pickup': [
    'Paiement au retrait ou à la livraison (pas de paiement en ligne).',
    'الدفع عند الاستلام أو التوصيل (لا يوجد دفع إلكتروني).'
  ],
  'place_order': ['Envoyer la commande', 'إرسال الطلب'],
  'merchant_orders': ['Commandes boutique', 'طلبات المحل'],
  'my_commerce_orders': ['Mes commandes', 'طلباتي'],
  'order_details': ['Détail de la commande', 'تفاصيل الطلب'],
  'no_merchant_orders': [
    'Aucune commande reçue pour le moment.',
    'لا توجد طلبات حاليا.'
  ],
  'no_customer_orders': [
    'Vous n’avez pas encore passé de commande.',
    'لم تقم بأي طلب بعد.'
  ],
  'commerce_order_pending': ['En attente', 'في الانتظار'],
  'commerce_order_accepted': ['Acceptée', 'مقبولة'],
  'commerce_order_preparing': ['En préparation', 'قيد التحضير'],
  'commerce_order_ready': ['Prête', 'جاهزة'],
  'commerce_order_picked_up': ['Récupérée par le livreur', 'استلمها الموزع'],
  'commerce_order_on_the_way': ['En route', 'في الطريق'],
  'commerce_order_driver_assigned': ['Livreur affecté', 'تم تعيين الموزع'],
  'commerce_order_completed': ['Terminée', 'مكتملة'],
  'commerce_order_rejected': ['Refusée', 'مرفوضة'],
  'commerce_order_cancelled': ['Annulée', 'ملغاة'],
  'order_action_accept': ['Accepter', 'قبول'],
  'order_action_reject': ['Refuser', 'رفض'],
  'order_action_preparing': ['Commencer la préparation', 'بدء التحضير'],
  'order_action_ready': ['Marquer comme prête', 'تحديدها كجاهزة'],
  'order_action_complete': ['Terminer la commande', 'إنهاء الطلب'],
  'order_action_cancel': ['Annuler la commande', 'إلغاء الطلب'],
  'order_action_assign_driver': ['Affecter un livreur', 'تعيين موزع'],
  'order_action_picked_up': ['Commande récupérée', 'تم استلام الطلب'],
  'order_action_on_the_way': ['Marquer en route', 'تحديدها في الطريق'],
  'order_cancel_title': ['Motif de l’annulation', 'سبب الإلغاء'],
  'cancel_reason_invalid': [
    'Saisissez un motif d’au moins 5 caractères.',
    'أدخل سببا لا يقل عن 5 أحرف.'
  ],
  'delivery_assign_driver': ['Affecter un livreur', 'تعيين موزع'],
  'delivery_driver_name': ['Nom du livreur', 'اسم الموزع'],
  'delivery_driver_phone': ['Téléphone du livreur', 'هاتف الموزع'],
  'delivery_driver_invalid': [
    'Saisissez le nom et un numéro valide.',
    'أدخل الاسم ورقما صالحا.'
  ],
  'delivery_driver': ['Livreur', 'الموزع'],
  'n_commerce_order_new': ['Nouvelle commande reçue', 'وصل طلب جديد'],
  'n_commerce_order_status': ['Mise à jour de votre commande :', 'تحديث طلبك:'],
  'coupon_add': ['Créer un code promo', 'إنشاء رمز تخفيض'],
  'coupon_edit': ['Modifier le code promo', 'تعديل رمز التخفيض'],
  'coupon_code': ['Code promo', 'رمز التخفيض'],
  'coupon_discount_type': ['Type de réduction', 'نوع التخفيض'],
  'coupon_discount_value': ['Valeur de la réduction', 'قيمة التخفيض'],
  'coupon_percent': ['Pourcentage (%)', 'نسبة مئوية (%)'],
  'coupon_fixed': ['Montant fixe (TND)', 'مبلغ ثابت (د.ت)'],
  'coupon_minimum': ['Minimum d’achat (TND)', 'الحد الأدنى للشراء (د.ت)'],
  'coupon_limit': [
    'Nombre maximal d’utilisations (facultatif)',
    'الحد الأقصى للاستخدام (اختياري)'
  ],
  'coupon_active': ['Code actif', 'الرمز نشط'],
  'coupon_expiry': ['Date d’expiration', 'تاريخ الانتهاء'],
  'coupon_uses': ['utilisations', 'استخدامات'],
  'coupon_apply': ['Appliquer le code', 'تطبيق الرمز'],
  'coupon_apply_first': [
    'Appliquez le code promo avant d’envoyer la commande.',
    'طبّق رمز التخفيض قبل إرسال الطلب.'
  ],
  'coupon_enter_code': [
    'Saisissez un code promo et ajoutez des produits.',
    'أدخل رمز تخفيض وأضف منتجات.'
  ],
  'coupon_applied': ['Code promo appliqué', 'تم تطبيق رمز التخفيض'],
  'coupon_none': ['Aucun code promo créé.', 'لم يتم إنشاء رموز تخفيض.'],
  'coupons_title': ['Codes promo', 'رموز التخفيض'],
  'existing_promos_hint': [
    'Les promotions publiques restent dans l’onglet Promos.',
    'تظل العروض العامة في تبويب العروض.'
  ],
  'loyalty_balance': ['Points fidélité', 'نقاط الولاء'],
  'loyalty_earned': ['Points gagnés', 'النقاط المكتسبة'],
  'loyalty_history': ['Historique des points', 'سجل النقاط'],
  'loyalty_redeem_points': ['Points à utiliser', 'النقاط المراد استخدامها'],
  'loyalty_conversion': ['100 points = 1 TND', '100 نقطة = 1 دينار'],
  'loyalty_max_half': [
    'Maximum 50 % du panier. Plafond actuel :',
    'الحد الأقصى 50٪ من السلة. الحد الحالي:'
  ],
  'loyalty_discount': ['Réduction fidélité', 'خصم الولاء'],
  'loyalty_invalid_redemption': [
    'Le nombre de points dépasse la limite de cette commande.',
    'عدد النقاط يتجاوز الحد المسموح لهذا الطلب.'
  ],
  'loyalty_no_history': ['Aucun mouvement de points.', 'لا توجد حركات نقاط.'],
  'loyalty_event_redeemed': ['Utilisés', 'مستخدمة'],
  'loyalty_event_restored': ['Rendus après annulation', 'أعيدت بعد الإلغاء'],
  'loyalty_event_earned': ['Gagnés', 'مكتسبة'],
  'commerce_insights': ['Statistiques boutique', 'إحصائيات المحل'],
  'commerce_reviews': ['Avis boutique', 'تقييمات المحل'],
  'insights_sales_today': ['Ventes aujourd’hui', 'مبيعات اليوم'],
  'insights_sales_month': ['Ventes ce mois', 'مبيعات هذا الشهر'],
  'insights_orders_completed': ['Commandes terminées', 'الطلبات المكتملة'],
  'insights_orders_open': ['Commandes à traiter', 'طلبات قيد المعالجة'],
  'insights_shop_rating': ['Note boutique', 'تقييم المحل'],
  'insights_popular_products': [
    'Produits les plus vendus',
    'المنتجات الأكثر مبيعا'
  ],
  'insights_low_stock': ['Stock faible (5 ou moins)', 'مخزون منخفض (5 أو أقل)'],
  'insights_stock_ok': ['Aucun stock faible.', 'لا يوجد مخزون منخفض.'],
  'insights_no_data': [
    'Les ventes terminées apparaîtront ici.',
    'ستظهر المبيعات المكتملة هنا.'
  ],
  'insights_no_reviews': [
    'Aucun avis vérifié pour le moment.',
    'لا توجد تقييمات موثّقة حاليا.'
  ],
  'verified_review_hint': [
    'Seuls les articles de cette commande terminée peuvent être évalués.',
    'يمكن تقييم المنتجات الموجودة في هذا الطلب المكتمل فقط.'
  ],
  'verified_purchase': ['Achat vérifié', 'شراء موثّق'],
  'rate_order_target': ['Évaluer', 'تقييم'],
  'rate_shop': ['Évaluer la boutique', 'تقييم المحل'],
  'rate_product': ['Évaluer le produit', 'تقييم المنتج'],
  'loyalty_earn_hint': [
    '1 point par TND dépensé, ajouté après la commande terminée.',
    'نقطة لكل دينار، تضاف بعد إتمام الطلب.'
  ],
  'loyalty_tier': ['Niveau fidélité', 'مستوى الولاء'],
  'loyalty_bronze': ['Bronze', 'برونزي'],
  'loyalty_silver': ['Argent', 'فضي'],
  'loyalty_gold': ['Or', 'ذهبي'],
  'loyalty_referral': ['Code de parrainage', 'رمز الإحالة'],
  'loyalty_referral_hint': [
    'Vous obtenez 100 points à chaque parrainage qualifié.',
    'تحصل على 100 نقطة لكل إحالة مؤهلة.'
  ],
  'loyalty_referral_apply': ['Utiliser un code', 'استخدام رمز'],
  'loyalty_referral_success': [
    'Code appliqué : 100 points ont été attribués.',
    'تم تطبيق الرمز: حصلت على 100 نقطة.'
  ],
  'loyalty_referral_invalid': [
    'Ce code est invalide ou déjà utilisé.',
    'هذا الرمز غير صالح أو مستعمل.'
  ],
  'commerce_chat': ['Discussion boutique', 'محادثة المحل'],
  'commerce_chat_hint': [
    'Posez une question au commerçant ou partagez les détails de votre commande.',
    'اطرح سؤالا على التاجر أو شارك تفاصيل طلبك.'
  ],
  'message': ['Message', 'الرسالة'],
  'commerce_story': ['Nouvelle publication', 'إضافة جديدة'],
  'commerce_driver': ['Livreur', 'السائق'],
  'commerce_branch': ['Succursale', 'فرع'],
  'commerce_preorder': ['Précommande', 'طلب مسبق'],
  'commerce_pickup_slot': ['Créneau de retrait', 'موعد الاستلام'],
  'commerce_fiscal': ['Paramètres fiscaux', 'الإعدادات الجبائية'],
  'commerce_campaign': ['Campagne', 'حملة تسويقية'],
  'privacy_export': ['Exporter mes données', 'تصدير بياناتي'],
  'privacy_delete': ['Demander la suppression', 'طلب الحذف'],
  'identity_verification': ['Vérification d’identité', 'التحقق من الهوية'],
  'qr_code': ['Code QR', 'رمز QR'],
  'qr_create': ['Créer un QR', 'إنشاء رمز QR'],
  'employee': ['Employé', 'موظف'],
  'employees': ['Employés', 'الموظفون'],
  'employee_role': ['Rôle', 'الدور'],
  'pos': ['Caisse', 'الصندوق'],
  'pos_open': ['Ouvrir la caisse', 'فتح الصندوق'],
  'pos_close': ['Clôturer la caisse', 'إغلاق الصندوق'],
  'inventory_movement': ['Mouvement de stock', 'حركة المخزون'],
  'driver_app': ['Application chauffeur', 'تطبيق السائق'],
  'forecast': ['Prévision', 'التنبؤ'],
  'personalized': ['Pour vous', 'من أجلك'],
  'language': ['Langue', 'اللغة'],
  'accessibility': ['Accessibilité', 'إتاحة الوصول'],
  'high_contrast': ['Contraste élevé', 'تباين مرتفع'],
  'reduce_motion': ['Réduire les animations', 'تقليل الحركة'],
  'offline_mode': ['Mode hors ligne', 'الوضع غير المتصل'],
  'offline_pending': ['Actions en attente', 'عمليات قيد الانتظار'],
  'security_status': ['Sécurité du compte', 'أمان الحساب'],
  'suspicious_account': ['Compte à vérifier', 'الحساب يحتاج مراجعة'],
  'smart_notifications': ['Notifications intelligentes', 'إشعارات ذكية'],
  'community': ['Communauté', 'المجتمع'],
  'community_hint': [
    'Partagez conseils et actualités avec la communauté.',
    'شارك النصائح والأخبار مع المجتمع.'
  ],
  'community_create': ['Publier', 'نشر'],
  'community_type': ['Type de publication', 'نوع المنشور'],
  'community_recommendation': ['Recommandation', 'توصية'],
  'community_event': ['Événement', 'حدث'],
  'community_question': ['Question', 'سؤال'],
  'community_offer': ['Offre', 'عرض'],
  'community_title': ['Titre', 'العنوان'],
  'community_body': ['Votre publication', 'منشورك'],
  'community_moderation': [
    'Votre publication sera vérifiée avant sa diffusion.',
    'سيتم التحقق من منشورك قبل نشره.'
  ],
  'community_submitted': [
    'Publication envoyée pour vérification.',
    'تم إرسال المنشور للمراجعة.'
  ],
  'community_empty': [
    'Pas encore de publications dans votre quartier.',
    'لا توجد منشورات في حومتك بعد.'
  ],
  'ambassador': ['Ambassadeur', 'سفير'],
  'voice_search': ['Recherche vocale', 'بحث صوتي'],
  'image_search': ['Recherche par image', 'بحث بالصور'],
  'assistant': ['Assistant commerce', 'مساعد المتجر'],
  'assistant_question': ['Votre question', 'سؤالك'],
  'product_reservation': ['Réserver le produit', 'حجز المنتج'],
  'reservation_hold_hint': [
    'Le stock sera mis de côté pendant 2 heures.',
    'سيتم حجز المخزون لمدة ساعتين.'
  ],
  'reservation_created': [
    'Demande de réservation envoyée.',
    'تم إرسال طلب الحجز.'
  ],
  'wishlist': ['Liste de souhaits', 'قائمة رغبات'],
  'analytics': ['Analyses', 'تحليلات'],
  'delivery_quality': ['Qualité de livraison', 'جودة التوصيل'],
  'tour_route': ['Circuit local', 'دائرة سياحية'],
  'eco_score': ['Éco-score', 'النتيجة البيئية'],
  'audio_descriptions': ['Descriptions audio', 'وصف صوتي'],
  'simplified_navigation': ['Navigation simplifiée', 'تنقل مبسط'],
  'delivery_eta': ['Arrivée estimée', 'الوقت التقديري للوصول'],
  'delivery_eta_set': [
    'Définir l’arrivée estimée',
    'تحديد وقت الوصول التقديري'
  ],
  'delivery_eta_minutes': ['Minutes estimées', 'الدقائق التقديرية'],
  'delivery_eta_invalid': [
    'Saisissez entre 5 et 1440 minutes.',
    'أدخل مدة بين 5 و1440 دقيقة.'
  ],
  'minutes': ['minutes', 'دقائق'],
  'order_action_set_eta': [
    'Définir l’arrivée estimée',
    'تحديد وقت الوصول التقديري'
  ],
  'per_hour': ['/ h', '/ س'],
  'calendar': ['Disponibilités', 'أوقات العمل'],
  'weekly_hours': ['Horaires de la semaine', 'ساعات الأسبوع'],
  'add_hours': ['Ajouter un créneau', 'إضافة فترة'],
  'closed': ['Repos', 'راحة'],
  'blocked_days': ['Jours bloqués', 'أيام محجوبة'],
  'block_day': ['Bloquer une date', 'حجب تاريخ'],
  'start_time': ['Heure de début', 'وقت البداية'],
  'end_time': ['Heure de fin', 'وقت النهاية'],
  'end_before_start': [
    "L'heure de fin doit être après le début.",
    'وقت النهاية يجب أن يكون بعد البداية.'
  ],
  'slot_conflict': [
    'Ce créneau chevauche un autre.',
    'هذه الفترة تتداخل مع أخرى.'
  ],
  'no_blocked_days': ['Aucune date bloquée.', 'لا توجد تواريخ محجوبة.'],
  'max_photos': ['Maximum 20 photos.', '20 صورة كحد أقصى.'],
  'min_one_zone': [
    "Gardez au moins une zone d'intervention.",
    'احتفظ بمنطقة تدخل واحدة على الأقل.'
  ],
  'sensitive_note': [
    'Pour modifier ces informations (nom, identité, adresse…), contactez le support : une nouvelle validation sera nécessaire.',
    'لتعديل هذه المعلومات (الاسم، الهوية، العنوان…) اتصل بالدعم: ستلزم مراجعة جديدة.'
  ],
  'portfolio': ['Mes réalisations', 'أعمالي'],
  'add_photo': ['Ajouter une photo', 'إضافة صورة'],
  'no_photos': ['Aucune photo pour le moment.', 'لا توجد صور بعد.'],
  'caption': ['Légende', 'التعليق'],
  'photo_too_big': [
    'Photo trop lourde (5 Mo maximum).',
    'الصورة كبيرة جدا (5 ميغابايت كحد أقصى).'
  ],
  'photo_formats': [
    'Formats acceptés : JPG, PNG, WEBP.',
    'الصيغ المقبولة: JPG وPNG وWEBP.'
  ],
  'public_profile': ['Mon profil public', 'ملفي العام'],
  'change_photo': ['Changer la photo', 'تغيير الصورة'],
  'all': ['Tous', 'الكل'],
  'filters': ['Filtres', 'تصفية'],
  'apply': ['Appliquer', 'تطبيق'],
  'reset': ['Réinitialiser', 'إعادة ضبط'],
  'price_min': ['Prix min (TND)', 'السعر الأدنى (دينار)'],
  'price_max': ['Prix max (TND)', 'السعر الأقصى (دينار)'],
  'available_on': ['Disponible le…', 'متاح يوم…'],
  'professionals': ['Professionnels', 'المهنيون'],
  'see_pros': ['Voir les professionnels', 'عرض المهنيين'],
  'no_pros': [
    'Aucun professionnel ne correspond à votre recherche.',
    'لا يوجد مهني يطابق بحثك.'
  ],
  'search_history': ['Recherches récentes', 'عمليات البحث الأخيرة'],
  'favorites': ['Favoris', 'المفضلة'],
  'no_favorites': ['Aucun favori pour le moment.', 'لا توجد مفضلة بعد.'],
  'reviews': ['Avis', 'التقييمات'],
  'no_reviews': ['Aucun avis pour le moment.', 'لا توجد تقييمات بعد.'],
  'gallery': ['Réalisations', 'الأعمال'],
  'about': ['À propos', 'نبذة'],
  'show_more': ['Voir plus', 'عرض المزيد'],
  'travel_fee_short': ['Déplacement :', 'التنقل:'],
  'no_services_public': [
    "Ce professionnel n'a pas encore publié de service.",
    'لم ينشر هذا المهني أي خدمة بعد.'
  ],
  'request_quote': ['Demander un devis', 'طلب عرض سعر'],
  'new_request': ['Nouvelle demande', 'طلب جديد'],
  'request_to': ['Destinataires', 'المستلمون'],
  'service_type_opt': [
    'Type de prestation (facultatif)',
    'نوع الخدمة (اختياري)'
  ],
  'need_description': ['Décrivez votre besoin', 'صف حاجتك'],
  'desc_too_short': [
    'Description trop courte (10 caractères minimum).',
    'الوصف قصير جدا (10 أحرف على الأقل).'
  ],
  'urgency': ['Urgence', 'الاستعجال'],
  'urg_flexible': ['Flexible', 'مرن'],
  'urg_soon': ['Bientôt', 'قريبا'],
  'urg_urgent': ['Urgent', 'عاجل'],
  'photos_section': ['Photos (5 maximum)', 'صور (5 كحد أقصى)'],
  'intervention_address': ["Adresse d'intervention", 'عنوان التدخل'],
  'choose_address': ['Choisissez une adresse', 'اختر عنوانا'],
  'preferred_date': ['Date souhaitée (facultatif)', 'التاريخ المفضل (اختياري)'],
  'slot': ['Créneau', 'الفترة'],
  'slot_morning': ['Matin', 'صباحا'],
  'slot_afternoon': ['Après-midi', 'بعد الظهر'],
  'slot_evening': ['Soir', 'مساء'],
  'recap': ['Récapitulatif', 'الملخص'],
  'send_request': ['Envoyer la demande', 'إرسال الطلب'],
  'request_sent': ['Demande envoyée', 'تم إرسال الطلب'],
  'request_number': ['Numéro de demande', 'رقم الطلب'],
  'view_requests': ['Retour à l\'accueil', 'العودة إلى الرئيسية'],
  'no_common_category': [
    "Ces professionnels n'ont pas de catégorie commune.",
    'ليس لهؤلاء المهنيين فئة مشتركة.'
  ],
  'my_requests': ['Mes demandes', 'طلباتي'],
  'requests_tab': ['Demandes', 'الطلبات'],
  'no_requests': ["Vous n'avez pas encore de demande.", 'ليس لديك طلبات بعد.'],
  'f_all': ['Toutes', 'الكل'],
  'f_active': ['En cours', 'جارية'],
  'f_done': ['Acceptées', 'مقبولة'],
  'f_closed': ['Clôturées', 'مغلقة'],
  'quotes_count': ['devis', 'عروض'],
  'rs_submitted': ['Envoyée', 'مرسل'],
  'rs_offers_received': ['Devis reçus', 'عروض مستلمة'],
  'rs_accepted': ['Devis accepté', 'تم قبول عرض'],
  'rs_declined': ['Déclinée', 'مرفوض'],
  'rs_cancelled': ['Annulée', 'ملغى'],
  'rs_expired': ['Expirée', 'منتهي'],
  'as_pending': ['À traiter', 'للمعالجة'],
  'as_offered': ['Devis envoyé', 'تم إرسال عرض'],
  'as_declined': ['Refusée', 'مرفوض'],
  'as_accepted': ['Acceptée', 'مقبول'],
  'as_closed': ['Clôturée', 'مغلق'],
  'os_sent': ['En attente', 'قيد الانتظار'],
  'os_accepted': ['Accepté', 'مقبول'],
  'os_declined': ['Refusé', 'مرفوض'],
  'os_expired': ['Expiré', 'منتهي'],
  'quotes': ['Devis reçus', 'العروض المستلمة'],
  'no_quotes_yet': ["Aucun devis pour l'instant.", 'لا توجد عروض بعد.'],
  'compare_quotes': ['Comparer les devis', 'مقارنة العروض'],
  'quote_detail': ['Détail du devis', 'تفاصيل العرض'],
  'total_price': ['Prix total', 'السعر الإجمالي'],
  'delay': ['Délai', 'المدة'],
  'days': ['jours', 'أيام'],
  'valid_until': ["Valable jusqu'au", 'صالح حتى'],
  'included': ['Prestations incluses', 'الخدمات المشمولة'],
  'best_price': ['Meilleur prix', 'أفضل سعر'],
  'accept_quote': ['Accepter ce devis', 'قبول العرض'],
  'decline_quote': ['Refuser', 'رفض'],
  'accept_confirm': [
    'Accepter ce devis ? Les autres devis seront refusés.',
    'قبول هذا العرض؟ سيتم رفض العروض الأخرى.'
  ],
  'quote_accepted_msg': [
    'Devis accepté. Planifiez maintenant le rendez-vous.',
    'تم قبول العرض. حدّد الآن الموعد.'
  ],
  'cancel_request': ['Annuler la demande', 'إلغاء الطلب'],
  'cancel_confirm': ['Annuler cette demande ?', 'إلغاء هذا الطلب؟'],
  'yes': ['Oui', 'نعم'],
  'no': ['Non', 'لا'],
  'sent_to': ['Envoyée à', 'مرسلة إلى'],
  'professional': ['Professionnel', 'مهني'],
  'requests_received': ['Demandes reçues', 'الطلبات المستلمة'],
  'no_received': ['Aucune demande reçue.', 'لا توجد طلبات مستلمة.'],
  'pf_new': ['Nouvelles', 'جديدة'],
  'pf_offered': ['Devis envoyés', 'عروض مرسلة'],
  'pf_accepted': ['Acceptées', 'مقبولة'],
  'pf_other': ['Autres', 'أخرى'],
  'send_quote': ['Envoyer un devis', 'إرسال عرض'],
  'decline_request': ['Refuser la demande', 'رفض الطلب'],
  'decline_reason': ['Motif (facultatif)', 'السبب (اختياري)'],
  'quote_lines': ['Lignes du devis', 'بنود العرض'],
  'line_label': ['Prestation', 'الخدمة'],
  'line_amount': ['Montant (TND)', 'المبلغ (دينار)'],
  'add_line': ['Ajouter une ligne', 'إضافة بند'],
  'delay_days': ['Délai (jours)', 'المدة (أيام)'],
  'valid_days': ['Validité (jours, 1 à 30)', 'الصلاحية (أيام، من 1 إلى 30)'],
  'message_opt': ['Message au client (facultatif)', 'رسالة للحريف (اختياري)'],
  'quote_sent': ['Devis envoyé.', 'تم إرسال العرض.'],
  'my_quote': ['Mon devis', 'عرضي'],
  'client_address': ['Adresse du client', 'عنوان الحريف'],
  'address_after_accept': [
    "L'adresse précise s'affiche après acceptation du devis.",
    'يظهر العنوان الدقيق بعد قبول العرض.'
  ],
  'request_declined_msg': ['Demande refusée.', 'تم رفض الطلب.'],
  'invalid_lines': [
    'Ajoutez au moins une ligne avec un montant.',
    'أضف بندا واحدا على الأقل بمبلغ.'
  ],
  'location': ['Lieu', 'المكان'],
  'select_pros': ['Choisir plusieurs professionnels', 'اختيار عدة مهنيين'],
  'quote_to_n': ['Demander un devis à', 'طلب عرض من'],
  'max_5_pros': ['Maximum 5 professionnels.', '5 مهنيين كحد أقصى.'],
  'bs_scheduled': ['Programmée', 'مبرمجة'],
  'bs_pro_on_way': ['En route', 'في الطريق'],
  'bs_in_progress': ['En cours', 'قيد التنفيذ'],
  'bs_awaiting_confirmation': ['À confirmer', 'بانتظار التأكيد'],
  'bs_completed': ['Terminée', 'منتهية'],
  'bs_payment_pending': ['Paiement en attente', 'الدفع قيد الانتظار'],
  'bs_paid': ['Payée', 'مدفوعة'],
  'bs_cancelled': ['Annulée', 'ملغاة'],
  'bs_disputed': ['Litige', 'نزاع'],
  'bs_refunded': ['Remboursée', 'مسترجعة'],
  'seg_requests': ['Demandes', 'الطلبات'],
  'seg_bookings': ['Réservations', 'الحجوزات'],
  'no_bookings': ['Aucune réservation.', 'لا توجد حجوزات.'],
  'bf_active': ['À venir / en cours', 'القادمة / الجارية'],
  'bf_done': ['Terminées', 'المنتهية'],
  'bf_cancelled': ['Annulées', 'الملغاة'],
  'schedule_visit': ['Planifier le rendez-vous', 'تحديد الموعد'],
  'reschedule_booking': ['Demander un changement de date', 'طلب تغيير الموعد'],
  'reschedule_requested': [
    'Demande de changement envoyée.',
    'تم إرسال طلب تغيير الموعد.'
  ],
  'reschedule_pending': [
    'Demande de changement en attente',
    'طلب تغيير الموعد قيد الانتظار'
  ],
  'reschedule_accepted': [
    'Le rendez-vous a été reprogrammé.',
    'تم تغيير موعد الحجز.'
  ],
  'reschedule_accept': ['Accepter', 'قبول'],
  'reschedule_decline': ['Refuser', 'رفض'],
  'withdraw_request': ['Retirer la demande', 'سحب الطلب'],
  'pick_date': ['Choisissez un jour', 'اختر يوما'],
  'pick_time': ['Choisissez une heure', 'اختر ساعة'],
  'no_slots': [
    'Aucun créneau disponible dans les 14 prochains jours.',
    'لا توجد فترات متاحة في الأيام الـ14 القادمة.'
  ],
  'confirm_booking': ['Confirmer le rendez-vous', 'تأكيد الموعد'],
  'booking_created': ['Rendez-vous confirmé.', 'تم تأكيد الموعد.'],
  'view_booking': ['Voir la réservation', 'عرض الحجز'],
  'appointment': ['Rendez-vous', 'الموعد'],
  'agreed_price': ['Prix convenu', 'السعر المتفق عليه'],
  'estimated_duration': ['Durée estimée : 2 h', 'المدة التقديرية: ساعتان'],
  'history': ['Historique', 'السجل'],
  'act_on_way': ['Je suis en route', 'أنا في الطريق'],
  'act_start': ['Démarrer la prestation', 'بدء الخدمة'],
  'act_finish': ['Prestation terminée', 'انتهت الخدمة'],
  'act_confirm': [
    'Confirmer que la prestation est terminée',
    'تأكيد انتهاء الخدمة'
  ],
  'act_cancel': ['Annuler la réservation', 'إلغاء الحجز'],
  'cancel_booking_confirm': ['Annuler cette réservation ?', 'إلغاء هذا الحجز؟'],
  'cancel_reason': ['Motif (facultatif)', 'السبب (اختياري)'],
  'cancelled_by_client': ['Annulée par le client', 'ألغاها الحريف'],
  'cancelled_by_professional': [
    'Annulée par le professionnel',
    'ألغاها المهني'
  ],
  'booking_note_pay': [
    'Le paiement se fait directement avec le professionnel (espèces). Il confirmera la réception.',
    'الدفع يتم مباشرة مع المهني (نقدا). سيؤكد استلامه.'
  ],
  'messages': ['Messages', 'الرسائل'],
  'type_message': ['Écrire un message…', 'اكتب رسالة…'],
  'no_conversations': ['Aucune conversation.', 'لا توجد محادثات.'],
  'write_to_client': ['Écrire au client', 'مراسلة الحريف'],
  'write_message': ['Envoyer un message', 'إرسال رسالة'],
  'notifications': ['Notifications', 'الإشعارات'],
  'no_notifications': ['Aucune notification.', 'لا توجد إشعارات.'],
  'mark_all_read': ['Tout marquer comme lu', 'تعليم الكل كمقروء'],
  'photo': ['Photo', 'صورة'],
  'client': ['Client', 'حريف'],
  'n_request_received': ['Nouvelle demande reçue', 'طلب جديد'],
  'n_offer_received': ['Vous avez reçu un devis', 'وصلك عرض سعر'],
  'n_offer_accepted': ['Votre devis a été accepté', 'تم قبول عرضك'],
  'n_offer_declined': ["Votre devis n'a pas été retenu", 'لم يتم اختيار عرضك'],
  'n_request_cancelled': ['Une demande a été annulée', 'تم إلغاء طلب'],
  'n_booking_created': ['Nouvelle réservation', 'حجز جديد'],
  'n_booking_status': ['Réservation :', 'الحجز:'],
  'n_booking_reminder': [
    'Rappel : votre rendez-vous approche.',
    'تذكير: موعدك قريب.'
  ],
  'n_booking_reschedule_requested': [
    'Une demande de changement de rendez-vous attend votre réponse.',
    'هناك طلب تغيير موعد بانتظار ردك.'
  ],
  'n_booking_reschedule_updated': [
    'La demande de changement de rendez-vous a été mise à jour.',
    'تم تحديث طلب تغيير الموعد.'
  ],
  'n_commerce_support_new': [
    'Un client a envoyé une demande d’assistance.',
    'أرسل أحد العملاء طلب مساعدة.'
  ],
  'n_commerce_support_updated': [
    'Votre demande d’assistance a été mise à jour.',
    'تم تحديث طلب المساعدة.'
  ],
  'n_message': ['Nouveau message', 'رسالة جديدة'],
  'subscription': ['Mon abonnement', 'اشتراكي'],
  'revenue': ['Mes revenus', 'مداخيلي'],
  'my_payments': ['Mes paiements', 'مدفوعاتي'],
  'sub_active_until': ["Abonnement actif jusqu'au", 'اشتراك فعّال حتى'],
  'sub_days_left': ['jours restants', 'أيام متبقية'],
  'sub_inactive': [
    'Aucun abonnement actif. Votre profil est masqué aux clients.',
    'لا يوجد اشتراك فعّال. ملفك مخفي عن الحرفاء.'
  ],
  'sub_pending': [
    'Paiement en attente de confirmation',
    'الدفع في انتظار التأكيد'
  ],
  'sub_plans': ['Choisissez une formule', 'اختر صيغة'],
  'sub_subscribe': ['Souscrire', 'اشترك'],
  'sub_per_month': ['TND / mois', 'دينار / شهر'],
  'sub_months': ['mois', 'أشهر'],
  'sub_reference': ['Référence de paiement', 'مرجع الدفع'],
  'sub_cancel_request': ['Annuler cette demande', 'إلغاء هذا الطلب'],
  'sub_history': ['Historique', 'السجل'],
  'sub_status_active': ['Actif', 'فعّال'],
  'sub_status_pending_payment': ['En attente de paiement', 'في انتظار الدفع'],
  'sub_status_expired': ['Expiré', 'منتهي'],
  'sub_status_cancelled': ['Annulé', 'ملغى'],
  'sub_requested': [
    'Demande enregistrée. Effectuez le paiement avec la référence ci-dessous.',
    'تم تسجيل الطلب. أنجز الدفع بالمرجع أدناه.'
  ],
  'online_soon': [
    'Le paiement en ligne sera disponible bientôt.',
    'الدفع الإلكتروني سيتوفر قريبا.'
  ],
  'sub_banner': [
    'Abonnez-vous pour apparaître dans les résultats des clients.',
    'اشترك لتظهر في نتائج الحرفاء.'
  ],
  'sub_confirm': ['Demander cet abonnement ?', 'طلب هذا الاشتراك؟'],
  'receipt': ['Reçu', 'وصل'],
  'receipt_note': [
    "Document de suivi, à faire valider par un comptable avant tout usage fiscal.",
    'وثيقة متابعة، يجب التثبت منها مع محاسب قبل أي استعمال جبائي.'
  ],
  'rev_total': ['Total encaissé', 'المجموع المقبوض'],
  'rev_month': ['Ce mois-ci', 'هذا الشهر'],
  'rev_count': ['Prestations payées', 'الخدمات المدفوعة'],
  'rev_pending': ['À encaisser', 'في انتظار القبض'],
  'no_payments': ['Aucun paiement pour le moment.', 'لا توجد مدفوعات بعد.'],
  'act_mark_paid': ['Paiement reçu en espèces', 'تم استلام الدفع نقدا'],
  'pay_method_cash': ['Espèces', 'نقدا'],
  'pay_method_transfer': ['Virement', 'تحويل'],
  'pay_method_d17': ['D17', 'D17'],
  'pay_method_online': ['En ligne', 'عبر الإنترنت'],
  'pay_method_trial': ['Essai gratuit', 'فترة تجريبية'],
  'n_subscription_activated': [
    'Votre abonnement est activé',
    'تم تفعيل اشتراكك'
  ],
  'n_subscription_expiring': [
    'Votre abonnement expire bientôt',
    'اشتراكك سينتهي قريبا'
  ],
  'n_subscription_expired': ['Votre abonnement a expiré', 'انتهى اشتراكك'],
  'rate_service': ['Évaluer la prestation', 'تقييم الخدمة'],
  'your_rating': ['Votre note', 'تقييمك'],
  'comment_opt': ['Commentaire (facultatif)', 'تعليق (اختياري)'],
  'send_review': ['Publier mon avis', 'نشر تقييمي'],
  'review_thanks': ['Merci pour votre avis.', 'شكرا على تقييمك.'],
  'reply': ['Répondre', 'ردّ'],
  'your_reply': ['Votre réponse', 'ردّك'],
  'pro_reply': ['Réponse du professionnel', 'ردّ المهني'],
  'report': ['Signaler', 'إبلاغ'],
  'report_sent': ['Signalement envoyé. Merci.', 'تم إرسال البلاغ. شكرا.'],
  'report_reason': ['Motif', 'السبب'],
  'rr_abusive': ['Contenu abusif', 'محتوى مسيء'],
  'rr_spam': ['Spam', 'رسائل مزعجة'],
  'rr_fraud': ['Fraude', 'احتيال'],
  'rr_inappropriate': ['Inapproprié', 'غير لائق'],
  'rr_other': ['Autre', 'آخر'],
  'details_opt': ['Détails (facultatif)', 'تفاصيل (اختياري)'],
  'min_rating': ['Note minimale', 'أدنى تقييم'],
  'rating_and_up': ['et plus', 'فأكثر'],
  'report_problem': ['Signaler un problème', 'الإبلاغ عن مشكلة'],
  'view_dispute': ['Voir le litige', 'عرض النزاع'],
  'dispute': ['Litige', 'نزاع'],
  'dr_not_done': ['Prestation non réalisée', 'الخدمة لم تُنجز'],
  'dr_late': ['Retard important', 'تأخير كبير'],
  'dr_poor_quality': ['Travail non conforme', 'عمل غير مطابق'],
  'dr_price': ['Désaccord sur le prix', 'خلاف حول السعر'],
  'dr_payment': ['Problème de paiement', 'مشكل في الدفع'],
  'dr_abuse': ['Comportement abusif', 'سلوك مسيء'],
  'dr_other': ['Autre problème', 'مشكل آخر'],
  'ds_open': ['Ouvert', 'مفتوح'],
  'ds_in_review': ["En cours d'examen", 'قيد الفحص'],
  'ds_resolved': ['Résolu', 'تم الحل'],
  'ds_closed': ['Clos', 'مغلق'],
  'dispute_describe': [
    'Décrivez le problème (10 caractères minimum)',
    'صف المشكل (10 أحرف على الأقل)'
  ],
  'dispute_open_btn': ['Ouvrir le litige', 'فتح النزاع'],
  'dispute_opened_msg': [
    "Litige ouvert. L'équipe Houmti va l'examiner.",
    'تم فتح النزاع. سيفحصه فريق حومتي.'
  ],
  'dispute_response': ['Votre version des faits', 'روايتك للوقائع'],
  'send': ['Envoyer', 'إرسال'],
  'resolution': ['Décision', 'القرار'],
  'dispute_note': [
    'Les opérations de paiement sont suspendues pendant le litige.',
    'عمليات الدفع معلّقة أثناء النزاع.'
  ],
  'opened_by_you': ['Ouvert par vous', 'فتحته أنت'],
  'opened_by_other': ["Ouvert par l'autre partie", 'فتحه الطرف الآخر'],
  'n_review_received': ['Vous avez reçu un nouvel avis', 'وصلك تقييم جديد'],
  'n_dispute_resolved': ['Un litige a été résolu', 'تم حل نزاع'],
  'today': ["Aujourd'hui", 'اليوم'],
  'tagline': [
    'Tout votre quartier, à portée de main',
    'كل حومتك في متناول يدك'
  ],
  'brand': ['Houmti', 'حومتي'],
  'delete_account': ['Supprimer mon compte', 'حذف حسابي'],
  'delete_account_text': [
    'Votre compte sera fermé : vous ne pourrez plus vous connecter et vous ne serez plus visible. L\'historique de vos commandes, réservations et paiements est gardé pour le suivi. Pour effacer aussi vos données personnelles, écrivez à aouchteti2@gmail.com.',
    'حسابك باش يتسكّر: ما عادش تنجم تدخل وما عادش تبان. تاريخ الطلبات والحجوزات والخلاص يبقى محفوظ للمتابعة. باش تفسخ معطياتك الشخصية زادة، ابعث لـ aouchteti2@gmail.com.'
  ],
  'delete_forever': ['Fermer mon compte', 'سكّر حسابي'],
  'product_delete': ['Supprimer le produit', 'فسخ المنتوج'],
  'product_delete_hint': ['il disparaît de votre boutique. Les anciennes commandes restent dans l\'historique.', 'ينحّى من الحانوت. الطلبات القديمة تبقى في التاريخ.'],
  'product_deleted': ['Produit supprimé', 'تفسخ المنتوج'],
  'product_reactivate': ['Remettre en vente', 'رجّعو للبيع'],
  'cart_add_more': ['Ajouter d\'autres produits', 'زيد منتوجات أخرى'],
  'cart_order_now': ['Commander', 'اطلب توّا'],
  'cart_order_here': ['Commander chez cette boutique', 'اطلب من الحانوت هذا'],
  'cart_add': ['Ajouter', 'زيد'],
  'cart_added': ['Ajouté au panier 🛍️', 'تزاد للسلة 🛍️'],
  'cart_clear': ['Vider le panier', 'فرّغ السلة'],
  'cart_empty_title': ['Votre panier est vide', 'السلة فارغة'],
  'cart_empty_hint': ['Ouvrez un commerce et appuyez sur « Ajouter » pour remplir votre panier.', 'حلّ حانوت واضغط على « زيد » باش تعبّي السلة.'],
  'flash_see_shop': ['Voir la boutique', 'شوف الحانوت'],
  'flash_product': ['Produit en vente flash', 'المنتوج في الفلاش'],
  'flash_product_hint': ['Choisissez un produit et son prix flash. Les clients le voient tout de suite et peuvent le commander.', 'اختار منتوج وسومو في الفلاش. الحرفاء يشوفوه توّا وينجمو يطلبوه.'],
  'flash_price': ['Prix flash (DT)', 'سوم الفلاش (د)'],
  'flash_price_normal': ['Prix normal :', 'السوم العادي :'],
  'flash_price_error': ['Mettez un prix plus bas que le prix normal.', 'حط سوم أقل من السوم العادي.'],
  'online_title': ['Je suis en ligne', 'أنا متوفر توّا'],
  'online_explain': ['Activez « En ligne » quand vous êtes prêt à servir : votre fiche passe en tête avec un point vert chez les clients de votre zone, pendant la durée choisie (jusqu\'à 24 h). Désactivez quand vous êtes occupé.', 'فعّل « متوفر » كي تكون حاضر تخدم: الفيش متاعك تطلع الأولى بنقطة خضراء عند حرفاء الحومة، للمدة اللي تختارها (حتى 24 سوايع). سكّرها كي تكون مشغول.'],
  'delivery_on': ['Activée', 'مفعّلة'],
  'delivery_off': ['Désactivée', 'موش مفعّلة'],
  'delivery_on_title': ['Livraison activée ✅', 'التوصيل مفعّل ✅'],
  'delivery_off_title': ['Livraison désactivée', 'التوصيل موش مفعّل'],
  'delivery_simple_hint': ['Mettez vos frais, activez, puis Enregistrer. Les clients voient « Livraison » sur votre boutique.', 'حط المصاريف، فعّل، وبعد سجّل. الحرفاء يشوفو « توصيل » في الحانوت.'],
  'delivery_zones_optional': ['Zones desservies (facultatif)', 'المناطق (اختياري)'],
  'delivery_save_on': ['Activer et enregistrer', 'فعّل وسجّل'],
  'address_pick_zone': ['Choisissez le gouvernorat et la délégation.', 'اختار الولاية والمعتمدية.'],
  'street_simple': ['Rue et numéro', 'النهج والنومرو'],
  'add_to_calendar': ['Ajouter à mon agenda', 'زيد للأجندة'],
  'ago_now': ["À l'instant", 'توّا'],
  'ago_prefix': ['Il y a', 'من'],
  'cb_booking_word': ['Réservation', 'حجز'],
  'cb_confirmed_client': ['confirmée ✅ Houmti vous le rappelle la veille, 2 h et 30 min avant.', 'مأكد ✅ حومتي تفكرك نهار قبل، ساعتين و 30 دقيقة قبل.'],
  'cb_confirmed_shop': ['client prévenu 2 h et 30 min avant.', 'الحريف يوصلو تذكير ساعتين و 30 دقيقة قبل.'],
  'cb_pending_client': ['⏳ En attente : la boutique doit accepter votre réservation. Vous recevrez une notification.', '⏳ في الانتظار: الحانوت لازم يقبل الحجز. باش يوصلك إشعار.'],
  'cb_pending_shop': ['⏳ Nouvelle demande : acceptez ou refusez pour prévenir le client.', '⏳ طلب جديد: اقبل ولا ارفض باش يوصل الخبر للحريف.'],
  'chat_with_client': ['Écrire au client', 'ابعث للحريف'],
  'chat_with_shop': ['Écrire à la boutique', 'ابعث للحانوت'],
  'client_word': ['Client', 'حريف'],
  'commerce_chat_private': ['Discussion privée entre vous et l\'autre personne de la commande. 1000 caractères max par message.', 'محادثة خاصة بينك وبين الطرف الآخر متاع الطلبية. 1000 حرف أقصى في الميساج.'],
  'days_word': ['jours', 'أيام'],
  'filter_all': ['Tout', 'الكل'],
  'filter_bookings': ['Rendez-vous', 'مواعيد'],
  'filter_messages': ['Messages', 'ميساجات'],
  'filter_offers': ['Offres', 'عروض'],
  'filter_orders': ['Commandes', 'طلبيات'],
  'filter_requests': ['Devis', 'ديفي'],
  'filter_unread': ['Non lues', 'موش مقرية'],
  'in_word': ['Dans', 'بعد'],
  'notif_deleted_n': ['notifications supprimées', 'إشعار تفسخو'],
  'notif_word': ['notification(s)', 'إشعار'],
  'older': ['Plus ancien', 'قديم'],
  'this_week': ['Cette semaine', 'هالجمعة'],
  'order_client': ['Client', 'الحريف'],
  'order_shop': ['Boutique', 'الحانوت'],
  'order_items': ['Articles', 'المنتوجات'],
  'order_next_step': ['À faire maintenant', 'شنوّة تعمل توّا'],
  'order_hint_pending': ['Nouvelle commande ! Acceptez-la pour que le client soit prévenu.', 'طلبية جديدة! اقبلها باش يوصل الخبر للحريف.'],
  'order_hint_accepted': ['Commencez la préparation quand vous êtes prêt.', 'ابدا التحضير كي تكون حاضر.'],
  'order_hint_preparing': ['Quand tout est prêt, appuyez sur « Prête » : le client est prévenu.', 'كي يكون كل شي حاضر، اضغط « جاهزة »: الحريف يوصلو خبر.'],
  'order_hint_ready': ['Remettez la commande au client (ou au livreur) puis terminez-la.', 'سلّم الطلبية للحريف (ولا للموزع) وبعد كمّلها.'],
  'order_hint_picked_up': ['Le livreur a la commande : passez « En route ».', 'الموزع خذا الطلبية: حطها « في الطريق ».'],
  'order_hint_on_the_way': ['Quand le client a reçu sa commande, terminez-la.', 'كي يوصل الحريف طلبيتو، كمّلها.'],
  'step_pending': ['Reçue', 'وصلت'],
  'step_preparing': ['Préparation', 'تحضير'],
  'step_ready': ['Prête', 'جاهزة'],
  'step_on_the_way': ['En route', 'في الطريق'],
  'step_completed': ['Terminée', 'كملت'],
  'period_3months': ['3 mois', '3 شهور'],
  'period_all': ['Tout', 'الكل'],
  'period_month': ['Ce mois', 'هالشهر'],
  'rem_30m': ['dans 30 min', 'بعد 30 دقيقة'],
  'rem_2h': ['dans 2 h', 'بعد ساعتين'],
  'rem_24h': ['demain', 'غدوة'],
  'rem_client_arrives': ['Un client arrive', 'حريف جاي'],
  'rem_your_booking': ['Votre réservation', 'الحجز متاعك'],
  'rev_history': ['Historique des encaissements', 'تاريخ المداخيل'],
  'rev_pending_hint': ['« À encaisser » = commandes et rendez-vous acceptés pas encore payés.', '« باش يتخلص » = طلبيات ومواعيد مقبولة مازالت ما تخلصتش.'],
  'rev_type_booking': ['Rendez-vous', 'موعد'],
  'rev_type_invoice': ['Facture', 'فاتورة'],
  'rev_type_order': ['Commande', 'طلبية'],
  'seg_orders_hint': ['Achats en boutique', 'شراء من الحوانت'],
  'seg_bookings_hint': ['Coiffeur, lavage…', 'حجّام، غسيل…'],
  'seg_quotes_hint': ['Prix des pros', 'أسوام الحرفيين'],
  'seg_appointments_hint': ['Pro à domicile', 'حرفي للدار'],
  'select_all': ['Tout', 'الكل'],
  'select_none': ['Aucun', 'حتى واحد'],
  'select_word': ['Sélectionner', 'اختار'],
  'selected_word': ['sélectionnée(s)', 'مختارة'],
  'appt_now': ['Maintenant', 'توّا'],
  'days_short': ['j', 'يوم'],
  'appt_next': ['Prochain rendez-vous ✅', 'الموعد الجاي ✅'],
  'appt_waiting': ['En attente de réponse ⏳', 'في انتظار الجواب ⏳'],
  'appt_in': ['dans', 'بعد'],
  'appt_at': ['à', 'على'],
  'appt_alarm_30': ['Votre rendez-vous est dans 30 minutes !', 'موعدك بعد 30 دقيقة!'],
  'appt_alarm_2h': ['Votre rendez-vous est dans 2 heures', 'موعدك بعد ساعتين'],
  'ok_word': ["D'accord", 'باهي'],
  'zone_ask_title': ['Quelle est votre 7ouma ?', 'وين حومتك؟'],
  'zone_ask_hint': ['Pour recevoir les promos et ventes flash des commerces près de chez vous.', 'باش توصلك البروموات والفلاش متاع الحوانت القريبة منك.'],
  'later_word': ['Plus tard', 'من بعد'],
  'notif_and': ['et', 'و'],
  'notif_more': ['autre(s)', 'أخرى'],
  'notif_new_many': ['nouvelles notifications', 'إشعارات جدد'],
  'see_shop': ['Voir la boutique', 'شوف الحانوت'],
  'see_products': ['Produits', 'المنتوجات'],
  'my_prestations': ['Mes prestations', 'خدماتي'],
  'account_deleted': ['Votre compte a été fermé.', 'تسكّر حسابك.'],
  'mini_map': ['Sur la carte', 'على الخريطة'],
  'book_title': ['Réserver', 'احجز'],
  'cb_service': ['Prestation (facultatif)', 'الخدمة (اختياري)'],
  'cb_day': ['Quel jour ?', 'أي يوم؟'],
  'cb_time': ['À quelle heure ?', 'في أي ساعة؟'],
  'cb_people': ['Nombre de personnes', 'عدد الأشخاص'],
  'cb_note': ['Un message pour le commerce', 'رسالة للمحل'],
  'cb_note_hint': [
    'Ex. : voiture SUV, lavage intérieur…',
    'مثال: سيارة رباعية الدفع، غسيل داخلي…'
  ],
  'cb_pick_time': ['Choisissez une heure', 'اختر ساعة'],
  'cb_confirm': ['Réserver', 'احجز'],
  'cb_no_slot': [
    'Aucun créneau libre ce jour-là. Essayez un autre jour.',
    'لا يوجد وقت متاح في هذا اليوم. جرّب يوما آخر.'
  ],
  'cb_sent_title': ['Réservation envoyée !', 'تم إرسال الحجز!'],
  'cb_sent_sub': [
    'Le commerce va confirmer. Vous recevrez une notification.',
    'سيؤكد المحل الحجز. ستصلك إشعار.'
  ],
  'cb_none': ['Aucune réservation pour le moment.', 'لا توجد حجوزات حاليا.'],
  'cb_mine': ['Mes réservations', 'حجوزاتي'],
  'cb_my_shop': ['Réservations', 'الحجوزات'],
  'cb_accept': ['Confirmer', 'تأكيد'],
  'cb_refuse': ['Refuser', 'رفض'],
  'cb_done': ['Terminée', 'انتهى'],
  'cb_no_show': ['Client absent', 'الحريف لم يحضر'],
  'cb_settings': ['Réglages réservation', 'إعدادات الحجز'],
  'cb_accept_toggle': ['Accepter les réservations', 'قبول الحجوزات'],
  'cb_accept_sub': [
    'Les clients pourront réserver une heure (lavage, coiffure, table…).',
    'يمكن للحرفاء حجز موعد (غسيل، حلاقة، طاولة…).'
  ],
  'cb_slot_length': ['Durée d’un créneau', 'مدة كل موعد'],
  'cb_capacity': ['Clients en même temps', 'عدد الحرفاء في نفس الوقت'],
  'cb_capacity_sub': [
    'Ex. : 2 postes de lavage = 2',
    'مثال: مكانان للغسيل = 2'
  ],
  'cb_hours_hint': [
    'Les créneaux suivent vos horaires (Mes horaires).',
    'المواعيد تتبع أوقات عملك (أوقات العمل).'
  ],
  'seg_shops': ['Commerces', 'المحلات'],
  'cbs_pending': ['En attente', 'في الانتظار'],
  'cbs_confirmed': ['Confirmée', 'مؤكد'],
  'cbs_declined': ['Refusée', 'مرفوض'],
  'cbs_cancelled': ['Annulée', 'ملغى'],
  'cbs_done': ['Terminée', 'انتهى'],
  'cbs_no_show': ['Absent', 'غائب'],
  'n_cbooking_new': [
    'Nouvelle réservation dans votre commerce',
    'حجز جديد في محلك'
  ],
  'n_cbooking_status': ['Réservation :', 'الحجز:'],
  'done_ok': ['C’est fait.', 'تم.'],
  'open_now': ['Ouvert', 'مفتوح'],
  'closed_now': ['Fermé', 'مغلق'],
  'call': ['Appeler', 'اتصل'],
  'directions': ['Itinéraire', 'الطريق'],
  'services_word': ['Services', 'خدمات'],
  'commerces_word': ['Commerces', 'محلات'],
  'commerces_near': ['Commerces de votre quartier', 'محلات حومتك'],
  'kind_section': ['Vous êtes', 'أنت'],
  'i_am_service': ['Prestataire de services', 'مقدّم خدمات'],
  'kind_service_sub': [
    'Plombier, électricien, ménage… Vous recevez des demandes de devis.',
    'سبّاك، كهربائي، تنظيف… تستقبل طلبات عروض أسعار.'
  ],
  'i_am_commerce': ['Commerçant', 'صاحب محل'],
  'kind_commerce_sub': [
    'Restaurant, lavage auto, fruits et légumes… Les clients vous trouvent et vous appellent.',
    'مطعم، غسيل سيارات، خضر وغلال… الحرفاء يجدونك ويتصلون بك.'
  ],
  'commerce_tip': [
    'Soignez votre fiche pour attirer les clients',
    'حسّن صفحتك لجذب الحرفاء'
  ],
  'my_hours': ['Mes horaires', 'أوقات العمل'],
  'my_photos': ['Mes photos', 'صوري'],
  'quote_short': ['Devis', 'عرض سعر'],
  'explore': ['Explorer', 'استكشف'],
  'all_services': ['Tous', 'الكل'],
  'pros_available': ['professionnels disponibles', 'مهني متوفر'],
  'near_me': ['Près de moi', 'قريب مني'],
  'no_pros_hint': [
    'Aucun professionnel ici pour le moment. Essayez une autre zone ou un autre service.',
    'لا يوجد مهني هنا حاليا. جرّب منطقة أو خدمة أخرى.'
  ],
  'loading': ['Chargement…', 'جار التحميل…'],
  'search_for': ['Rechercher', 'ابحث عن'],
  'what_need': ['De quoi avez-vous besoin aujourd\'hui ?', 'ماذا تحتاج اليوم؟'],
  'how_title': ['Comment ça marche ?', 'كيف يعمل؟'],
  'how_1': ['Choisissez un service', 'اختر خدمة'],
  'how_1_sub': [
    'Voyez les pros autour de vous sur la carte.',
    'شاهد المهنيين القريبين منك على الخريطة.'
  ],
  'how_2': ['Recevez des devis', 'استقبل عروض أسعار'],
  'how_2_sub': [
    'Envoyez votre demande, les pros vous répondent.',
    'أرسل طلبك ويجيبك المهنيون.'
  ],
  'how_3': ['Choisissez et réservez', 'اختر واحجز'],
  'how_3_sub': [
    'Comparez, acceptez le meilleur, fixez le rendez-vous.',
    'قارن، اقبل الأفضل، وحدّد الموعد.'
  ],
  'step_sent': ['Envoyée', 'أُرسلت'],
  'step_quotes': ['Devis reçus', 'عروض وصلت'],
  'step_accepted': ['Accepté', 'مقبول'],
  'step_received': ['Reçue', 'وصلت'],
  'step_quoted': ['Devis envoyé', 'عرض مُرسل'],
  'step_won': ['Accepté', 'مقبول'],
  'hint_c_waiting': [
    'Les pros préparent leurs devis…',
    'المهنيون يحضّرون عروضهم…'
  ],
  'hint_c_offers': ['Comparez les devis et choisissez', 'قارن العروض واختر'],
  'hint_c_accepted': [
    'Devis accepté : suivez votre rendez-vous',
    'العرض مقبول: تابع موعدك'
  ],
  'hint_closed': ['Demande terminée', 'الطلب انتهى'],
  'hint_p_new': [
    'Nouvelle demande : envoyez votre devis',
    'طلب جديد: أرسل عرض السعر'
  ],
  'hint_p_offered': [
    'Devis envoyé : en attente du client',
    'العرض مُرسل: في انتظار الحريف'
  ],
  'hint_p_accepted': [
    'Le client a accepté : organisez le rendez-vous',
    'الحريف قبل: نظّم الموعد'
  ],
  'new_requests': ['Nouvelles demandes', 'طلبات جديدة'],
  'accepted_requests': ['Devis acceptés', 'عروض مقبولة'],
  'verified': ['Vérifié par Houmti', 'تم التحقق منه من طرف حومتي'],
  'reviews_word': ['avis', 'تقييم'],
  'welcome_on': ['Bienvenue sur', 'مرحبا بك في'],
  'promo_title': [
    'Tout votre quartier, dans une seule app',
    'كل حومتك في تطبيق واحد'
  ],
  'promo_sub': [
    'Plombiers, restaurants, lavage auto, fruits et légumes…',
    'سبّاكون، مطاعم، غسيل سيارات، خضر وغلال…'
  ],
  'see_all': ['Tout voir', 'عرض الكل'],
  'popular_services': ['Services populaires', 'الخدمات الأكثر طلبا'],
  'yesterday': ['Hier', 'أمس'],
  'typing': ['est en train d’écrire…', 'يكتب الآن…'],
  'seen': ['Vu', 'تمت المشاهدة'],
  'sent': ['Envoyé', 'أُرسلت'],
  'copied': ['Message copié', 'تم نسخ الرسالة'],
  'say_hello': ['Envoyez le premier message 👋', 'أرسل أول رسالة 👋'],
  'n_pro_approved': ['Votre dossier est approuvé', 'تمت المصادقة على ملفك'],
  'n_pro_correction_requested': [
    'Votre dossier doit être corrigé',
    'ملفك يحتاج إلى تصحيح'
  ],
  'n_pro_rejected': ["Votre dossier n'a pas été accepté", 'لم يتم قبول ملفك'],
  'n_pro_suspended': [
    'Votre compte professionnel est suspendu',
    'تم إيقاف حسابك المهني'
  ],
  'map': ['Carte', 'الخريطة'],
  'my_position': ['Ma position', 'موقعي'],
  'max_distance': ['Distance maximale', 'أقصى مسافة'],
  'km': ['km', 'كم'],
  'loc_denied': [
    'Autorisez la localisation dans les paramètres du téléphone.',
    'فعّل صلاحية الموقع من إعدادات الهاتف.'
  ],
  'loc_off': [
    'Activez la localisation (GPS) du téléphone.',
    'فعّل خدمة الموقع (GPS) في الهاتف.'
  ],
  'loc_error': [
    'Position introuvable. Réessayez.',
    'تعذر تحديد الموقع. أعد المحاولة.'
  ],
  'pros_in_area': ['Professionnels dans cette zone', 'المهنيون في هذه المنطقة'],
  'set_position': ['Ma position sur la carte', 'موقعي على الخريطة'],
  'position_hint': [
    'Touchez la carte pour placer votre lieu de travail. Les clients verront ce point.',
    'المس الخريطة لتحديد مكان عملك. سيرى الحرفاء هذه النقطة.'
  ],
  'use_gps': ['Utiliser ma position actuelle', 'استعمال موقعي الحالي'],
  'save_position': ['Enregistrer la position', 'حفظ الموقع'],
  'clear_position': ['Effacer', 'مسح'],
  'position_saved': ['Position enregistrée.', 'تم حفظ الموقع.'],
  'position_none': [
    'Position approximative (centre du gouvernorat)',
    'موقع تقريبي (مركز الولاية)'
  ],
  'position_set': ['Position exacte définie', 'تم تحديد الموقع الدقيق'],
  'edit': ['Modifier', 'تعديل'],
  'houma_empty': [
    'Rien encore dans votre 7ouma pour ce choix.',
    'لا يوجد شيء بعد في حومتك لهذا الاختيار.'
  ],
  'houma_widen': ['Voir plus loin', 'عرض أبعد'],
  'my_houma': ['Ma 7ouma', 'حومتي'],
  'see_list': ['Voir la liste', 'عرض القائمة'],
  'kind_commerce': ['Commerce', 'محل'],
  'kind_pro': ['Pro', 'مهني'],
  'promo_word': ['Promo', 'عرض'],
  'promos_word': ['Promos', 'العروض'],
  'promos_tab': ['Promos', 'العروض'],
  'promos_houma': ['Promos de ma 7ouma', 'عروض حومتي'],
  'promos_sub_zone': [
    'Les offres des commerces et des pros de votre zone.',
    'عروض المحلات والمهنيين في منطقتك.'
  ],
  'promos_sub_near': [
    'Les offres autour de vous (15 km).',
    'العروض القريبة منك (15 كم).'
  ],
  'promos_empty': [
    'Pas encore de promo près de chez vous. Revenez bientôt !',
    'لا توجد عروض قريبة منك بعد. عد قريبا!'
  ],
  'promo_until': ["Jusqu'au", 'إلى غاية'],
  'my_promos': ['Mes promos', 'عروضي'],
  'my_promos_sub': [
    'Publiez vos offres : les clients de votre 7ouma les verront après validation.',
    'انشر عروضك: سيراها حرفاء حومتك بعد المصادقة.'
  ],
  'my_promos_empty': [
    "Vous n'avez pas encore de promo.",
    'ليس لديك أي عرض بعد.'
  ],
  'promo_new': ['Nouvelle promo', 'عرض جديد'],
  'promo_edit': ['Modifier la promo', 'تعديل العرض'],
  'promo_delete_q': ['Supprimer cette promo ?', 'حذف هذا العرض؟'],
  'promo_st_pending': ['En attente', 'في الانتظار'],
  'promo_st_approved': ['En ligne', 'منشور'],
  'promo_st_rejected': ['Refusée', 'مرفوض'],
  'promo_st_hidden': ['Masquée', 'مخفي'],
  'promo_st_expired': ['Terminée', 'منتهي'],
  'promo_photo': ['Ajouter une photo (conseillé)', 'أضف صورة (يُنصح بذلك)'],
  'promo_field_title': ['Titre de la promo', 'عنوان العرض'],
  'promo_title_hint': [
    'Ex. : -20 % sur le lavage complet',
    'مثال: تخفيض 20٪ على الغسيل الكامل'
  ],
  'promo_body': ['Détails (facultatif)', 'التفاصيل (اختياري)'],
  'promo_ends': ['Fin de la promo', 'نهاية العرض'],
  'promo_review_note': [
    "Votre promo sera vérifiée par l'équipe Houmti avant d'être visible (en général sous 24 h). Maximum 3 promos en cours.",
    'سيتم التثبت من عرضك من فريق حومتي قبل نشره (عادة خلال 24 ساعة). 3 عروض جارية كحد أقصى.'
  ],
  'promo_send': ['Envoyer pour validation', 'إرسال للمصادقة'],
  'promo_sent': [
    'Promo envoyée. Vous serez prévenu après la vérification.',
    'تم إرسال العرض. سيصلك إشعار بعد التثبت.'
  ],
  'n_promo_approved': ['Votre promo est en ligne 🎉', 'تم نشر عرضك 🎉'],
  'n_promo_rejected': ["Votre promo n'a pas été acceptée", 'لم يتم قبول عرضك'],
  'cover_add': ['Ajouter la photo de votre local', 'أضف صورة محلك'],
  'cover_change': ['Changer la photo', 'تغيير الصورة'],
  'cover_hint': [
    'La première chose que voient les clients',
    'أول ما يراه الحرفاء'
  ],
  'osm_credit': [
    '© OpenFreeMap © OpenStreetMap',
    '© OpenFreeMap © OpenStreetMap'
  ],
};
