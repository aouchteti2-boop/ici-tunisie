import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/l10n.dart';
import 'package:ici_tunisie/features/pro/pro_errors.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUp(() => L10n.i.locale = const Locale('fr'));

  test('messages clairs pour les erreurs du serveur', () {
    expect(proErrMsg(const PostgrestException(message: 'maximum 20 photos')), 'Maximum 20 photos.');
    expect(proErrMsg(const PostgrestException(message: 'maximum 20 prestations actives')), 'Maximum 20 services actifs.');
    expect(proErrMsg(const PostgrestException(message: 'créneau en conflit avec un autre créneau')), 'Ce créneau chevauche un autre.');
    expect(proErrMsg(const PostgrestException(message: "au moins une zone d'intervention est requise")), "Gardez au moins une zone d'intervention.");
  });

  test('erreur inconnue : message générique', () {
    expect(proErrMsg(Exception('boom')), 'Une erreur est survenue. Réessayez.');
  });
}
