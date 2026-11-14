import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/features/subscription/subscription_screens.dart';

void main() {
  String iso(Duration d) => DateTime.now().add(d).toUtc().toIso8601String();

  test('abonnement actif : début passé et fin à venir', () {
    final subs = [
      {'status': 'active', 'starts_at': iso(const Duration(days: -10)), 'ends_at': iso(const Duration(days: 20))},
    ];
    expect(activeSubscription(subs), isNotNull);
  });

  test('abonnement expiré, futur ou en attente : non actif', () {
    final subs = [
      {'status': 'active', 'starts_at': iso(const Duration(days: -40)), 'ends_at': iso(const Duration(days: -10))},
      {'status': 'active', 'starts_at': iso(const Duration(days: 5)), 'ends_at': iso(const Duration(days: 35))},
      {'status': 'pending_payment', 'starts_at': null, 'ends_at': null},
    ];
    expect(activeSubscription(subs), isNull);
  });

  test('on garde l\'abonnement qui finit le plus tard', () {
    final subs = [
      {'id': 'a', 'status': 'active', 'starts_at': iso(const Duration(days: -10)), 'ends_at': iso(const Duration(days: 5))},
      {'id': 'b', 'status': 'active', 'starts_at': iso(const Duration(days: -10)), 'ends_at': iso(const Duration(days: 50))},
    ];
    expect(activeSubscription(subs)!['id'], 'b');
  });
}
