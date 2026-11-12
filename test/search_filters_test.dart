import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/l10n.dart';
import 'package:ici_tunisie/core/weekdays.dart';
import 'package:ici_tunisie/features/search/search_repo.dart';

void main() {
  test('filtres actifs et paramètres de recherche', () {
    final f = SearchFilters(q: '  fuite  ', categoryId: 'c1', governorateId: 1, delegationId: 5, minPrice: 20, weekday: 3);
    expect(f.activeCount, 4); // catégorie, gouvernorat, prix min, jour (le mot-clé et la délégation ne comptent pas)
    final p = f.toParams();
    expect(p['p_q'], 'fuite');
    expect(p['p_category'], 'c1');
    expect(p['p_governorate'], 1);
    expect(p['p_delegation'], 5);
    expect(p['p_max_price'], isNull);
    expect(SearchFilters().activeCount, 0);
    expect(SearchFilters(q: ' ').toParams()['p_q'], isNull);
  });

  test('copie indépendante', () {
    final f = SearchFilters(categoryId: 'a');
    final c = f.copy()..categoryId = 'b';
    expect(f.categoryId, 'a');
    expect(c.categoryId, 'b');
  });

  test('noms des jours', () {
    L10n.i.locale = const Locale('fr');
    expect(weekdayName(1), 'Lundi');
    expect(weekdayName(7), 'Dimanche');
    L10n.i.locale = const Locale('ar');
    expect(weekdayName(1), 'الاثنين');
  });
}
