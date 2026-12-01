import 'dart:async';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'config.dart';
import 'l10n.dart';
import 'art.dart' show appleGlyph;
import 'theme.dart';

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
    final raw = n['data'];
    final data = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final inThisChat = (n['kind'] == 'message' || n['kind'] == 'commerce_message') &&
        activeConversation != null &&
        data['conversation_id'] == activeConversation;
    // Un seul son pour une rafale de notifications
    if (DateTime.now().difference(_lastRing).inSeconds >= 4) {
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
    _hide(animate: false);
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
    _timer = Timer(const Duration(seconds: 5), _hide);
  }

  Future<void> _hide({bool animate = true}) async {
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
                          Text(tr('brand'), style: TextStyle(color: AppColors.onPrimary.withValues(alpha: 0.7), fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1)),
                          const SizedBox(height: 2),
                          Text(widget.text, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.onPrimary, fontSize: 15, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                      Icon(CupertinoIcons.chevron_forward, color: AppColors.onPrimary.withValues(alpha: 0.7)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
