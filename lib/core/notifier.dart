import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../features/calls/calls.dart' show LenaCalls;
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'l10n.dart';
import 'art.dart' show appleGlyph;
import 'theme.dart';
import 'vibrate.dart';

/// Clé du navigateur principal : permet d'afficher une bannière au-dessus de n'importe quel écran.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

/// Notifications en direct quand l'application est ouverte : son, vibration et bannière animée en haut de l'écran.
/// (Les notifications quand l'application est fermée arriveront avec Firebase, avant la publication.)
class InAppNotifier {
  InAppNotifier._();
  static final InAppNotifier i = InAppNotifier._();

  RealtimeChannel? _channel;
  AudioPlayer? _player;
  OverlayEntry? _entry;
  GlobalKey<_BannerState>? _bannerKey;
  Timer? _timer;

  /// Conversation ouverte à l'écran : ses messages font un petit son, sans bannière.
  String? activeConversation;

  /// Branchés par l'écran des notifications (texte, icône, ouverture).
  String Function(Map<String, dynamic> n)? textOf;
  IconData Function(String kind)? iconOf;
  void Function(BuildContext context, Map<String, dynamic> n)? onOpen;

  /// Ouvre la liste des notifications (quand plusieurs sont arrivées d'un coup).
  void Function(BuildContext context)? onOpenAll;

  /// Nouvelles commandes / réservations / demandes / SOS / courses : sonnette de comptoir (« ding ding » de la réception) qui
  /// se répète et vibre jusqu'à ce qu'on touche la bannière (30 s au maximum).
  static const urgentKinds = {
    'commerce_order_new', 'cbooking_new', 'booking_created', 'request_received', 'sos_request', 'delivery_new',
  };
  AudioPlayer? _ringer;
  Timer? _vibTimer;
  Timer? _ringStop;
  bool get ringing => _vibTimer != null;

  Future<void> ringUrgent() async {
    stopRinging();
    _vibrate();
    _vibTimer = Timer.periodic(const Duration(milliseconds: 3000), (_) => _vibrate());
    _ringStop = Timer(const Duration(seconds: 30), stopRinging);
    try {
      final p = _ringer ??= AudioPlayer();
      await p.setReleaseMode(ReleaseMode.loop);
      await p.play(AssetSource('sounds/ring_desk.wav'), volume: 1.0);
    } catch (_) {}
  }

  void _vibrate() {
    try {
      HapticFeedback.vibrate();
      HapticFeedback.heavyImpact();
    } catch (_) {}
    vibratePattern(const [400, 200, 400, 200, 400]);
  }

  void stopRinging() {
    _vibTimer?.cancel();
    _vibTimer = null;
    _ringStop?.cancel();
    _ringStop = null;
    try {
      _ringer?.stop();
    } catch (_) {}
    vibratePattern(const [0]);
  }

  // Plusieurs notifications rapprochées = une seule bannière « 3 nouvelles notifications »
  int _burst = 0;
  DateTime _lastRing = DateTime(2000);

