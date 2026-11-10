import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  }
}
