import 'l10n.dart';

/// Nom affiché selon la langue. Si la traduction arabe manque, on affiche le français.
String nameOf(Map<String, dynamic> m, {String base = 'name'}) {
  final ar = m['${base}_ar'] as String?;
  final fr = (m['${base}_fr'] as String?) ?? '';
  final wantsArabic = L10n.i.locale.languageCode == 'ar';
  return (wantsArabic && ar != null && ar.trim().isNotEmpty) ? ar : fr;
}
