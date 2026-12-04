// Équipe d'une boutique : un membre (gérant / caissier) se connecte avec SON compte puis
// « entre » dans la boutique. Toutes les requêtes portent alors l'en-tête x-acting-shop :
// le serveur vérifie le rôle et fait agir la requête au nom de la boutique (voir 079_roles_equipe.sql).
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';

class ActingShop extends ChangeNotifier {
  ActingShop._();
  static final ActingShop i = ActingShop._();
  static const _key = 'houmti_acting_shop';

  String? id;
  String? name;
  String? role; // manager | cashier
  bool get active => id != null;
  bool get cashier => role == 'cashier';

  void _apply() {
    if (id != null) {
      supabase.rest.headers['x-acting-shop'] = id!;
    } else {
      supabase.rest.headers.remove('x-acting-shop');
    }
  }

  /// Au démarrage : reprend la boutique où l'on travaillait (si l'on est toujours dans l'équipe).
  Future<void> restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString('$_key:${supabase.auth.currentUser?.id}');
      if (raw == null) return;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      id = m['id'] as String?;
      name = m['name'] as String?;
      role = m['role'] as String?;
      _apply();
    } catch (_) {
      id = name = role = null;
      _apply();
    }
  }

  Future<void> enter(String shopId, String shopName, String staffRole) async {
    id = shopId;
    name = shopName;
    role = staffRole;
    _apply();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('$_key:${supabase.auth.currentUser?.id}', jsonEncode({'id': id, 'name': name, 'role': role}));
    } catch (_) {}
    notifyListeners();
  }

  Future<void> exit() async {
    final me = supabase.auth.currentUser?.id;
    id = name = role = null;
    _apply();
    try {
      final p = await SharedPreferences.getInstance();
      await p.remove('$_key:$me');
    } catch (_) {}
    notifyListeners();
  }
}

/// L'identité pour les données : la boutique quand on travaille pour elle, sinon soi-même.
/// (Pour les fichiers envoyés dans le stockage, garder supabase.auth.currentUser!.id.)
String get myUid => ActingShop.i.id ?? supabase.auth.currentUser!.id;
String? get myUidOrNull => ActingShop.i.id ?? supabase.auth.currentUser?.id;
