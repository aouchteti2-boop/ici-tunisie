import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'config.dart';
import 'l10n.dart';
import 'widgets.dart';

/// Paiement en ligne tunisien (Konnect : carte bancaire, e-DINAR, wallet).
/// Éteint tant que l'administration n'a pas mis online_payment_enabled = true.
class OnlinePay {
  OnlinePay._();
  static bool? _enabled;

  static Future<bool> enabled({bool refresh = false}) async {
    if (_enabled != null && !refresh) return _enabled!;
    try {
      final v = await supabase.rpc('online_payment_is_enabled');
      _enabled = v == true;
    } catch (_) {
      _enabled = false;
    }
    return _enabled!;
  }

  /// Ouvre la page de paiement sécurisée Konnect. [kind] = 'order' ou 'subscription'.
  static Future<bool> start(BuildContext context, {required String kind, required String id}) async {
    showMsg(context, tr('pay_online_opening'));
    try {
      final res = await supabase.functions.invoke('konnect', body: {'kind': kind, 'id': id});
      final data = res.data;
      final url = data is Map ? data['pay_url'] as String? : null;
      if (url == null) throw Exception(data is Map ? data['error'] : 'Erreur');
      return await launchUrl(
        Uri.parse(url),
        mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
        webOnlyWindowName: '_self',
      );
    } on FunctionException catch (e) {
      final d = e.details;
      final msg = d is Map && d['error'] != null ? d['error'].toString() : tr('pay_back_fail');
      if (context.mounted) showMsg(context, msg, error: true);
    } catch (e) {
      if (context.mounted) showMsg(context, e.toString().replaceFirst('Exception: ', ''), error: true);
    }
    return false;
  }

  /// Retour de la page Konnect sur la version web : ?paiement=order&ok=1
  static String? returnMessage() {
    if (!kIsWeb) return null;
    final q = Uri.base.queryParameters;
    if (!q.containsKey('paiement')) return null;
    return q['ok'] == '1' ? tr('pay_back_ok') : tr('pay_back_fail');
  }
}
