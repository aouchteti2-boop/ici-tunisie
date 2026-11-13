import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ici_tunisie/core/l10n.dart';
import 'package:ici_tunisie/core/theme.dart';
import 'package:ici_tunisie/features/requests/requests_common.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  setUp(() => L10n.i.locale = const Locale('fr'));

  test('dates au format jj/mm/aaaa', () {
    expect(fmtDate('2026-11-20'), '20/11/2026');
    expect(fmtDate(null), '');
  });

  test('erreurs métier du serveur affichées telles quelles', () {
    expect(rpcErrMsg(const PostgrestException(message: 'Devis indisponible.', code: 'P0001')), 'Devis indisponible.');
    expect(rpcErrMsg(const PostgrestException(message: 'autre', code: '42501')), 'Une erreur est survenue. Réessayez.');
    expect(rpcErrMsg(Exception('x')), 'Une erreur est survenue. Réessayez.');
  });

  test('couleurs de statut', () {
    expect(statusColor('accepted'), AppColors.green);
    expect(statusColor('pending'), AppColors.warning);
    expect(statusColor('cancelled'), AppColors.textSecondary);
  });
}
