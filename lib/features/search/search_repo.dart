import '../../core/config.dart';
import '../geo/geo_repo.dart';
import '../geo/location_controller.dart';

/// Critères de recherche (C13 / C16).
class SearchFilters {
  String q;
  String? categoryId;
  String? subcategoryId;
  int? governorateId;
  int? delegationId;
  double? minPrice;
  double? maxPrice;
  int? weekday;
  double? minRating;
  double? lat;
  double? lng;
  double? maxKm;
  /// 'service', 'commerce' ou null (tous)
  String? kind;
  bool deliveryOnly;
  String sort;
  /// Houmti Now : seulement les pros / commerces « disponibles maintenant »
  bool availableNow;

  SearchFilters({
    this.q = '',
    this.categoryId,
    this.subcategoryId,
    this.governorateId,
    this.delegationId,
    this.minPrice,
    this.maxPrice,
    this.weekday,
    this.minRating,
    this.lat,
    this.lng,
    this.maxKm,
    this.kind,
    this.deliveryOnly = false,
    this.sort = 'recommended',
    this.availableNow = false,
  });

  /// Démarre avec la zone choisie par le client sur l'accueil.
  factory SearchFilters.withLocation({String q = '', String? categoryId, String? subcategoryId}) => SearchFilters(
        q: q,
        categoryId: categoryId,
        subcategoryId: subcategoryId,
        governorateId: LocationController.i.governorateId,
        delegationId: LocationController.i.delegationId,
      );

  SearchFilters copy() => SearchFilters(
        q: q,
        categoryId: categoryId,
        subcategoryId: subcategoryId,
        governorateId: governorateId,
        delegationId: delegationId,
        minPrice: minPrice,
        maxPrice: maxPrice,
        weekday: weekday,
        minRating: minRating,
        lat: lat,
        lng: lng,
        maxKm: maxKm,
        kind: kind,
        deliveryOnly: deliveryOnly,
        sort: sort,
        availableNow: availableNow,
      );

  /// Nombre de filtres actifs (le mot-clé n'est pas compté).
  int get activeCount =>
      [categoryId, subcategoryId, governorateId, minPrice, maxPrice, weekday, minRating, maxKm].where((v) => v != null).length +
      (deliveryOnly ? 1 : 0) +
      (availableNow ? 1 : 0);

  Map<String, dynamic> toParams() => {
        'p_q': q.trim().isEmpty ? null : q.trim(),
        'p_category': categoryId,
        'p_subcategory': subcategoryId,
        'p_governorate': governorateId,
        'p_delegation': delegationId,
        'p_min_price': minPrice,
        'p_max_price': maxPrice,
        'p_weekday': weekday,
        'p_min_rating': minRating,
        'p_lat': lat,
        'p_lng': lng,
        'p_max_km': maxKm,
        'p_kind': kind,
        'p_delivery_only': deliveryOnly,
        'p_sort': sort,
      };
}

class SearchRepo {
  static Future<List<DbRow>> search(SearchFilters f, {int offset = 0, int limit = 20, List<String>? ids}) async {
    if (f.availableNow) {
      // Houmti Now : on limite la recherche aux pros disponibles maintenant
      List<String> now;
      try {
        now = List<String>.from((await supabase.rpc('available_now_ids') as List?) ?? const []);
      } catch (_) {
        now = const [];
      }
      ids = ids == null ? now : ids.where(now.contains).toList();
      if (ids.isEmpty) return const [];
    }
    final data = await supabase.rpc('search_professionals', params: {
      ...f.toParams(),
      'p_offset': offset,
      'p_limit': limit,
      'p_ids': ids,
    });
    return List<DbRow>.from(data as List);
  }
}
