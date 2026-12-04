import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart' hide Path;
import '../../core/config.dart';
import '../../core/contact.dart';
import '../../core/glass.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart' show showMsg;
import '../map/base_map.dart';
import '../map/user_location.dart';

// =====================================================================================
// Cartes des livraisons : vrai trajet par la route (OSRM, gratuit, sans clé), durée estimée,
// livreur en direct, recentrer, plein écran, navigation Google Maps. Carte de travail du livreur.
// =====================================================================================

class RouteInfo {
  final List<LatLng> line;
  final double km;
  final double minutes;
  final bool road; // false = ligne droite (service de trajet indisponible)
  const RouteInfo(this.line, this.km, this.minutes, this.road);
}

/// Trajet par la route entre plusieurs points (mémorisé ; ligne droite si le service ne répond pas)
class RouteService {
  RouteService._();
  static final Map<String, RouteInfo> _cache = {};

  static String _key(List<LatLng> pts) =>
      pts.map((p) => '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}').join(';');

  static RouteInfo straight(List<LatLng> pts) {
    var km = 0.0;
    for (var i = 1; i < pts.length; i++) {
      km += const Distance().as(LengthUnit.Meter, pts[i - 1], pts[i]) / 1000;
    }
    // ~25 km/h en ville, détours compris
    return RouteInfo(pts, km * 1.25, km * 1.25 / 25 * 60, false);
  }

  static Future<RouteInfo> route(List<LatLng> pts) async {
    if (pts.length < 2) return RouteInfo(pts, 0, 0, false);
    final key = _key(pts);
    final hit = _cache[key];
    if (hit != null) return hit;
    try {
      final coords = pts.map((p) => '${p.longitude},${p.latitude}').join(';');
      final r = await http
          .get(Uri.parse('https://router.project-osrm.org/route/v1/driving/$coords?overview=full&geometries=geojson'))
          .timeout(const Duration(seconds: 8));
      if (r.statusCode == 200) {
        final j = jsonDecode(r.body) as Map<String, dynamic>;
        final routes = j['routes'] as List?;
        if (routes != null && routes.isNotEmpty) {
          final rt = routes.first as Map<String, dynamic>;
          final line = [
            for (final c in (rt['geometry']['coordinates'] as List))
              LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble())
          ];
          // Moto en ville : un peu plus rapide que la voiture estimée par OSRM aux heures chargées
          final info = RouteInfo(line, (rt['distance'] as num) / 1000, (rt['duration'] as num) / 60 * 1.1, true);
          _cache[key] = info;
          return info;
        }
      }
    } catch (_) {}
    return straight(pts);
  }
}

String etaText(RouteInfo r) {
  final m = r.minutes.round().clamp(1, 600);
  final t = m >= 60 ? '${m ~/ 60} h ${(m % 60).toString().padLeft(2, '0')}' : '$m min';
  return '≈ $t · ${r.km.toStringAsFixed(1)} km';
}

// ------------------------------------------------------------------ Marqueurs
class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  final Color fg;
  const _Badge(this.text, this.color, this.fg);
  @override
  Widget build(BuildContext context) => Container(
        width: 30,
        height: 30,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2))],
        ),
        child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 13)),
      );
}

/// Point bleu du livreur, avec un halo qui pulse
class DriverDot extends StatefulWidget {
  final bool me;
  const DriverDot({super.key, this.me = false});
  @override
  State<DriverDot> createState() => _DriverDotState();
}

class _DriverDotState extends State<DriverDot> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Stack(alignment: Alignment.center, children: [
          Container(
            width: 18 + 36 * _c.value,
            height: 18 + 36 * _c.value,
            decoration: BoxDecoration(
                shape: BoxShape.circle, color: const Color(0xFF1A73E8).withValues(alpha: 0.30 * (1 - _c.value))),
          ),
          child!,
        ]),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: const Color(0xFF1A73E8),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
          ),
          child: Icon(widget.me ? Icons.navigation_rounded : Icons.two_wheeler, color: Colors.white, size: 18),
        ),
      );
}

Widget _mapButton(IconData icon, String tip, VoidCallback onTap) => Material(
      color: Colors.white,
      elevation: 3,
      shadowColor: Colors.black38,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Tooltip(
          message: tip,
          child: Padding(padding: const EdgeInsets.all(10), child: Icon(icon, size: 21, color: const Color(0xFF1C1C1E))),
        ),
      ),
    );

