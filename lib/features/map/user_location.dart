import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../core/l10n.dart';
import '../../core/widgets.dart';

/// Centre de la Tunisie (vue de départ des cartes).
const LatLng tunisiaCenter = LatLng(34.0, 9.5);

/// Position du téléphone (avec demande d'autorisation). Retourne null si refusée ou introuvable.
Future<LatLng?> getUserLocation(BuildContext context) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      if (context.mounted) showMsg(context, tr('loc_off'), error: true);
      return null;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      if (context.mounted) showMsg(context, tr('loc_denied'), error: true);
      return null;
    }
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)),
    );
    return LatLng(pos.latitude, pos.longitude);
  } catch (_) {
    if (context.mounted) showMsg(context, tr('loc_error'), error: true);
    return null;
  }
}
