import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/lena_route.dart';
import '../../core/notifier.dart' show appNavigatorKey;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../auth/auth_screens.dart';

/// Session invité (connexion anonyme Supabase) : commandes possibles, pas de compte.
bool get isGuestSession => supabase.auth.currentUser?.isAnonymous == true;

/// Visiteur = pas de vrai compte : personne non connectée, ou invité.
bool get isVisitor => supabase.auth.currentSession == null || isGuestSession;

/// Démarre la session invité en silence (seulement au moment de commander).
/// Réutilise la session existante : on ne crée pas un utilisateur à chaque visite.
Future<bool> ensureGuestSession() async {
  if (supabase.auth.currentSession != null) return true;
  try {
    await supabase.auth.signInAnonymously(data: {'language': L10n.i.locale.languageCode});
    return supabase.auth.currentSession != null;
  } catch (_) {
    return false;
  }
}

/// Nom et téléphone de l'invité, gardés sur ce téléphone
class GuestPrefs {
  static Future<(String, String)> load() async {
    final p = await SharedPreferences.getInstance();
    return (p.getString('guest_name') ?? '', p.getString('guest_phone') ?? '');
  }

  static Future<void> save(String name, String phone) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('guest_name', name);
    await p.setString('guest_phone', phone);
  }

  /// « Créez un compte… » n'est proposé qu'une fois
  static Future<bool> takeAccountOffer() async {
    final p = await SharedPreferences.getInstance();
    if (p.getBool('guest_offer_done') == true) return false;
    await p.setBool('guest_offer_done', true);
    return true;
  }
}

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
    LenaRoute.accountWrap = (w) => VisitorGate(screen: w, reasonKey: (w as AccountOnly).accountReason ?? 'acc_why_profile');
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

/// Après la commande d'un invité : le numéro, et une seule fois « Créez un compte… »
Future<void> showGuestOrderDone(BuildContext context, String orderId) async {
  String number = '';
  try {
    final r = await supabase.from('commerce_orders').select('number').eq('id', orderId).maybeSingle();
    number = '${r?['number'] ?? ''}';
  } catch (_) {}
  final offer = await GuestPrefs.takeAccountOffer();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (d) => AlertDialog(
      icon: const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 48),
      title: Text(number.isEmpty ? tr('guest_order_sent') : '${tr('guest_order_sent')} · n° $number'),
      content: Text(offer ? '${tr('guest_order_find')}\n\n${tr('guest_offer_account')}' : tr('guest_order_find')),
      actions: offer
          ? [
              TextButton(onPressed: () => Navigator.pop(d), child: Text(tr('acc_later'))),
              FilledButton(
                onPressed: () {
                  Navigator.pop(d);
                  _openAuth(context, register: true);
                },
                child: Text(tr('register')),
              ),
            ]
          : [FilledButton(onPressed: () => Navigator.pop(d), child: Text(tr('ok')))],
    ),
  );
}

/// Quitter le mode invité : prévenir que les commandes ne seront plus visibles sur ce téléphone
Future<void> guestSignOut(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(tr('guest_leave_title')),
      content: Text(tr('guest_leave_warn')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
          onPressed: () => Navigator.pop(d, true),
          child: Text(tr('guest_leave_btn')),
        ),
      ],
    ),
  );
  if (ok == true) await supabase.auth.signOut();
}

/// Petite étiquette « Client invité » (commande passée sans compte)
class GuestBadge extends StatelessWidget {
  const GuestBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFF2551D).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(tr('guest_badge'),
            style: const TextStyle(color: Color(0xFFF2551D), fontWeight: FontWeight.w800, fontSize: 11.5)),
      );
}
