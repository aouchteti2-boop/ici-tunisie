import '../../core/l10n.dart';

/// 12.0 -> "12", 12.5 -> "12.5", 12.345 -> "12.345" (le dinar a 3 décimales).
String fmtNum(num v) {
  if (v == v.roundToDouble()) return v.toInt().toString();
  return v.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
}

String formatPrice(String type, num? price) {
  if (type == 'quote' || price == null) return tr('price_quote');
  final p = '${fmtNum(price)} ${tr('tnd')}';
  switch (type) {
    case 'from':
      return '${tr('price_from')} $p';
    case 'hourly':
      return '$p ${tr('per_hour')}';
    default:
      return p;
  }
}

/// Accepte "12,5" ou "12.5". Retourne null si vide, invalide ou <= 0.
double? parsePrice(String s) {
  final v = double.tryParse(s.trim().replaceAll(',', '.'));
  if (v == null || v <= 0) return null;
  return (v * 1000).round() / 1000;
}
