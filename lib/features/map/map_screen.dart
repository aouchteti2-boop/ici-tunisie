import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../core/category_visual.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../catalog/catalog_repo.dart';
import '../geo/geo_repo.dart';
import '../pro/pro_extras.dart';
import '../search/search_repo.dart';
import '../search/search_screens.dart';
import 'user_location.dart';

/// Fond de carte gratuit (CARTO Voyager, données OpenStreetMap).
/// Depuis septembre 2026, CARTO exige une clé gratuite (secret GitHub CARTO_KEY ; gratuit jusqu'à
/// 1 million de tuiles par mois pour une application commerciale). Peut aussi être remplacé sans toucher
/// au code par une autre adresse complète (secret GitHub MAP_TILES_URL).
const String _cartoKey = String.fromEnvironment('CARTO_KEY');
const String _customTiles = String.fromEnvironment('MAP_TILES_URL');
const String freeMapTiles = _customTiles != ''
    ? _customTiles
    : 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}@2x.png?key=$_cartoKey';

/// C15 — Carte des professionnels (écran plein, depuis les résultats).
class MapScreen extends StatelessWidget {
  final SearchFilters filters;
  const MapScreen({super.key, required this.filters});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('map'))),
        body: ExploreView(initial: filters),
      );
}

/// Écran « Explorer » : carte + services + liste des professionnels (ouvert depuis une catégorie de l'accueil).
class ExploreScreen extends StatelessWidget {
  final SearchFilters filters;
  final String title;
  const ExploreScreen({super.key, required this.filters, this.title = ''});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(title.isEmpty ? tr('explore') : title)),
        body: ExploreView(initial: filters),
      );
}

/// Carte (gratuite) avec les professionnels, une barre de services en haut et une liste qui monte en bas,
/// comme dans les applications de mobilité.
class ExploreView extends StatefulWidget {
  final SearchFilters initial;
  const ExploreView({super.key, required this.initial});
  @override
  State<ExploreView> createState() => _ExploreViewState();
}

