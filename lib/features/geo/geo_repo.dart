import '../../core/config.dart';
import '../../core/names.dart';

export '../../core/config.dart' show DbRow;

/// Gouvernorats et délégations (lecture seule, mis en cache pour la session).
class GeoRepo {
  static List<DbRow>? _gov;
  static final Map<int, List<DbRow>> _del = {};

  static Future<List<DbRow>> governorates() async {
    final cached = _gov;
    if (cached != null) return cached;
    final data = await supabase.from('governorates').select().order('sort_order');
    return _gov = List<DbRow>.from(data);
  }

  static Future<List<DbRow>> delegations(int governorateId) async {
    final cached = _del[governorateId];
    if (cached != null) return cached;
    final data = await supabase.from('delegations').select().eq('governorate_id', governorateId).order('name_fr');
    return _del[governorateId] = List<DbRow>.from(data);
  }

  /// « Délégation, Gouvernorat » dans la langue courante (chaîne vide si inconnu).
  static Future<String> placeLabel(int? governorateId, int? delegationId) async {
    if (governorateId == null) return '';
    final govs = await governorates();
    final gov = govs.firstWhere((g) => g['id'] == governorateId, orElse: () => <String, dynamic>{});
    final govName = nameOf(gov);
    if (delegationId == null) return govName;
    final dels = await delegations(governorateId);
    final del = dels.firstWhere((d) => d['id'] == delegationId, orElse: () => <String, dynamic>{});
    final delName = nameOf(del);
    return delName.isEmpty ? govName : '$delName, $govName';
  }
}
