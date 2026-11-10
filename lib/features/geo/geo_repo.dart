import '../../core/config.dart';

typedef DbRow = Map<String, dynamic>;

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
}
