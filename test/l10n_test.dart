import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/l10n.dart';
import 'package:ici_tunisie/core/l10n_en.dart';

void main() {
  tearDown(() => L10n.i.locale = const Locale('fr'));

  test('chaque texte anglais correspond à une clé française', () {
    L10n.i.locale = const Locale('fr');
    for (final k in enStrings.keys) {
      // Une clé inconnue renvoie la clé elle-même (sauf les mots identiques, ex. « minutes »)
      expect(L10n.i.t(k) != k || enStrings[k] == k, isTrue, reason: 'clé inconnue : $k');
    }
  });

  test('anglais, français et arabe pour les nouveaux écrans', () {
    for (final k in ['live_title', 'sos_title', 'daily_title', 'points_title', 'tb_verified', 'compare_btn']) {
      L10n.i.locale = const Locale('en');
      final en = L10n.i.t(k);
      L10n.i.locale = const Locale('fr');
      final fr = L10n.i.t(k);
      L10n.i.locale = const Locale('ar');
      final ar = L10n.i.t(k);
      expect(en.isNotEmpty && fr.isNotEmpty && ar.isNotEmpty, isTrue, reason: k);
      expect(ar, isNot(fr), reason: 'arabe manquant pour $k');
    }
  });

  test('anglais : une clé sans traduction retombe sur le français', () {
    L10n.i.locale = const Locale('en');
    expect(L10n.i.t('cancel'), 'Cancel');
    expect(L10n.i.t('cle_inexistante'), 'cle_inexistante');
  });
}
