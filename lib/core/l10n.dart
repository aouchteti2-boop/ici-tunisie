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
};
