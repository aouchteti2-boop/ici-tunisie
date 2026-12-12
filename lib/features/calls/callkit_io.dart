import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import '../../core/l10n.dart';
import 'calls.dart' show LenaCalls;

Map<String, dynamic> _payload(RemoteMessage m) {
  try {
    final raw = m.data['data'];
    if (raw is String && raw.isNotEmpty) return Map<String, dynamic>.from(jsonDecode(raw) as Map);
  } catch (_) {}
  return {};
}

Future<void> _show(String callId, String from) async {
  try {
    await L10n.i.load();
  } catch (_) {}
  final params = CallKitParams(
    id: callId,
    nameCaller: from.trim().isEmpty ? 'Lena' : from,
    appName: 'Lena',
    handle: tr('call_free_badge'),
    type: 0,
    duration: 45000,
    textAccept: tr('call_accept'),
    textDecline: tr('call_decline'),
    extra: <String, dynamic>{'call_id': callId},
    missedCallNotification: NotificationParams(
      showNotification: true,
      isShowCallback: false,
      subtitle: tr('n_call_missed'),
    ),
    android: const AndroidParams(
      isCustomNotification: true,
      isShowLogo: false,
      ringtonePath: 'system_ringtone_default',
      backgroundColor: '#1565D8',
      actionColor: '#16A34A',
      textColor: '#ffffff',
      incomingCallNotificationChannelName: 'Lena — appels',
      missedCallNotificationChannelName: 'Lena — appels manqués',
      isShowCallID: false,
      isShowFullLockedScreen: true,
    ),
  );
  await FlutterCallkitIncoming.showCallkitIncoming(params);
}

/// Message push reçu app fermée ou en arrière-plan
@pragma('vm:entry-point')
Future<void> lenaBackgroundMessage(RemoteMessage m) async {
  try {
    final kind = m.data['kind'];
    final d = _payload(m);
    final id = d['call_id'];
    if (id is! String) return;
    if (kind == 'call_incoming') {
      await _show(id, '${d['from'] ?? ''}');
    } else if (kind == 'call_missed') {
      await FlutterCallkitIncoming.endCall(id);
    }
  } catch (e) {
    debugPrint('CallKit bg: $e');
  }
}

class CallKit {
  static bool get available => Platform.isAndroid;

  /// Nom envoyé au serveur avec le jeton du téléphone : « cette app sait afficher l'écran d'appel »
  static String? get platformTag => Platform.isAndroid ? 'android_call' : null;

  static bool _started = false;

  static void registerBackground() {
    if (!Platform.isAndroid) return;
    try {
      FirebaseMessaging.onBackgroundMessage(lenaBackgroundMessage);
    } catch (_) {}
  }

  /// Une fois connecté : écoute « Répondre / Refuser » et reprend un appel accepté pendant que l'app était fermée.
  static Future<void> init() async {
    if (!Platform.isAndroid || _started) return;
    _started = true;
    FlutterCallkitIncoming.onEvent.listen((e) {
      if (e is CallEventActionCallAccept) {
        LenaCalls.incoming(e.callKitParams.id, autoAccept: true);
      } else if (e is CallEventActionCallDecline) {
        LenaCalls.declineFromNative(e.callKitParams.id);
      }
    });
    // Appli ouverte par « Répondre » : l'événement a pu passer avant qu'on écoute
    try {
      for (final c in await FlutterCallkitIncoming.activeCalls()) {
        if (c.id.isEmpty) continue;
        LenaCalls.incoming(c.id, autoAccept: c.isAccepted);
      }
    } catch (_) {}
  }

  static Future<void> end(String callId) async {
    if (!Platform.isAndroid) return;
    try {
      await FlutterCallkitIncoming.endCall(callId);
    } catch (_) {}
  }

  static Future<bool> canFullScreen() async {
    if (!Platform.isAndroid) return true;
    try {
      return await FlutterCallkitIncoming.canUseFullScreenIntent();
    } catch (_) {
      return true;
    }
  }

  static Future<void> askFullScreen() async {
    if (!Platform.isAndroid) return;
    try {
      await FlutterCallkitIncoming.requestFullIntentPermission();
    } catch (_) {}
  }
}

