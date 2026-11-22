import 'package:flutter/material.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';

const termsVersion = '2026-11-v1';

class _TermsSection {
  final String title;
  final String body;
  const _TermsSection(this.title, this.body);
}

class TermsOfUseScreen extends StatelessWidget {
  const TermsOfUseScreen({super.key});

  static const _french = [
    _TermsSection('1. Objet de Houmti',
        'Houmti met en relation des clients avec des professionnels et des commerces indépendants. La plateforme facilite la découverte, les demandes, les réservations et les commandes. Chaque professionnel ou commerçant reste responsable de ses offres, de ses produits et de l’exécution de ses engagements.'),
    _TermsSection('2. Compte et sécurité',
        'Vous devez fournir des informations exactes et tenir vos coordonnées à jour. Votre compte est personnel ; gardez vos identifiants confidentiels et signalez toute utilisation non autorisée. Vous êtes responsable des actions réalisées depuis votre compte.'),
    _TermsSection('3. Réservations et commandes',
        'Vérifiez les détails, les prix et les disponibilités avant de confirmer. Une réservation de service est fondée sur le devis accepté et le créneau choisi. Une demande de changement de créneau doit être faite au moins 24 heures à l’avance et nécessite l’accord du professionnel. Les commandes de commerce sont payées au retrait ou à la livraison selon les modalités indiquées par le commerçant.'),
    _TermsSection('4. Paiements et prix',
        'Les prix affichés sont indiqués en dinars tunisiens lorsqu’ils sont disponibles. Houmti n’encaisse actuellement pas le paiement des commandes de commerce dans l’application. Les coupons et points fidélité sont soumis aux conditions affichées lors de leur utilisation.'),
    _TermsSection('5. Livraison, réclamations et retours',
        'Les zones, frais et délais de livraison sont indiqués par le commerçant. Depuis une commande, vous pouvez signaler un problème ou demander un retour après réception. Le commerçant examine la demande et répond ; toute remise, reprise ou restitution d’argent est organisée directement entre les parties, hors de Houmti. Cette procédure ne supprime pas les droits obligatoires du consommateur.'),
    _TermsSection('6. Utilisation responsable',
        'N’utilisez pas Houmti pour publier des informations trompeuses, harceler une personne, contourner la loi ou porter atteinte aux droits d’autrui. Les commerçants doivent présenter des informations exactes sur leur identité, leurs produits, leurs prix, leurs disponibilités et leurs politiques.'),
    _TermsSection('7. Avis et contenus',
        'Les avis commerce doivent porter sur une commande réellement terminée. Vous êtes responsable des textes, images et informations que vous publiez. Houmti peut retirer un contenu manifestement illicite, abusif, frauduleux ou contraire aux règles de la plateforme.'),
    _TermsSection('8. Disponibilité et responsabilités',
        'Houmti s’efforce de maintenir le service disponible, sans garantir une disponibilité continue ni l’exactitude de toutes les informations fournies par les utilisateurs. En cas de problème, utilisez les outils de signalement ou d’assistance disponibles dans l’application.'),
    _TermsSection('9. Données personnelles',
        'Les données nécessaires au compte, aux réservations et aux commandes sont utilisées pour fournir les fonctions de Houmti. Consultez la politique de confidentialité pour connaître les détails relatifs à leur utilisation et à vos droits.'),
    _TermsSection('10. Mise à jour des conditions',
        'Les présentes conditions sont une version de travail rédigée pour Houmti et doivent être vérifiées par le responsable de l’application et un conseiller juridique avant publication. Une nouvelle version peut être proposée lors d’une mise à jour ; votre accord sera alors demandé si nécessaire.'),
  ];

