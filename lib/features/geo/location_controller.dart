import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Zone choisie par le client (gouvernorat + délégation facultative), mémorisée sur le téléphone.
class LocationController extends ChangeNotifier {
  LocationController._();
  static final LocationController i = LocationController._();

  int? governorateId;
  int? delegationId;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    governorateId = p.getInt('loc_gov');
    delegationId = p.getInt('loc_del');
  }

  Future<void> set(int? gov, int? del) async {
    governorateId = gov;
    delegationId = del;
    final p = await SharedPreferences.getInstance();
    gov == null ? await p.remove('loc_gov') : await p.setInt('loc_gov', gov);
    del == null ? await p.remove('loc_del') : await p.setInt('loc_del', del);
    notifyListeners();
    syncToServer();
  }

  /// Copie la zone sur le serveur : les offres de la 7ouma sont envoyées aux clients de la zone.
  Future<void> syncToServer() async {
    try {
      if (Supabase.instance.client.auth.currentUser == null) return;
      // Pas de zone choisie sur ce téléphone : on garde celle du serveur (ne pas l'effacer)
      if (governorateId == null) return;
      await Supabase.instance.client
          .rpc('set_my_zone', params: {'p_governorate': governorateId, 'p_delegation': delegationId});
    } catch (_) {}
  }
}
