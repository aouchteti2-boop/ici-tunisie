import 'dart:convert';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'config.dart';
import 'notifier.dart';
import '../features/calls/callkit.dart';

/// Notifications push (Firebase) : le téléphone sonne même quand l'application est fermée.
/// Les clés viennent de GitHub (secrets FIREBASE_*). Sans clés, rien ne se passe et l'application marche normalement.
class PushService {
  PushService._();
  static final PushService i = PushService._();

  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  // Version web (PWA) : application web Firebase + clé « Web Push »
  static const _webApiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
  static const _webAppId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  static const _vapidKey = String.fromEnvironment('FIREBASE_VAPID_KEY');

  bool _listening = false;

  /// Ce téléphone est bien enregistré pour ce compte (le serveur peut lui envoyer des notifications).
  final registered = ValueNotifier<bool>(false);

  /// Dernière erreur (affichée quand l'utilisateur touche « Activer les notifications »).
  String? lastError;

  bool get enabled => kIsWeb
      ? _webApiKey.isNotEmpty && _webAppId.isNotEmpty && _vapidKey.isNotEmpty && _senderId.isNotEmpty && _projectId.isNotEmpty
      : _apiKey.isNotEmpty && _appId.isNotEmpty && _senderId.isNotEmpty && _projectId.isNotEmpty;

  /// À appeler une fois connecté : demande l'autorisation, enregistre le téléphone et écoute les ouvertures.
  Future<void> start() async {
    if (!enabled) return;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: const FirebaseOptions(
              apiKey: kIsWeb ? _webApiKey : _apiKey,
              appId: kIsWeb ? _webAppId : _appId,
              messagingSenderId: _senderId,
              projectId: _projectId),
        );
      }
      if (kIsWeb && !await FirebaseMessaging.instance.isSupported()) {
        lastError = 'unsupported';
        return;
      }
      final fm = FirebaseMessaging.instance;
      final perm = await fm.requestPermission(alert: true, badge: true, sound: true);
      if (perm.authorizationStatus != AuthorizationStatus.authorized &&
          perm.authorizationStatus != AuthorizationStatus.provisional) {
        lastError = 'denied';
        return;
      }
      final token = await fm.getToken(vapidKey: kIsWeb ? _vapidKey : null);
      if (token == null) {
        lastError = 'no-token';
        return;
      }
      await _register(token);
      if (!_listening) {
        _listening = true;
        fm.onTokenRefresh.listen(_register);
        FirebaseMessaging.onMessageOpenedApp.listen(_open);
        final initial = await fm.getInitialMessage();
        if (initial != null) _open(initial);
      }
    } catch (e) {
      lastError = '$e';
      debugPrint('Push: $e');
    }
  }

  /// État de l'autorisation (null = notifications impossibles ici, ex. iPhone hors écran d'accueil).
  Future<AuthorizationStatus?> status() async {
    if (!enabled) return null;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
          options: const FirebaseOptions(
              apiKey: kIsWeb ? _webApiKey : _apiKey,
              appId: kIsWeb ? _webAppId : _appId,
              messagingSenderId: _senderId,
              projectId: _projectId),
        );
      }
      if (kIsWeb && !await FirebaseMessaging.instance.isSupported()) return null;
      return (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus;
    } catch (_) {
      return null;
    }
  }

  /// Bouton « Activer les notifications » : le navigateur (surtout iPhone) exige un geste de l'utilisateur.
  Future<AuthorizationStatus?> enableFromTap() async {
    await start();
    return status();
  }

  /// À appeler avant la déconnexion : ce téléphone ne reçoit plus les notifications de ce compte.
  Future<void> forget() async {
    if (!enabled || Firebase.apps.isEmpty) return;
    try {
      final token = await FirebaseMessaging.instance.getToken(vapidKey: kIsWeb ? _vapidKey : null);
      if (token != null) await supabase.rpc('unregister_device', params: {'p_token': token});
    } catch (_) {}
    registered.value = false;
  }

  Future<void> _register(String token) async {
    try {
      await supabase.rpc('register_device', params: {'p_token': token, 'p_platform': kIsWeb ? 'web' : (CallKit.platformTag ?? defaultTargetPlatform.name)});
      lastError = null;
      registered.value = true;
    } catch (e) {
      lastError = '$e';
      debugPrint('Push register: $e');
    }
  }

  /// L'utilisateur a touché la notification : on ouvre le bon écran.
  void _open(RemoteMessage m) {
    final ctx = appNavigatorKey.currentContext;
    final open = InAppNotifier.i.onOpen;
    if (ctx == null || open == null) return;
    var data = <String, dynamic>{};
    try {
      final raw = m.data['data'];
      if (raw is String && raw.isNotEmpty) data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {}
    open(ctx, {'id': m.data['id'], 'kind': (m.data['kind'] as String?) ?? '', 'data': data});
  }
}
