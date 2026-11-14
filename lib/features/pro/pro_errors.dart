import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/l10n.dart';

/// Transforme une erreur du serveur en message clair pour le professionnel.
String proErrMsg(Object e) {
  if (e is PostgrestException) {
    final m = e.message;
    if (m.contains('photos')) return tr('max_photos');
    if (m.contains('prestations')) return tr('max_services');
    if (m.contains('conflit')) return tr('slot_conflict');
    if (m.contains('zone')) return tr('min_one_zone');
    if (m.contains('sensible')) return tr('sensitive_note');
    if (e.code == 'P0001') return m;
  }
  return tr('error_generic');
}