  static const _arabic = [
    _TermsSection('١. هدف حومتي',
        'تربط حومتي الحرفاء بالمهنيين والمحلات المستقلة، وتسهّل اكتشاف الخدمات وإرسال الطلبات والحجوزات وطلبات الشراء. يبقى كل مهني أو تاجر مسؤولا عن عروضه ومنتجاته وتنفيذ التزاماته.'),
    _TermsSection('٢. الحساب والأمان',
        'يجب تقديم معلومات صحيحة وتحيين بيانات الاتصال. الحساب شخصي؛ حافظ على سرية بيانات الدخول وأبلغ عن أي استعمال غير مصرّح به. أنت مسؤول عن الأنشطة التي تتم عبر حسابك.'),
    _TermsSection('٣. الحجوزات والطلبات',
        'تحقق من التفاصيل والأسعار والتوفر قبل التأكيد. يعتمد حجز الخدمة على العرض المقبول والموعد المختار. يجب طلب تغيير الموعد قبل ٢٤ ساعة على الأقل ويتطلب موافقة المهني. تدفع طلبات المتاجر عند الاستلام أو التوصيل حسب الشروط التي يحددها التاجر.'),
    _TermsSection('٤. الأسعار والدفع',
        'تعرض الأسعار بالدينار التونسي عند توفرها. لا تستوفي حومتي حاليا مدفوعات طلبات المتاجر داخل التطبيق. تخضع القسائم ونقاط الولاء للشروط المعروضة عند استعمالها.'),
    _TermsSection('٥. التوصيل والشكاوى والإرجاع',
        'يحدد التاجر مناطق التوصيل ومصاريفها ومددها. يمكنك الإبلاغ عن مشكلة أو طلب إرجاع بعد استلام الطلب. يراجع التاجر الطلب ويرد عليه؛ ويتم الاتفاق على التخفيض أو الاسترجاع أو إعادة المبلغ مباشرة بين الطرفين وخارج حومتي. ولا يلغي ذلك الحقوق الإلزامية للمستهلك.'),
    _TermsSection('٦. الاستعمال المسؤول',
        'لا تستعمل حومتي لنشر معلومات مضللة أو لمضايقة الآخرين أو لمخالفة القانون أو المساس بحقوق الغير. على التجار تقديم معلومات دقيقة عن هويتهم ومنتجاتهم وأسعارهم وتوفرهم وسياساتهم.'),
    _TermsSection('٧. التقييمات والمحتوى',
        'يجب أن تتعلق تقييمات المتاجر بطلب مكتمل فعليا. أنت مسؤول عن النصوص والصور والمعلومات التي تنشرها. يجوز لحومتي إزالة المحتوى المخالف للقانون أو المسيء أو الاحتيالي أو المخالف لقواعد المنصة.'),
    _TermsSection('٨. توفر الخدمة والمسؤولية',
        'تسعى حومتي إلى توفير الخدمة، دون ضمان استمرارها دون انقطاع أو دقة جميع المعلومات التي يقدمها المستخدمون. عند حدوث مشكلة، استعمل أدوات الإبلاغ أو المساعدة المتوفرة في التطبيق.'),
    _TermsSection('٩. البيانات الشخصية',
        'تستعمل البيانات اللازمة للحساب والحجوزات والطلبات لتوفير وظائف حومتي. راجع سياسة الخصوصية لمعرفة تفاصيل الاستعمال وحقوقك.'),
    _TermsSection('١٠. تحديث الشروط',
        'هذه الشروط مسودة عمل أُعدت لحومتي، ويجب على مسؤول التطبيق ومستشار قانوني مراجعتها قبل النشر. قد تُعرض نسخة جديدة عند تحديث التطبيق، ويُطلب قبولك مجددا عند الحاجة.'),
  ];

  @override
  Widget build(BuildContext context) {
    final isArabic = L10n.i.locale.languageCode == 'ar';
    final sections = isArabic ? _arabic : _french;
    return Scaffold(
      appBar: AppBar(title: Text(tr('terms_title'))),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(tr('terms_draft_notice'),
              style: const TextStyle(
                  color: AppColors.warning, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text('${tr('terms_version')}: $termsVersion',
              style: const TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          for (final section in sections)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(section.title,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 8),
                      Text(section.body),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
