import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/lena_route.dart';
import '../../core/notifier.dart' show appNavigatorKey;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_screens.dart';

/// Visiteur = personne non connectée qui regarde Lena sans compte.
bool get isVisitor => supabase.auth.currentSession == null;

/// Mode invité : réglage serveur `guest_mode` (éteint par défaut).
/// La version d'aperçu (LENA_PREVIEW) l'allume toujours pour les tests.
class GuestMode {
  static const preview = bool.fromEnvironment('LENA_PREVIEW');
  static bool enabled = preview;
  static int maxOpen = 3, maxPerDay = 5;

  static Future<void> load() async {
    try {
      final r = await supabase.rpc('guest_mode_settings');
      if (r is Map) {
        enabled = preview || r['enabled'] == true;
        maxOpen = (r['max_open'] as num?)?.toInt() ?? 3;
        maxPerDay = (r['max_per_day'] as num?)?.toInt() ?? 5;
      }
    } catch (_) {}
  }
}

/// Après « Se connecter », on revient exactement là où on était.
class AuthFlow {
  static Route<dynamic>? returnRoute;

  /// Retour après connexion / inscription réussie
  static void backAfterLogin(BuildContext c) {
    final r = returnRoute;
    returnRoute = null;
    final nav = Navigator.of(c);
    if (r != null && r.isActive) {
      nav.popUntil((x) => x == r);
    } else {
      nav.popUntil((x) => x.isFirst);
    }
  }
}

void _openAuth(BuildContext c, {required bool register}) {
  AuthFlow.returnRoute = ModalRoute.of(c);
  Navigator.push(c, LenaRoute(builder: (_) => register ? const RegisterScreen() : const LoginScreen()));
}

/// Cette action a besoin d'un compte : une phrase pour dire pourquoi, puis Se connecter / Créer un compte.
/// Renvoie true si la personne est déjà connectée (l'action peut continuer).
Future<bool> requireAccount(BuildContext? context, String reasonKey) async {
  if (!isVisitor) return true;
  final c = context ?? appNavigatorKey.currentContext;
  if (c == null || !c.mounted) return false;
  await showModalBottomSheet<void>(
    context: c,
    showDragHandle: true,
    builder: (s) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: AccountNeeded(reasonKey: reasonKey, sheet: s, origin: c),
      ),
    ),
  );
  return false;
}

/// Bloc « compte nécessaire » (dans une feuille ou en plein écran)
class AccountNeeded extends StatelessWidget {
  final String reasonKey;
  final BuildContext? sheet;
  final BuildContext? origin;
  const AccountNeeded({super.key, required this.reasonKey, this.sheet, this.origin});

  @override
  Widget build(BuildContext context) {
    void go(bool register) {
      final o = origin ?? context;
      if (sheet != null) Navigator.pop(sheet!);
      _openAuth(o, register: register);
    }

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const CircleAvatar(
        radius: 30,
        backgroundColor: Color(0xFFE8F0FC),
        child: Icon(Icons.person_rounded, color: Color(0xFF1565D8), size: 32),
      ),
      const SizedBox(height: 14),
      Text(tr('acc_needed_title'),
          textAlign: TextAlign.center, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.text)),
      const SizedBox(height: 6),
      Text(tr(reasonKey), textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
      const SizedBox(height: 18),
      AppButton(label: tr('login'), onPressed: () => go(false)),
      const SizedBox(height: 8),
      OutlinedButton(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
        onPressed: () => go(true),
        child: Text(tr('register')),
      ),
      if (sheet != null)
        TextButton(onPressed: () => Navigator.pop(sheet!), child: Text(tr('acc_later'))),
    ]);
  }
}

/// Écran entier réservé aux comptes (ex. onglet Commandes d'un visiteur)
class AccountNeededPage extends StatelessWidget {
  final String reasonKey;
  const AccountNeededPage({super.key, required this.reasonKey});
  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: AccountNeeded(reasonKey: reasonKey),
          ),
        ),
      );
}

/// Un écran réservé aux comptes, ouvert par un visiteur : « Se connecter » d'abord,
/// puis l'écran lui-même (tout neuf) dès que la personne est connectée.
class VisitorGate extends StatefulWidget {
  final Widget screen;
  final String reasonKey;
  const VisitorGate({super.key, required this.screen, required this.reasonKey});

  static void install() {
    LenaRoute.accountWrap = (w) => VisitorGate(screen: w, reasonKey: (w as AccountOnly).accountReason);
  }

  @override
  State<VisitorGate> createState() => _VisitorGateState();
}

class _VisitorGateState extends State<VisitorGate> {
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = supabase.auth.onAuthStateChange.listen((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!isVisitor) return widget.screen;
    return Scaffold(
      appBar: AppBar(),
      body: AccountNeededPage(reasonKey: widget.reasonKey),
    );
  }
}
