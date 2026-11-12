import 'l10n.dart';

const _fr = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
const _ar = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

/// 1 = lundi ... 7 = dimanche
String weekdayName(int weekday) => (L10n.i.locale.languageCode == 'ar' ? _ar : _fr)[weekday - 1];