// ------------------------------------------------------------------ Carte d'une course
/// Trajet par la route, A (départ) → B (arrivée), livreur en direct et durée estimée.
/// [status] : pending / accepted / picked_up / delivered … ; [forDriver] : boutons de navigation.
class DeliveryMap extends StatefulWidget {
  final LatLng? pickup;
  final LatLng? dropoff;
  final LatLng? driver;
  final String status;
  final bool forDriver;
  final double height;
  final bool fullscreen;
  const DeliveryMap(
      {super.key,
      this.pickup,
      this.dropoff,
      this.driver,
      this.status = 'pending',
      this.forDriver = false,
      this.height = 240,
      this.fullscreen = false});
  @override
  State<DeliveryMap> createState() => _DeliveryMapState();
}

class _DeliveryMapState extends State<DeliveryMap> {
  final _map = MapController();
  RouteInfo? _trip; // A → B
  RouteInfo? _toNext; // livreur → prochaine étape
  bool _ready = false;

  LatLng? get _next => widget.status == 'picked_up' ? widget.dropoff : (widget.pickup ?? widget.dropoff);

  @override
  void initState() {
    super.initState();
    _routes();
  }

  @override
  void didUpdateWidget(DeliveryMap old) {
    super.didUpdateWidget(old);
    if (old.pickup != widget.pickup || old.dropoff != widget.dropoff || old.driver != widget.driver || old.status != widget.status) {
      _routes();
    }
  }

  Future<void> _routes() async {
    final a = widget.pickup, b = widget.dropoff, d = widget.driver, n = _next;
    final trip = a != null && b != null ? await RouteService.route([a, b]) : null;
    final live = widget.status == 'accepted' || widget.status == 'picked_up';
    final toNext = live && d != null && n != null ? await RouteService.route([d, n]) : null;
    if (!mounted) return;
    setState(() { _trip = trip; _toNext = toNext; });
  }

  List<LatLng> get _pts => [widget.pickup, widget.dropoff, widget.driver].whereType<LatLng>().toList();

  void _fit() {
    final pts = [..._pts, ...?_trip?.line, ...?_toNext?.line];
    if (pts.length < 2 || !_ready) return;
    _map.fitCamera(CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.fromLTRB(40, 70, 40, 40), maxZoom: 17));
  }

  @override
  Widget build(BuildContext context) {
    final pts = _pts;
    if (pts.isEmpty) return const SizedBox.shrink();
    final live = widget.status == 'accepted' || widget.status == 'picked_up';
    final info = live && _toNext != null ? _toNext : _trip;
    final map = FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: pts.first,
        initialZoom: 15,
        initialCameraFit: pts.length > 1
            ? CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.fromLTRB(40, 70, 40, 40), maxZoom: 16)
            : null,
        onMapReady: () => _ready = true,
        interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
      ),
      children: [
        const BaseMapLayer(),
        PolylineLayer(polylines: [
          if (_trip != null) ...[
            Polyline(points: _trip!.line, strokeWidth: 8, color: Colors.white),
            Polyline(points: _trip!.line, strokeWidth: 5, color: const Color(0xFF1C1C1E)),
          ],
          if (_toNext != null)
            Polyline(
                points: _toNext!.line,
                strokeWidth: 5,
                color: const Color(0xFF1A73E8),
                pattern: StrokePattern.dashed(segments: const [10, 8])),
        ]),
        MarkerLayer(markers: [
          if (widget.pickup != null)
            Marker(point: widget.pickup!, width: 30, height: 30, child: const _Badge('A', Color(0xFF1C1C1E), Colors.white)),
          if (widget.dropoff != null)
            Marker(point: widget.dropoff!, width: 30, height: 30, child: const _Badge('B', AppColors.red, Colors.white)),
          if (widget.driver != null)
            Marker(point: widget.driver!, width: 60, height: 60, child: DriverDot(me: widget.forDriver)),
        ]),
      ],
    );
    final body = Stack(children: [
      map,
      // Durée / distance
      if (info != null)
        Positioned(
          left: 10,
          top: 10,
          child: Glass(
            borderRadius: BorderRadius.circular(16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(live ? Icons.two_wheeler : Icons.route_outlined, size: 18, color: AppColors.text),
              const SizedBox(width: 6),
              Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(etaText(info), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, color: AppColors.text)),
                if (live)
                  Text(widget.status == 'picked_up' ? tr('map_to_dropoff') : tr('map_to_pickup'),
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
              ]),
            ]),
          ),
        ),
      Positioned(
        right: 10,
        top: 10,
        child: Column(children: [
          if (!widget.fullscreen) ...[
            _mapButton(Icons.open_in_full_rounded, tr('home_map_full'), () {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => Scaffold(
                            appBar: GlassAppBar(title: Text(tr('dj_title'))),
                            body: DeliveryMap(
                              pickup: widget.pickup,
                              dropoff: widget.dropoff,
                              driver: widget.driver,
                              status: widget.status,
                              forDriver: widget.forDriver,
                              fullscreen: true,
                            ),
                          )));
            }),
            const SizedBox(height: 8),
          ],
          _mapButton(Icons.center_focus_strong_rounded, tr('map_recenter'), _fit),
        ]),
      ),
      // Navigation (livreur) : ouvrir le GPS vers la prochaine étape
      if (widget.forDriver && live && _next != null)
        Positioned(
          left: 10,
          bottom: 10,
          child: FilledButton.icon(
            onPressed: () => openDirections(context, _next!.latitude, _next!.longitude),
            icon: const Icon(Icons.navigation_rounded, size: 18),
            label: Text(widget.status == 'picked_up' ? tr('map_nav_dropoff') : tr('map_nav_pickup')),
          ),
        ),
      if (_trip != null && !_trip!.road)
        Positioned(
          right: 10,
          bottom: 10,
          child: Text(tr('map_straight'), style: TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
        ),
    ]);
    if (widget.fullscreen) return body;
    return ClipRRect(borderRadius: BorderRadius.circular(22), child: SizedBox(height: widget.height, child: body));
  }
}