class _ExploreViewState extends State<ExploreView> {
  late SearchFilters _f = widget.initial.copy();
  final MapController _map = MapController();
  List<DbRow> _pros = [];
  List<DbRow> _cats = [];
  List<DbRow> _subs = [];
  LatLng? _me;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (_f.lat != null && _f.lng != null) _me = LatLng(_f.lat!, _f.lng!);
    _loadChips();
    _load();
  }

  Future<void> _loadChips() async {
    try {
      final cats = await CatalogRepo.categories();
      final cid = _f.categoryId;
      final subs = cid == null ? <DbRow>[] : await CatalogRepo.subcategories(cid);
      if (mounted) setState(() { _cats = cats; _subs = subs; });
    } catch (_) {}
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
      // un peu plus haut que le centre : la liste du bas cache une partie de la carte
      _map.move(LatLng((minLat + maxLat) / 2 - (maxLat - minLat) * 0.35, (minLng + maxLng) / 2), zoom);
    } catch (_) {}
  }

  Future<void> _locate() async {
    final p = await getUserLocation(context);
    if (p == null || !mounted) return;
    setState(() { _me = p; _f.lat = p.latitude; _f.lng = p.longitude; });
    await _load();
  }

  Future<void> _pickCategory(String? id) async {
    tapFeedback();
    setState(() { _f.categoryId = id; _f.subcategoryId = null; _subs = []; });
    _loadChips();
    await _load();
  }

  Future<void> _pickSub(String? id) async {
    tapFeedback();
    setState(() => _f.subcategoryId = id);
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
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            if (list.length > 1 && i == 0) return Text(tr('pros_in_area'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16));
            return ProCard(pro: list[list.length > 1 ? i - 1 : i], categoryId: _f.categoryId);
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

  Widget _chip({required Widget leading, required String label, required bool selected, required VoidCallback onTap}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Pressable(
          child: Material(
            color: selected ? AppColors.primary : Colors.white,
            elevation: 3,
            shadowColor: Colors.black26,
            borderRadius: BorderRadius.circular(30),
            child: InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 6),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  leading,
                  const SizedBox(width: 8),
                  Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.text)),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _chipsBar() {
    final cid = _f.categoryId;
    final children = <Widget>[];
    if (cid == null) {
      Future<void> setKind(String? k) async {
        tapFeedback();
        setState(() => _f.kind = _f.kind == k ? null : k);
        await _load();
      }

      children.add(_chip(leading: const Text('🛠️', style: TextStyle(fontSize: 20)), label: tr('services_word'), selected: _f.kind == 'service', onTap: () => setKind('service')));
      children.add(_chip(leading: const Text('🏪', style: TextStyle(fontSize: 20)), label: tr('commerces_word'), selected: _f.kind == 'commerce', onTap: () => setKind('commerce')));
      for (final c in _cats.where((c) => _f.kind == null || (c['kind'] ?? 'service') == _f.kind)) {
        children.add(_chip(leading: CategoryVisual(category: c, size: 30, radius: 15), label: nameOf(c), selected: false, onTap: () => _pickCategory(c['id'] as String)));
      }
    } else {
      final cat = _cats.where((c) => c['id'] == cid).toList();
      children.add(_chip(
        leading: const CircleAvatar(radius: 15, backgroundColor: AppColors.surface, child: Icon(Icons.close_rounded, size: 18, color: AppColors.text)),
        label: tr('all_services'),
        selected: false,
        onTap: () => _pickCategory(null),
      ));
      if (cat.isNotEmpty) {
        children.add(_chip(leading: CategoryVisual(category: cat.first, size: 30, radius: 15), label: nameOf(cat.first), selected: _f.subcategoryId == null, onTap: () => _pickSub(null)));
      }
      for (final s in _subs) {
        children.add(_chip(
          leading: const SizedBox(width: 4),
          label: nameOf(s),
          selected: _f.subcategoryId == s['id'],
          onTap: () => _pickSub(_f.subcategoryId == s['id'] ? null : s['id'] as String),
        ));
      }
    }
    return SizedBox(
      height: 58,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), children: children),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        FlutterMap(
          mapController: _map,
          options: const MapOptions(initialCenter: tunisiaCenter, initialZoom: 6.3),
          children: [
            TileLayer(urlTemplate: freeMapTiles, subdomains: const ['a', 'b', 'c', 'd'], userAgentPackageName: 'tn.houmti.app', maxNativeZoom: 18, maxZoom: 20),
            MarkerLayer(markers: _markers()),
          ],
        ),
        Positioned(top: 0, left: 0, right: 0, child: _chipsBar()),
        if (_loading) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 3)),
        DraggableScrollableSheet(
          initialChildSize: 0.38,
          minChildSize: 0.16,
          maxChildSize: 0.92,
          snap: true,
          snapSizes: const [0.38],
          builder: (context, scroll) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 20, offset: Offset(0, -4))],
            ),
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
              children: [
                Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: const Color(0xFFD4D4D4), borderRadius: BorderRadius.circular(3)))),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                    child: Text(
                      _loading ? tr('loading') : (_pros.isEmpty ? tr('no_pros') : '${_pros.length} ${tr('pros_available')}'),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                    ),
                  ),
                  Pressable(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12), minimumSize: const Size(0, 38)),
                      onPressed: _locate,
                      icon: Icon(_me == null ? Icons.my_location_rounded : Icons.near_me_rounded, size: 18),
                      label: Text(tr('near_me'), style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                ]),
                if (_me != null) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, children: [
                    for (final km in [5.0, 10.0, 25.0, 50.0])
                      ChoiceChip(
                        label: Text('${km.toInt()} ${tr('km')}'),
                        selected: _f.maxKm == km,
                        onSelected: (v) async {
                          setState(() => _f.maxKm = v ? km : null);
                          await _load();
                        },
                      ),
                  ]),
                ],
                const SizedBox(height: 12),
                if (_failed)
                  Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
                else if (!_loading && _pros.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Column(children: [
                      const Text('🔍', style: TextStyle(fontSize: 44)),
                      const SizedBox(height: 8),
                      Text(tr('no_pros_hint'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
                    ]),
                  )
                else
                  for (final (i, p) in _pros.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: FadeSlideIn(delayMs: (i * 50).clamp(0, 400), child: ProCard(pro: p, categoryId: _f.categoryId)),
                    ),
                const SizedBox(height: 4),
                Text(tr('osm_credit'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
              ],
            ),
          ),
        ),
      ]);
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
              : Image.network(publicPhotoUrl(photo!), fit: BoxFit.cover, errorBuilder: (context, error, stack) => const Icon(Icons.person, color: AppColors.primary)),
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
          border: Border.all(color: Colors.white, width: 3),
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
