// LENA — carte du livreur dans l'application : sa position en direct, la destination et le trajet.
// Fond de carte OpenStreetMap, adresse → point via Nominatim, trajet via OSRM.
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'core.dart';
import 'i18n.dart';

const _tunis = LatLng(36.8065, 10.1815);
final Map<String, LatLng?> _geoCache = {};
/// Vrai si la dernière adresse a été trouvée telle quelle (sinon : ville ou gouvernorat seulement)
bool geoExact = true;

Future<LatLng?> geocodeTn(List<String?> parts) async {
  final clean = [for (final p in parts) if ((p ?? '').trim().isNotEmpty) p!.trim()];
  // Du plus précis au plus large : adresse complète, puis ville + gouvernorat, puis gouvernorat
  final tries = <String>{
    clean.join(', '),
    if (clean.length > 1) clean.sublist(clean.length > 2 ? clean.length - 2 : 1).join(', '),
    if (clean.isNotEmpty) clean.last,
  };
  for (final q in tries) {
    if (q.isEmpty) continue;
    geoExact = q == tries.first;
    if (_geoCache.containsKey(q)) {
      if (_geoCache[q] != null) return _geoCache[q];
      continue;
    }
    try {
      final r = await http.get(Uri.https('nominatim.openstreetmap.org', '/search',
          {'q': '$q, Tunisie', 'format': 'json', 'limit': '1', 'countrycodes': 'tn'}), headers: {'Accept-Language': 'fr'});
      final l = jsonDecode(r.body) as List;
      final p = l.isEmpty ? null : LatLng(double.parse('${l[0]['lat']}'), double.parse('${l[0]['lon']}'));
      _geoCache[q] = p;
      if (p != null) return p;
    } catch (e, st) { logError(e, 'route', st); }
  }
  return null;
}

/// Ouvre la carte : vers la boutique (à récupérer / retour) ou vers le client (à livrer).
void openDriverRoute(BuildContext context, Map<String, dynamic> o) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => DriverRouteScreen(order: o)));

class DriverRouteScreen extends StatefulWidget {
  final Map<String, dynamic> order;
  const DriverRouteScreen({super.key, required this.order});
  @override
  State<DriverRouteScreen> createState() => _DriverRouteScreenState();
}

class _DriverRouteScreenState extends State<DriverRouteScreen> {
  final _map = MapController();
  LatLng? _me, _dest;
  List<LatLng> _line = [];
  double? _km, _min;
  bool _follow = true, _loading = true, _approx = false;
  String? _err;
  StreamSubscription<Position>? _sub;
  DateTime _lastRoute = DateTime(2000);

