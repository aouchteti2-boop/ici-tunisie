import '../../core/config.dart';
import '../geo/geo_repo.dart';

class CatalogRepo {
  static List<DbRow>? _cats;

  /// Mis en cache pour la session (les changements faits par l'admin apparaissent au prochain lancement).
  static Future<List<DbRow>> categories() async {
    final cached = _cats;
    if (cached != null) return cached;
    final data = await supabase.from('categories').select().eq('is_active', true).order('sort_order');
    return _cats = List<DbRow>.from(data);
  }

  static Future<List<DbRow>> subcategories(String categoryId) async {
    final data = await supabase
        .from('subcategories')
        .select()
        .eq('category_id', categoryId)
        .eq('is_active', true)
        .order('sort_order');
    return List<DbRow>.from(data);
  }
}
