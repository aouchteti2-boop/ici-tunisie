import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../geo/geo_repo.dart';
import '../pro/pro_extras.dart';
import '../search/search_repo.dart';
import '../search/search_screens.dart';
import 'user_location.dart';

/// C15 — Carte des professionnels (OpenStreetMap), distance et position du client.
class MapScreen extends StatefulWidget {
  final SearchFilters filters;
  const MapScreen({super.key, required this.filters});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  late SearchFilters _f = widget.filters.copy();
  final MapController _map = MapController();
  List<DbRow> _pros = [];
  LatLng? _me;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_f.lat != null && _f.lng != null) _me = LatLng(_f.lat!, _f.lng!);
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _failed = false; });
    try {
      final data = await SearchRepo.search(_f, limit: 50);
      if (!mounted) return;
      setState(() { _pros = data; _loading = false; });
      WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; });
    }
  }

  void _fit() {
    final pts = <LatLng>[
      for (final p in _pros)
        if (p['latitude'] != null) LatLng((p['latitude'] as num).toDouble(), (p['longitude'] as num).toDouble()),
      if (_me != null) _me!,
    ];
    if (pts.isEmpty) return;
    var minLat = pts.first.latitude, maxLat = pts.first.latitude, minLng = pts.first.longitude, maxLng = pts.first.longitude;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    final span = (maxLat - minLat) > (maxLng - minLng) ? (maxLat - minLat) : (maxLng - minLng);
    final zoom = pts.length == 1 || span < 0.1 ? 12.0 : (span < 0.5 ? 10.0 : (span < 1.5 ? 9.0 : (span < 4 ? 7.0 : 6.0)));
    try {
      _map.move(LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2), zoom);
    } catch (_) {}
  }

  Future<void> _locate() async {
    final p = await getUserLocation(context);
    if (p == null || !mounted) return;
    setState(() { _me = p; _f.lat = p.latitude; _f.lng = p.longitude; });
    await _load();
  }

  Future<void> _setKm(double? km) async {
    if (km != null && _me == null) {
      await _locate();
      if (_me == null) return;
    }
    setState(() => _f.maxKm = km);
    await _load();
  }

  void _showPros(List<DbRow> list) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.6),
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          itemCount: list.length + (list.length > 1 ? 1 : 0),
          separatorBuilder: (_, __) => const SizedBox(height: 8),
          itemBuilder: (_, i) {
            if (list.length > 1 && i == 0) return Text(tr('pros_in_area'), style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.dark));
            return ProCard(pro: list[list.length > 1 ? i - 1 : i]);
          },
        ),
      ),
    );
  }

  List<Marker> _markers() {
    final out = <Marker>[];
    final groups = <int, List<DbRow>>{};
    for (final p in _pros) {
      if (p['latitude'] == null) continue;
      final pt = LatLng((p['latitude'] as num).toDouble(), (p['longitude'] as num).toDouble());
      if (p['is_exact'] == true) {
        out.add(Marker(point: pt, width: 58, height: 58, child: GestureDetector(onTap: () => _showPros([p]), child: _PhotoPin(photo: p['photo_path'] as String?))));
      } else {
        groups.putIfAbsent((p['governorate_id'] as int?) ?? 0, () => []).add(p);
      }
    }
    for (final list in groups.values) {
      final f = list.first;
      out.add(Marker(
        point: LatLng((f['latitude'] as num).toDouble(), (f['longitude'] as num).toDouble()),
        width: 58,
        height: 58,
        child: GestureDetector(onTap: () => _showPros(list), child: _ClusterPin(count: list.length)),
      ));
    }
    if (_me != null) out.add(Marker(point: _me!, width: 26, height: 26, child: const _MePin()));
    return out;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('map'))),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _locate,
          icon: const Icon(Icons.my_location),
          label: Text(tr('my_position')),
        ),
        body: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: const MapOptions(initialCenter: tunisiaCenter, initialZoom: 6.3),
            children: [
              TileLayer(urlTemplate: 'https://{s}.basemaps.cartocdn.com/light_all/{z}/{x}/{y}@2x.png', subdomains: const ['a', 'b', 'c', 'd'], userAgentPackageName: 'tn.ici.ici_tunisie', maxZoom: 20),
              MarkerLayer(markers: _markers()),
            ],
          ),
          Positioned(
            left: 8,
            bottom: 4,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              color: Colors.white70,
              child: Text(tr('osm_credit'), style: const TextStyle(fontSize: 10)),
            ),
          ),
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 6)]),
              child: Wrap(spacing: 6, runSpacing: 0, crossAxisAlignment: WrapCrossAlignment.center, children: [
                const Icon(Icons.near_me_outlined, size: 18, color: AppColors.primary),
                for (final km in [5.0, 10.0, 25.0, 50.0])
                  ChoiceChip(label: Text('${km.toInt()} ${tr('km')}'), selected: _f.maxKm == km, onSelected: (v) => _setKm(v ? km : null)),
              ]),
            ),
          ),
          if (_loading) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator()),
          if (_failed)
            Center(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(tr('error_generic')),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _load, child: Text(tr('retry'))),
                ]),
              ),
            ),
        ]),
      );
}

class _PhotoPin extends StatelessWidget {
  final String? photo;
  const _PhotoPin({required this.photo});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          border: Border.all(color: AppColors.primary, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
        ),
        child: ClipOval(
          child: photo == null
              ? const Icon(Icons.person, color: AppColors.primary)
              : Image.network(publicPhotoUrl(photo!), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.person, color: AppColors.primary)),
        ),
      );
}

class _ClusterPin extends StatelessWidget {
  final int count;
  const _ClusterPin({required this.count});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.primary,
          border: Border.all(color: AppColors.primary, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
        ),
        alignment: Alignment.center,
        child: Text('$count', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18)),
      );
}

class _MePin extends StatelessWidget {
  const _MePin();
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF2563EB),
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
        ),
      );
}
