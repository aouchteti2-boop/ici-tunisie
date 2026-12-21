// Tests automatiques de la nouvelle app LENA : lancés par GitHub avant chaque build.
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:lena_market/core.dart';
import 'package:lena_market/i18n.dart';
import 'package:lena_market/server_msgs.dart';

void main() {
  setUp(() => I18n.lang = 'fr');

  group('Traductions', () {
    test('chaque texte existe en français, arabe et anglais', () {
      final bad = <String>[];
      kI18nTable.forEach((k, v) {
        if (v.length != 3 || v.any((x) => x.trim().isEmpty)) bad.add(k);
      });
      expect(bad, isEmpty, reason: 'Textes incomplets : $bad');
    });

    test('chaque t(\'clé\') utilisé dans l\'app a une traduction', () {
      final used = <String>{};
      final re = RegExp(r"\bt[f]?\('([a-zA-Z0-9_]+)'");
      for (final f in Directory('lib').listSync().whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        for (final m in re.allMatches(f.readAsStringSync())) {
          used.add(m.group(1)!);
        }
      }
      final missing = used.where((k) => !kI18nTable.containsKey(k)).toList()..sort();
      expect(missing, isEmpty, reason: 'Clés sans traduction : $missing');
    });

    test('messages du serveur traduits en arabe et anglais', () {
      final bad = kServerMessages.entries.where((e) => e.value.length != 2 || e.value.any((x) => x.trim().isEmpty)).map((e) => e.key).toList();
      expect(bad, isEmpty);
    });

    test('un message serveur connu est traduit, un inconnu reste tel quel', () {
      I18n.lang = 'ar';
      expect(serverMsg('Boutique introuvable.'), 'الحانوت مش موجود.');
      expect(serverMsg('Message inconnu xyz'), 'Message inconnu xyz');
    });
  });

  group('Argent', () {
    test('montants ronds et décimaux', () {
      expect(money(12), '12 ${t('tnd')}');
      expect(money(12.5), '12.500 ${t('tnd')}');
      expect(money(null), '—');
      expect(money('abc'), '—');
    });
  });

  group('Téléphone', () {
    test('numéros tunisiens valides', () {
      for (final p in ['99123456', '+216 22 123 456', '21655123456', '55 123 456']) {
        expect(vPhone(p), isNull, reason: p);
      }
    });
    test('numéros invalides', () {
      for (final p in ['', '1234', '01234567', '12345678', 'abcdefgh']) {
        expect(vPhone(p), isNotNull, reason: p);
      }
    });
  });

  group('Erreurs', () {
    test('un texte d\'erreur est traduit', () {
      I18n.lang = 'ar';
      expect(errText('Boutique introuvable.'), 'الحانوت مش موجود.');
    });
    test('erreur réseau = message clair', () {
      expect(errText(Exception('SocketException: Failed host lookup')), t('err_network'));
    });
  });
}