// ------------------------------------------------------------------ Carte de travail du livreur
/// Le livreur voit sa position, les courses disponibles (prix sur la carte) et ses courses en cours.
class DriverWorkMap extends StatefulWidget {
  final List<DbRow> open;
  final List<DbRow> active;
  final LatLng? me;
  final void Function(DbRow job) onOpen;
  final VoidCallback onLocate;
  const DriverWorkMap(
      {super.key, required this.open, required this.active, required this.me, required this.onOpen, required this.onLocate});
  @override
  State<DriverWorkMap> createState() => _DriverWorkMapState();
}

class _DriverWorkMapState extends State<DriverWorkMap> {
  final _map = MapController();
  bool _ready = false;

  /// Carte des commandes : où il y a de la demande dans le gouvernorat (sans données personnelles)
  bool _heat = false;
  List<Map<String, dynamic>> _spots = const [];

  Future<void> _toggleHeat() async {
    if (_heat) {
      setState(() => _heat = false);
      return;
    }
    try {
      final r = await supabase.rpc('driver_heatmap');
      if (!mounted) return;
      setState(() {
        _spots = List<Map<String, dynamic>>.from(r as List);
        _heat = true;
      });
      if (_spots.isEmpty) showMsg(context, tr('heat_empty'));
    } catch (e) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  static LatLng? _p(DbRow j, String a) =>
      j['${a}_lat'] is num && j['${a}_lng'] is num ? LatLng((j['${a}_lat'] as num).toDouble(), (j['${a}_lng'] as num).toDouble()) : null;

  List<LatLng> get _all => <LatLng?>[
        widget.me,
        for (final j in widget.open) _p(j, 'pickup'),
        for (final j in widget.active) ...[_p(j, 'pickup'), _p(j, 'dropoff')],
      ].whereType<LatLng>().toList();

  void _fit() {
    final pts = _all;
    if (!_ready || pts.isEmpty) return;
    if (pts.length == 1) {
      _map.move(pts.first, 15);
    } else {
      _map.fitCamera(CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(50), maxZoom: 16));
    }
  }

