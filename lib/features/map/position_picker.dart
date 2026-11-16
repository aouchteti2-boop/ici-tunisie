import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_repo.dart';
import '../pro/pro_errors.dart';
import '../pro/pro_screens.dart';
import 'user_location.dart';

/// Le professionnel place son lieu de travail sur la carte (facultatif, visible par les clients).
class PositionPickerScreen extends StatefulWidget {
  const PositionPickerScreen({super.key});
  @override
  State<PositionPickerScreen> createState() => _PositionPickerScreenState();
}

class _PositionPickerScreenState extends State<PositionPickerScreen> {
  final MapController _map = MapController();
  LatLng _center = tunisiaCenter;
  double _zoom = 6.3;
  LatLng? _pos;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final pro = await ensureProRow();
      final lat = pro['latitude'] as num?;
      final lng = pro['longitude'] as num?;
      if (lat != null && lng != null) {
        _pos = LatLng(lat.toDouble(), lng.toDouble());
        _center = _pos!;
        _zoom = 15;
      } else {
        final govs = await GeoRepo.governorates();
        final g = govs.firstWhere((x) => x['id'] == pro['governorate_id'], orElse: () => <String, dynamic>{});
        if (g['latitude'] != null) {
          _center = LatLng((g['latitude'] as num).toDouble(), (g['longitude'] as num).toDouble());
          _zoom = 10;
        }
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _gps() async {
    final p = await getUserLocation(context);
    if (p == null || !mounted) return;
    setState(() => _pos = p);
    try {
      _map.move(p, 16);
    } catch (_) {}
  }

  Future<void> _save(LatLng? p) async {
    setState(() => _busy = true);
    try {
      await supabase.from('professional_profiles').update({
        'latitude': p == null ? null : double.parse(p.latitude.toStringAsFixed(5)),
        'longitude': p == null ? null : double.parse(p.longitude.toStringAsFixed(5)),
      }).eq('user_id', supabase.auth.currentUser!.id);
      if (mounted) {
        setState(() => _pos = p);
        showMsg(context, tr('position_saved'));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = AppBar(title: Text(tr('set_position')));
    if (_loading) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: bar,
      body: Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(initialCenter: _center, initialZoom: _zoom, onTap: (_, p) => setState(() => _pos = p)),
          children: [
            TileLayer(urlTemplate: 'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png', subdomains: const ['a', 'b', 'c', 'd'], userAgentPackageName: 'tn.ici.ici_tunisie', maxZoom: 20),
            if (_pos != null) MarkerLayer(markers: [Marker(point: _pos!, width: 46, height: 46, child: const Icon(Icons.location_on, size: 46, color: AppColors.primary))]),
          ],
        ),
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)]),
            child: Text(_pos == null ? '${tr('position_hint')}\n${tr('position_none')}' : tr('position_set'), style: const TextStyle(fontSize: 13)),
          ),
        ),
        Positioned(left: 8, bottom: 4, child: Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), color: Colors.white70, child: Text(tr('osm_credit'), style: const TextStyle(fontSize: 10)))),
        Positioned(
          left: 16,
          right: 16,
          bottom: 24,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            AppButton(label: tr('use_gps'), secondary: true, onPressed: _busy ? null : _gps),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: AppButton(label: tr('save_position'), loading: _busy, onPressed: _pos == null ? null : () => _save(_pos))),
              const SizedBox(width: 8),
              TextButton(onPressed: _busy ? null : () => _save(null), child: Text(tr('clear_position'))),
            ]),
          ]),
        ),
      ]),
    );
  }
}
