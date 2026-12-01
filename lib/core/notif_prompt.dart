import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'art.dart';
import 'l10n.dart';
import 'push.dart';
import 'theme.dart';
import 'widgets.dart';

/// « Activer les notifications » : visible tant que CE téléphone n'est pas enregistré pour les notifications
/// (même si l'autorisation a été donnée avant). Sur le web (surtout iPhone), il faut toucher le bouton.
/// [card] : grande carte rouge en haut de l'accueil ; sinon ligne dans le profil.
class NotifPrompt extends StatefulWidget {
  final bool card;
  const NotifPrompt({super.key, this.card = false});
  @override
  State<NotifPrompt> createState() => _NotifPromptState();
}

class _NotifPromptState extends State<NotifPrompt> {
  AuthorizationStatus? _status;
  bool _checked = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    PushService.i.status().then((s) {
      if (mounted) setState(() { _status = s; _checked = true; });
    });
  }

  Future<void> _enable() async {
    if (kIsWeb && _status == null) {
      showMsg(context, tr('notif_ios_install'));
      return;
    }
    if (_status == AuthorizationStatus.denied) {
      showMsg(context, tr('notif_blocked'), error: true);
      return;
    }
    setState(() => _busy = true);
    final s = await PushService.i.enableFromTap();
    if (!mounted) return;
    setState(() { _status = s; _busy = false; });
    if (PushService.i.registered.value) {
      showMsg(context, tr('notif_enabled_ok'));
    } else if (s == AuthorizationStatus.denied) {
      showMsg(context, tr('notif_blocked'), error: true);
    } else {
      final err = PushService.i.lastError ?? '?';
      // Navigateur qui bloque les notifications (Brave, navigation privée, bloqueur…) : message clair
      final browser = err.contains('service-worker') || err.contains('unsupported') || err.contains('push service');
      showMsg(context, browser ? tr('notif_browser') : '${tr('notif_failed')} ($err)', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: PushService.i.registered,
      builder: (context, ok, _) {
        if (!_checked || ok || (!kIsWeb && _status == null) || !PushService.i.enabled) return const SizedBox.shrink();
        final sub = (kIsWeb && _status == null) ? tr('notif_ios_install') : tr('notif_enable_sub');
        if (!widget.card) {
          return ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: const ArtIcon(Icons.notifications_active_outlined, size: 38),
            title: Text(tr('notif_enable'), style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(sub),
            trailing: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.chevron_right_rounded),
            onTap: _busy ? null : _enable,
          );
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Material(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: _busy ? null : _enable,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Stack(clipBehavior: Clip.none, children: [
                    const Icon(Icons.notifications_active_outlined, color: AppColors.onAccent, size: 30),
                    Positioned(right: 0, top: 0, child: Container(width: 9, height: 9, decoration: const BoxDecoration(color: AppColors.red, shape: BoxShape.circle))),
                  ]),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('notif_enable'),
                          style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w900, fontSize: 15)),
                      const SizedBox(height: 2),
                      Text(sub, style: const TextStyle(color: AppColors.onAccent, fontSize: 12, height: 1.25)),
                    ]),
                  ),
                  const SizedBox(width: 8),
                  _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.onAccent))
                      : Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: AppColors.onAccent, borderRadius: BorderRadius.circular(12)),
                          child: Text(tr('notif_turn_on'),
                              style: const TextStyle(color: AppColors.accent, fontWeight: FontWeight.w900, fontSize: 13)),
                        ),
                ]),
              ),
            ),
          ),
        );
      },
    );
  }
}