  Map<String, dynamic> get o => widget.order;
  bool get _toShop => const ['assigned_driver', 'returning'].contains('${o['status']}');
  Map<String, dynamic> get _m => asMap(o['merchant'] is Map ? o['merchant'] : null);
  String get _destName => _toShop ? '${o['merchant'] is Map ? _m['name'] : o['merchant'] ?? ''}' : '${o['customer'] ?? o['customer_name'] ?? ''}';
  String get _destAddr => _toShop
      ? [o['merchant_address'] ?? _m['address'], o['merchant_governorate'] ?? _m['governorate']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ')
      : [o['address'], o['city'], o['governorate']].where((x) => '${x ?? ''}'.isNotEmpty).join(', ');
  String get _destPhone => _toShop ? '${o['merchant_phone'] ?? _m['phone'] ?? ''}' : '${o['phone'] ?? ''}';

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _dest = _toShop
        ? await geocodeTn([o['merchant_address'] ?? _m['address'], o['merchant_governorate'] ?? _m['governorate']])
        : await geocodeTn([o['address'], o['city'], o['governorate']]);
    _approx = _dest != null && !geoExact;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
        _err = t('live_perm');
      } else {
        final p = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
        _me = LatLng(p.latitude, p.longitude);
        _sub = Geolocator.getPositionStream(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 15)).listen((p) {
          if (!mounted) return;
          setState(() => _me = LatLng(p.latitude, p.longitude));
          if (_follow) _map.move(_me!, _map.camera.zoom);
          if (DateTime.now().difference(_lastRoute).inSeconds > 60) _route();
        });
      }
    } catch (e) {
      _err = errText(e);
    }
    await _route();
    if (!mounted) return;
    setState(() => _loading = false);
    _fit();
  }

  Future<void> _route() async {
    final a = _me, b = _dest;
    if (a == null || b == null) return;
    _lastRoute = DateTime.now();
    try {
      final r = await http.get(Uri.parse('https://router.project-osrm.org/route/v1/driving/'
          '${a.longitude},${a.latitude};${b.longitude},${b.latitude}?overview=full&geometries=geojson'));
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      final route = (j['routes'] as List).first as Map<String, dynamic>;
      final coords = (route['geometry']['coordinates'] as List).map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())).toList();
      if (!mounted) return;
      setState(() {
        _line = coords;
        _km = (route['distance'] as num) / 1000;
        _min = (route['duration'] as num) / 60;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _line = [a, b];
        _km = const Distance().as(LengthUnit.Meter, a, b) / 1000;
        _min = null;
      });
    }
  }

  void _fit() {
    final pts = [if (_me != null) _me!, if (_dest != null) _dest!];
    if (pts.length == 2) {
      _map.fitCamera(CameraFit.bounds(bounds: LatLngBounds.fromPoints(pts), padding: const EdgeInsets.fromLTRB(40, 80, 40, 260)));
    } else if (pts.length == 1) {
      _map.move(pts.first, 15);
    }
  }

  Marker _pin(LatLng p, IconData i, Color c) => Marker(
        point: p,
        width: 48,
        height: 48,
        child: Container(
          decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8)]),
          child: Icon(i, color: Colors.white, size: 22),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_toShop ? t('rt_to_shop') : t('rt_to_client'))),
        body: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _me ?? _dest ?? _tunis,
              initialZoom: 13,
              onPositionChanged: (_, gesture) {
                if (gesture && _follow) setState(() => _follow = false);
              },
            ),
            children: [
              TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'tn.lena.lena_market'),
              if (_line.length > 1) PolylineLayer(polylines: [Polyline(points: _line, strokeWidth: 6, color: cBlue)]),
              MarkerLayer(markers: [
                if (_dest != null) _pin(_dest!, _toShop ? Icons.storefront_rounded : Icons.home_rounded, cOrange),
                if (_me != null) _pin(_me!, Icons.two_wheeler_rounded, cBlue),
              ]),
              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap'), TextSourceAttribution('OSRM')]),
            ],
          ),
          if (_loading) const Center(child: CircularProgressIndicator()),
          Positioned(
            right: 12,
            top: 12,
            child: Column(children: [
              FloatingActionButton.small(
                heroTag: 'me',
                onPressed: () {
                  setState(() => _follow = true);
                  if (_me != null) _map.move(_me!, 16);
                },
                child: Icon(_follow ? Icons.my_location_rounded : Icons.location_searching_rounded),
              ),
              const SizedBox(height: 8),
              FloatingActionButton.small(heroTag: 'fit', onPressed: _fit, child: const Icon(Icons.zoom_out_map_rounded)),
            ]),
          ),
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: SafeArea(
              child: Material(
                elevation: 6,
                borderRadius: BorderRadius.circular(24),
                color: Theme.of(context).colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(_toShop ? Icons.storefront_rounded : Icons.person_pin_circle_rounded, color: cOrange),
                      const SizedBox(width: 8),
                      Expanded(child: Text('$_destName · ${o['number'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                      if (_km != null)
                        Text('${_km!.toStringAsFixed(1)} km${_min != null ? ' · ${_min!.round()} min' : ''}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: cBlue)),
                    ]),
                    const SizedBox(height: 4),
                    Text(_destAddr, style: const TextStyle(color: cMuted)),
                    if (_dest == null && !_loading) Text(t('rt_not_found'), style: const TextStyle(color: cRed, fontSize: 12.5)),
                    if (_approx) Text(t('rt_approx'), style: const TextStyle(color: cOrange, fontSize: 12.5, fontWeight: FontWeight.w700)),
                    if (_err != null) Text(_err!, style: const TextStyle(color: cRed, fontSize: 12.5)),
                    if (!_toShop && (o['cod'] ?? o['cod_expected']) != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text('${t('d_cod')} : ${money(o['cod'] ?? o['cod_expected'])}', style: const TextStyle(fontWeight: FontWeight.w800, color: cOrange)),
                      ),
                    const SizedBox(height: 10),
                    Row(children: [
                      if (_destPhone.isNotEmpty)
                        Expanded(child: FilledButton.icon(onPressed: () => callPhone(_destPhone), icon: const Icon(Icons.call_rounded), label: Text(t('call')))),
                      if (_destPhone.isNotEmpty) const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _destAddr.isEmpty ? null : openMaps(_destAddr),
                          icon: const Icon(Icons.open_in_new_rounded),
                          label: Text(t('rt_other_app')),
                        ),
                      ),
                    ]),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      );
}
