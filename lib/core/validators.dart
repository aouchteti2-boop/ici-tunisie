import 'l10n.dart';

String? vRequired(String? v) => (v == null || v.trim().isEmpty) ? tr('required') : null;

String? vEmail(String? v) {
  if (v == null || v.trim().isEmpty) return tr('required');
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : tr('invalid_email');
}

String? vPassword(String? v) {
  if (v == null || v.isEmpty) return tr('required');
  return v.length >= 8 ? null : tr('pwd_short');
}

/// Retourne +216XXXXXXXX ou null si le numéro n'est pas un numéro tunisien valide.
String? normalizeTnPhone(String? v) {
  if (v == null) return null;
  var d = v.replaceAll(RegExp(r'[\s\-]'), '');
  if (d.startsWith('+216')) {
    d = d.substring(4);
  } else if (d.startsWith('00216')) {
    d = d.substring(5);
  }
  return RegExp(r'^[2-579]\d{7}$').hasMatch(d) ? '+216$d' : null;
}

String? vPhone(String? v) => normalizeTnPhone(v) == null ? tr('invalid_phone') : null;