  void start() {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null || _channel != null) return;
    _channel = supabase
        .channel('notif-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: uid),
          callback: (payload) => _onNew(Map<String, dynamic>.from(payload.newRecord)),
        )
        .subscribe();
  }

  Future<void> stop() async {
    final c = _channel;
    _channel = null;
    _hide(animate: false);
    if (c != null) {
      try {
        await supabase.removeChannel(c);
      } catch (_) {}
    }
  }

  void _onNew(Map<String, dynamic> n) {
    // Notifications de la nouvelle app LENA (mk_…) : elles restent dans la nouvelle app
    if ('${n['kind']}'.startsWith('mk_')) return;
    final raw = n['data'];
    final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    // Appel gratuit entrant : l'écran qui sonne s'ouvre directement
    if (n['kind'] == 'call_incoming' && data['call_id'] is String) {
      LenaCalls.incoming(data['call_id'] as String);
      return;
    }
    final inThisChat = (n['kind'] == 'message' || n['kind'] == 'commerce_message') &&
        activeConversation != null &&
        data['conversation_id'] == activeConversation;
    final urgent = urgentKinds.contains(n['kind']);
    if (urgent) {
      _lastRing = DateTime.now();
      ringUrgent();
    } else if (DateTime.now().difference(_lastRing).inSeconds >= 4) {
      // Un seul son pour une rafale de notifications
      _lastRing = DateTime.now();
      ring(soft: inThisChat);
    }
    if (inThisChat) return;
    _burst = _entry == null ? 1 : _burst + 1;
    _show(n);
  }

  /// Son de notification + vibration.
  Future<void> ring({bool soft = false}) async {
    try {
      if (soft) {
        HapticFeedback.selectionClick();
      } else {
        HapticFeedback.heavyImpact();
      }
    } catch (_) {}
    try {
      final p = _player ??= AudioPlayer();
      await p.stop();
      await p.play(AssetSource('sounds/notification.wav'), volume: soft ? 0.35 : 1.0);
    } catch (_) {}
  }

  void _show(Map<String, dynamic> n) {
    final overlay = appNavigatorKey.currentState?.overlay;
    if (overlay == null) return;
    final count = _burst;
    _hide(animate: false, keepRing: true);
    _burst = count;
    final key = GlobalKey<_BannerState>();
    _bannerKey = key;
    final text = count > 1 ? '$count ${tr('notif_new_many')} · ${textOf?.call(n) ?? ''}' : (textOf?.call(n) ?? '');
    final icon = iconOf?.call((n['kind'] as String?) ?? '') ?? Icons.notifications_active_outlined;
    final entry = OverlayEntry(
      builder: (_) => _Banner(
        key: key,
        text: text,
        icon: icon,
        onTap: () {
          _hide();
          final ctx = appNavigatorKey.currentContext;
          if (ctx == null) return;
          if (count > 1 && onOpenAll != null) {
            onOpenAll!(ctx);
          } else {
            onOpen?.call(ctx, n);
          }
        },
        onDismiss: _hide,
      ),
    );
    _entry = entry;
    overlay.insert(entry);
    // Une sonnerie urgente garde la bannière tant que le téléphone sonne
    _timer = Timer(Duration(seconds: ringing ? 30 : 5), _hide);
  }

  Future<void> _hide({bool animate = true, bool keepRing = false}) async {
    if (!keepRing) stopRinging();
    _timer?.cancel();
    _timer = null;
    final entry = _entry;
    final key = _bannerKey;
    _entry = null;
    _bannerKey = null;
    _burst = 0;
    if (entry == null) return;
    if (animate) {
      try {
        await key?.currentState?.close();
      } catch (_) {}
    }
    try {
      entry.remove();
    } catch (_) {}
  }
}

class _Banner extends StatefulWidget {
  final String text;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback onDismiss;
  const _Banner({super.key, required this.text, required this.icon, required this.onTap, required this.onDismiss});
  @override
  State<_Banner> createState() => _BannerState();
}

class _BannerState extends State<_Banner> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 420), reverseDuration: const Duration(milliseconds: 220));
  late final Animation<Offset> _slide = Tween(begin: const Offset(0, -1.4), end: Offset.zero).animate(CurvedAnimation(parent: _c, curve: Curves.easeOutBack, reverseCurve: Curves.easeIn));

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  Future<void> close() async {
    if (mounted) await _c.reverse();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: SafeArea(
          child: SlideTransition(
            position: _slide,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: GestureDetector(
                onTap: widget.onTap,
                onVerticalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) < 0) widget.onDismiss();
                },
                child: Material(
                  color: AppColors.primary,
                  elevation: 10,
                  shadowColor: Colors.black54,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                    child: Row(children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), shape: BoxShape.circle),
                        child: Icon(appleGlyph(widget.icon), color: AppColors.onPrimary, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          Text(tr('notifications'), style: TextStyle(color: AppColors.onPrimary.withValues(alpha: 0.7), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1)),
                          const SizedBox(height: 2),
                          Text(widget.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.onPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                      Icon(Icons.chevron_right_rounded, color: AppColors.onPrimary.withValues(alpha: 0.7)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
