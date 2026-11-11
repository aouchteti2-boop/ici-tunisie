import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Langue de l'application : arabe (RTL) ou français (LTR). Le choix est mémorisé.
class L10n extends ChangeNotifier {
  L10n._();
  static final L10n i = L10n._();

  Locale locale = const Locale('fr');
  bool hasChosen = false;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    final code = p.getString('lang');
    if (code == 'ar' || code == 'fr') {
      locale = Locale(code!);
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
  'welcome_title': ['Trouvez le bon professionnel, ici.', 'جِد المحترف المناسب، هنا.'],
  'welcome_sub': ['Réservez et payez des services partout en Tunisie.', 'احجز وادفع مقابل الخدمات في كامل تونس.'],
  'login': ['Connexion', 'تسجيل الدخول'],
  'register': ['Créer un compte', 'إنشاء حساب'],
  'email': ['E-mail', 'البريد الإلكتروني'],
  'password': ['Mot de passe', 'كلمة المرور'],
  'first_name': ['Prénom', 'الاسم'],
  'last_name': ['Nom', 'اللقب'],
  'phone': ['Téléphone (ex. 22 123 456)', 'الهاتف (مثال: 22 123 456)'],
  'i_am_pro': ['Je suis un professionnel', 'أنا مهني'],
  'accept_terms': ["J'accepte les conditions d'utilisation", 'أوافق على شروط الاستخدام'],
  'accept_terms_error': ['Veuillez accepter les conditions.', 'يرجى قبول الشروط.'],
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
  'language': ['Langue', 'اللغة'],
  'required': ['Champ obligatoire', 'حقل إجباري'],
  'invalid_email': ['E-mail invalide', 'بريد غير صالح'],
  'invalid_phone': ['Numéro tunisien invalide', 'رقم تونسي غير صالح'],
  'pwd_short': ['8 caractères minimum', '8 أحرف على الأقل'],
  'error_generic': ['Une erreur est survenue. Réessayez.', 'حدث خطأ، حاول مرة أخرى.'],
  'hello': ['Bonjour', 'مرحبا'],
  'role_client': ['Client', 'حريف'],
  'role_pro': ['Professionnel', 'مهني'],
  'soon_client': ['La recherche de services arrive avec le module M04.', 'البحث عن الخدمات قادم مع الوحدة M04.'],
  'soon_pro': ['Votre espace professionnel arrive avec le module M10.', 'فضاؤك المهني قادم مع الوحدة M10.'],
  'retry': ['Réessayer', 'إعادة المحاولة'],
  'categories': ['Catégories', 'الفئات'],
  'search_category': ['Rechercher un service…', 'ابحث عن خدمة…'],
  'subcategories': ['Services proposés', 'الخدمات المتوفرة'],
  'pros_soon': ['Les professionnels de cette catégorie arrivent avec le module M04.', 'مهنيّو هذه الفئة قادمون مع الوحدة M04.'],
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
  'complement': ['Complément (bâtiment, étage…)', 'تفاصيل إضافية (عمارة، طابق…)'],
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
  'status_msg_draft': ['Complétez votre dossier puis soumettez-le pour vérification.', 'أكمل ملفك ثم أرسله للمراجعة.'],
  'status_msg_pending': ['Votre dossier est en cours de vérification.', 'ملفك قيد المراجعة.'],
  'status_msg_correction_requested': ['Des corrections sont demandées. Modifiez votre dossier puis soumettez-le à nouveau.', 'مطلوب تصحيحات. عدّل ملفك ثم أعد إرساله.'],
  'status_msg_approved': ['Votre profil est approuvé. La gestion de vos services arrive avec la prochaine mise à jour.', 'تمت الموافقة على ملفك. إدارة خدماتك قادمة في التحديث القادم.'],
  'status_msg_rejected': ['Votre dossier a été refusé.', 'تم رفض ملفك.'],
  'status_msg_suspended': ['Votre compte professionnel est suspendu.', 'حسابك المهني معلّق.'],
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
  'file_too_big': ['Fichier trop lourd (10 Mo maximum).', 'الملف كبير جدا (10 ميغابايت كحد أقصى).'],
  'file_type': ['Formats acceptés : JPG, PNG, PDF.', 'الصيغ المقبولة: JPG وPNG وPDF.'],
  'save_draft': ['Enregistrer le brouillon', 'حفظ المسودة'],
  'submit_file': ['Soumettre mon dossier', 'إرسال ملفي'],
  'submit_confirm': ['Soumettre le dossier pour vérification ? Vous ne pourrez plus le modifier pendant la vérification.', 'إرسال الملف للمراجعة؟ لن تتمكن من تعديله أثناء المراجعة.'],
  'missing_title': ['Il manque :', 'ينقص:'],
  'submitted': ['Dossier soumis.', 'تم إرسال الملف.'],
  'activity': ['Mon activité', 'نشاطي'],
  'activity_after_approval': ["Cette section sera disponible après l'approbation de votre dossier.", 'سيتوفر هذا القسم بعد الموافقة على ملفك.'],
  'services': ['Mes services', 'خدماتي'],
  'add_service': ['Ajouter un service', 'إضافة خدمة'],
  'edit_service': ['Modifier le service', 'تعديل الخدمة'],
  'no_services': ['Aucun service pour le moment.', 'لا توجد خدمات بعد.'],
  'service_title': ['Titre du service', 'عنوان الخدمة'],
  'service_category': ['Catégorie', 'الفئة'],
  'service_subcategory': ['Sous-catégorie (facultatif)', 'الفئة الفرعية (اختياري)'],
  'price_type': ['Type de tarif', 'نوع التسعير'],
  'price_fixed': ['Prix fixe', 'سعر ثابت'],
  'price_from': ['À partir de', 'ابتداء من'],
  'price_hourly': ['Par heure', 'بالساعة'],
  'price_quote': ['Sur devis', 'حسب عرض السعر'],
  'price_tnd': ['Prix (TND)', 'السعر (دينار)'],
  'travel_fee': ['Frais de déplacement (TND, facultatif)', 'معلوم التنقل (دينار، اختياري)'],
  'conditions': ['Conditions et frais supplémentaires', 'الشروط والمصاريف الإضافية'],
  'service_active': ['Service actif', 'الخدمة نشطة'],
  'inactive': ['Inactif', 'غير نشط'],
  'invalid_price': ['Prix invalide', 'سعر غير صالح'],
  'need_category': ["Choisissez d'abord vos catégories dans votre dossier.", 'اختر فئاتك أولا في ملفك.'],
  'max_services': ['Maximum 20 services actifs.', '20 خدمة نشطة كحد أقصى.'],
  'tnd': ['TND', 'د.ت'],
  'per_hour': ['/ h', '/ س'],
  'calendar': ['Disponibilités', 'أوقات العمل'],
  'weekly_hours': ['Horaires de la semaine', 'ساعات الأسبوع'],
  'add_hours': ['Ajouter un créneau', 'إضافة فترة'],
  'closed': ['Repos', 'راحة'],
  'blocked_days': ['Jours bloqués', 'أيام محجوبة'],
  'block_day': ['Bloquer une date', 'حجب تاريخ'],
  'start_time': ['Heure de début', 'وقت البداية'],
  'end_time': ['Heure de fin', 'وقت النهاية'],
  'end_before_start': ["L'heure de fin doit être après le début.", 'وقت النهاية يجب أن يكون بعد البداية.'],
  'slot_conflict': ['Ce créneau chevauche un autre.', 'هذه الفترة تتداخل مع أخرى.'],
  'no_blocked_days': ['Aucune date bloquée.', 'لا توجد تواريخ محجوبة.'],
  'max_photos': ['Maximum 20 photos.', '20 صورة كحد أقصى.'],
  'min_one_zone': ["Gardez au moins une zone d'intervention.", 'احتفظ بمنطقة تدخل واحدة على الأقل.'],
  'sensitive_note': ['Pour modifier ces informations (nom, identité, adresse…), contactez le support : une nouvelle validation sera nécessaire.', 'لتعديل هذه المعلومات (الاسم، الهوية، العنوان…) اتصل بالدعم: ستلزم مراجعة جديدة.'],
  'portfolio': ['Mes réalisations', 'أعمالي'],
  'add_photo': ['Ajouter une photo', 'إضافة صورة'],
  'no_photos': ['Aucune photo pour le moment.', 'لا توجد صور بعد.'],
  'caption': ['Légende', 'التعليق'],
  'photo_too_big': ['Photo trop lourde (5 Mo maximum).', 'الصورة كبيرة جدا (5 ميغابايت كحد أقصى).'],
  'photo_formats': ['Formats acceptés : JPG, PNG, WEBP.', 'الصيغ المقبولة: JPG وPNG وWEBP.'],
  'public_profile': ['Mon profil public', 'ملفي العام'],
  'change_photo': ['Changer la photo', 'تغيير الصورة'],
};
