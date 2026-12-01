import 'package:flutter/cupertino.dart' show CupertinoIcons;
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
import 'base_map.dart';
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
        // Pas encore de position : on centre sur la délégation (ex. La Marsa), sinon le gouvernorat
        final govId = pro['governorate_id'] as int?;
        final delId = pro['delegation_id'] as int?;
        Map<String, dynamic> d = {};
        if (govId != null && delId != null) {
          final dels = await GeoRepo.delegations(govId);
          d = dels.firstWhere((x) => x['id'] == delId, orElse: () => <String, dynamic>{});
        }
        if (d['latitude'] != null) {
          _center = LatLng((d['latitude'] as num).toDouble(), (d['longitude'] as num).toDouble());
          _zoom = 14;
        } else {
          final govs = await GeoRepo.governorates();
          final g = govs.firstWhere((x) => x['id'] == govId, orElse: () => <String, dynamic>{});
          if (g['latitude'] != null) {
            _center = LatLng((g['latitude'] as num).toDouble(), (g['longitude'] as num).toDouble());
            _zoom = 10;
          }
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
            const BaseMapLayer(),
            if (_pos != null) MarkerLayer(markers: [Marker(point: _pos!, width: 46, height: 46, child: Icon(CupertinoIcons.location_solid, size: 46, color: AppColors.primary))]),
          ],
        ),
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)]),
            child: Text(_pos == null ? '${tr('position_hint')}\n${tr('position_none')}' : tr('position_set'), style: const TextStyle(fontSize: 13)),
          ),
        ),
        const Positioned(left: 0, right: 0, bottom: 0, child: MapCredit()),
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
