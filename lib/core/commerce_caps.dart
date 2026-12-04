import 'config.dart';
import 'acting_shop.dart';

/// Ce qu'un commerce peut proposer selon sa catégorie (réglé par l'admin) :
/// ex. Lavage auto = réservation sans commande ; Café = commande ; Pharmacie = appel + itinéraire.
class CommerceCaps {
  final bool orders;
  final bool bookings;
  final bool delivery;
  const CommerceCaps({this.orders = true, this.bookings = true, this.delivery = true});

  bool get any => orders || bookings;

  static final Map<String, CommerceCaps> _cache = {};

  /// En cas d'erreur réseau : tout est permis (le serveur vérifie de toute façon).
  static Future<CommerceCaps> of(String commerceId, {bool refresh = false}) async {
    if (!refresh && _cache.containsKey(commerceId)) return _cache[commerceId]!;
    try {
      final r = await supabase.rpc('commerce_capabilities', params: {'p_commerce': commerceId});
      if (r is Map) {
        final caps = CommerceCaps(
          orders: r['orders'] != false,
          bookings: r['bookings'] != false,
          delivery: r['delivery'] != false && r['orders'] != false,
        );
        _cache[commerceId] = caps;
        return caps;
      }
    } catch (_) {}
    return const CommerceCaps();
  }

  /// Mes propres modules (commerçant connecté).
  static Future<CommerceCaps> mine() => of(myUid, refresh: true);
}
