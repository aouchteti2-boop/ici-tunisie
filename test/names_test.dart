import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/l10n.dart';
import 'package:ici_tunisie/core/names.dart';

void main() {
  final cat = {'name_fr': 'Plomberie', 'name_ar': 'السباكة'};
  final delNoArabic = {'name_fr': 'La Marsa', 'name_ar': null};

  test('français : affiche le nom français', () {
    L10n.i.locale = const Locale('fr');
    expect(nameOf(cat), 'Plomberie');
  });
  test('arabe : affiche le nom arabe', () {
    L10n.i.locale = const Locale('ar');
    expect(nameOf(cat), 'السباكة');
  });
  test('arabe sans traduction : retombe sur le français', () {
    L10n.i.locale = const Locale('ar');
    expect(nameOf(delNoArabic), 'La Marsa');
  });
}