  @override
  void didUpdateWidget(DriverWorkMap old) {
    super.didUpdateWidget(old);
    if (old.me == null && widget.me != null) WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  Widget _pricePin(DbRow j, {bool active = false}) {
    final price = j['price_offer'];
    final direct = j['direct'] == true;
    return GestureDetector(
      onTap: () => widget.onOpen(j),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: active ? const Color(0xFF1A73E8) : (direct ? AppColors.red : const Color(0xFF1C1C1E)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6, offset: Offset(0, 2))],
          ),
          child: Text(
            price == null ? (active ? tr('drv_in_progress') : '?') : '${(price as num).toStringAsFixed(price % 1 == 0 ? 0 : 1)} DT',
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5),
          ),
        ),
        CustomPaint(size: const Size(12, 7), painter: _Tip(active ? const Color(0xFF1A73E8) : (direct ? AppColors.red : const Color(0xFF1C1C1E)))),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final center = widget.me ?? (all.isNotEmpty ? all.first : tunisiaCenter);
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 300,
        child: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: center,
              initialZoom: all.isEmpty ? 7 : 14,
              initialCameraFit: all.length > 1
                  ? CameraFit.coordinates(coordinates: all, padding: const EdgeInsets.all(50), maxZoom: 15)
                  : null,
              onMapReady: () => _ready = true,
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            ),
            children: [
              const BaseMapLayer(),
              if (_heat)
                CircleLayer(circles: [
                  for (final h in _spots)
                    CircleMarker(
                      point: LatLng((h['lat'] as num).toDouble(), (h['lng'] as num).toDouble()),
                      radius: 260 + 90.0 * ((h['weight'] as num).toDouble().clamp(1, 12)),
                      useRadiusInMeter: true,
                      color: AppColors.red.withValues(alpha: (0.12 + 0.05 * (h['weight'] as num).toDouble()).clamp(0.12, 0.5)),
                      borderColor: AppColors.red.withValues(alpha: 0.5),
                      borderStrokeWidth: 1,
                    ),
                ]),
              PolylineLayer(polylines: [
                for (final j in widget.active)
                  if (_p(j, 'pickup') != null && _p(j, 'dropoff') != null)
                    Polyline(
                        points: [_p(j, 'pickup')!, _p(j, 'dropoff')!],
                        strokeWidth: 4,
                        color: const Color(0xFF1A73E8),
                        pattern: StrokePattern.dashed(segments: const [10, 8])),
              ]),
              MarkerLayer(markers: [
                for (final j in widget.active) ...[
                  if (_p(j, 'pickup') != null)
                    Marker(point: _p(j, 'pickup')!, width: 30, height: 30, child: const _Badge('A', Color(0xFF1C1C1E), Colors.white)),
                  if (_p(j, 'dropoff') != null)
                    Marker(
                        point: _p(j, 'dropoff')!,
                        width: 90,
                        height: 42,
                        alignment: Alignment.topCenter,
                        child: _pricePin(j, active: true)),
                ],
                for (final j in widget.open)
                  if (_p(j, 'pickup') != null)
                    Marker(point: _p(j, 'pickup')!, width: 90, height: 42, alignment: Alignment.topCenter, child: _pricePin(j)),
                if (widget.me != null) Marker(point: widget.me!, width: 60, height: 60, child: const DriverDot(me: true)),
              ]),
            ],
          ),
          Positioned(
            right: 10,
            top: 10,
            child: Column(children: [
              _mapButton(Icons.my_location_rounded, tr('my_houma'), widget.onLocate),
              const SizedBox(height: 8),
              _mapButton(Icons.center_focus_strong_rounded, tr('map_recenter'), _fit),
              const SizedBox(height: 8),
              _mapButton(_heat ? Icons.local_fire_department_rounded : Icons.local_fire_department_outlined,
                  tr('heat_title'), _toggleHeat),
            ]),
          ),
          if (widget.open.isNotEmpty && widget.open.every((j) => _p(j, 'pickup') == null))
            Positioned(
              left: 10,
              bottom: 10,
              right: 60,
              child: Glass(
                borderRadius: BorderRadius.circular(14),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Text(tr('map_jobs_no_pos'), style: TextStyle(fontSize: 12, color: AppColors.text)),
              ),
            ),
        ]),
      ),
    );
  }
}

class _Tip extends CustomPainter {
  final Color color;
  _Tip(this.color);
  @override
  void paint(Canvas canvas, Size s) {
    final p = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width / 2, s.height)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _Tip old) => old.color != color;
}
