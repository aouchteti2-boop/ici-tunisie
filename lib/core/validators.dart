import 'l10n.dart';

String? vRequired(String? v) => (v == null || v.trim().isEmpty) ? tr('required') : null;

String? vEmail(String? v) {
  if (v == null || v.trim().isEmpty) return tr('required');
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v.trim()) ? null : tr('invalid_email');
}

/// Mots de passe les plus utilisés (et donc les premiers essayés par les pirates)
const _commonPasswords = {
  '12345678', '123456789', '1234567890', '87654321', '11111111', '00000000', '12341234', '11223344',
  'password', 'password1', 'password123', 'motdepasse', 'azerty123', 'azertyuiop', 'qwerty123', 'qwertyuiop',
  'abc12345', 'abcd1234', 'aa123456', 'iloveyou', 'tunisie1', 'tunisia1', 'tunisie123', 'houmti123', 'azerty12',
};

/// Inscription / nouveau mot de passe : 8 caractères minimum, au moins une lettre et un chiffre, pas un mot de passe courant.
String? vPassword(String? v) {
  if (v == null || v.isEmpty) return tr('required');
  if (v.length < 8) return tr('pwd_short');
  if (!RegExp(r'[A-Za-z\u00C0-\u024F\u0600-\u06FF]').hasMatch(v) || !RegExp(r'\d').hasMatch(v)) return tr('pwd_weak');
  if (_commonPasswords.contains(v.toLowerCase())) return tr('pwd_common');
  return null;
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
