import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/l10n.dart';
import 'package:ici_tunisie/features/pro/price.dart';

void main() {
  setUp(() => L10n.i.locale = const Locale('fr'));

  test('affichage des prix', () {
    expect(formatPrice('fixed', 120), '120 TND');
    expect(formatPrice('fixed', 12.5), '12.5 TND');
    expect(formatPrice('from', 80), 'À partir de 80 TND');
    expect(formatPrice('hourly', 30), '30 TND / h');
    expect(formatPrice('quote', null), 'Sur devis');
  });

  test('lecture des prix saisis', () {
    expect(parsePrice('12,5'), 12.5);
    expect(parsePrice(' 80 '), 80);
    expect(parsePrice('0'), isNull);
    expect(parsePrice('-3'), isNull);
    expect(parsePrice('abc'), isNull);
    expect(parsePrice(''), isNull);
  });
}
