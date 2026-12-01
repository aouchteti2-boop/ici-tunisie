import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart' hide Path;
import '../../core/category_visual.dart';
import '../../core/contact.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../catalog/catalog_repo.dart';
import '../commerce/cart_screen.dart' show openFlashOffer;
import '../../core/config.dart' show supabase;
import '../geo/geo_repo.dart';
import '../geo/location_controller.dart';
import '../pro/pro_extras.dart';
import '../search/pro_profile_screen.dart';
import '../search/search_repo.dart';
import '../search/search_screens.dart';
import 'base_map.dart';
import 'user_location.dart';
import '../../core/glass.dart';

export 'base_map.dart' show BaseMapLayer, MapCredit, freeMapTiles;

/// Rayon d'une « 7ouma » (quartier) autour du client, en km.
const double houmaKm = 3;

/// C15 — Carte des commerces et des pros (écran plein, depuis les résultats).
class MapScreen extends StatelessWidget {
  final SearchFilters filters;
  const MapScreen({super.key, required this.filters});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('map'))),
        body: ExploreView(initial: filters),
      );
}

/// Écran « Explorer » : la carte de la 7ouma (ouvert depuis l'accueil ou une catégorie).
class ExploreScreen extends StatelessWidget {
  final SearchFilters filters;
  final String title;
  const ExploreScreen({super.key, required this.filters, this.title = ''});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(title.isEmpty ? tr('explore') : title)),
        body: ExploreView(initial: filters),
      );
}

/// La carte de la 7ouma : les commerces (pins rouges) et les pros (pins blancs) autour du client,
/// regroupés quand ils sont proches, avec un carrousel de fiches en bas relié à la carte.
class ExploreView extends StatefulWidget {
  final SearchFilters initial;
  const ExploreView({super.key, required this.initial});
  @override
  State<ExploreView> createState() => _ExploreViewState();
}

class _ExploreViewState extends State<ExploreView> {
  late SearchFilters _f = widget.initial.copy();
  final MapController _map = MapController();
  final PageController _pages = PageController(viewportFraction: 0.88);
  List<DbRow> _pros = [];
  List<DbRow> _all = [];
  bool _offersOnly = false;
  List<DbRow> _cats = [];
  List<DbRow> _subs = [];
  LatLng? _me;
  LatLng? _zoneCenter;
  bool _loading = true;
  bool _failed = false;
  double _zoom = 6.3;
  int _selected = 0;
  bool _mapReady = false;

  @override
  void initState() {
    super.initState();
    if (_f.lat != null && _f.lng != null) _me = LatLng(_f.lat!, _f.lng!);
    _loadChips();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  /// Au démarrage : si la localisation est déjà autorisée, on ouvre directement sur la 7ouma du client.
  Future<void> _start() async {
    // Zone choisie par le client : on montre CETTE 7ouma (pas l'endroit où se trouve le téléphone)
    if (_me == null && _f.governorateId != null) {
      _zoneCenter = await LocationController.i.center();
      if (_zoneCenter != null) {
        _f.lat = _zoneCenter!.latitude;
        _f.lng = _zoneCenter!.longitude;
      }
    } else if (_me == null) {
      try {
        final perm = await Geolocator.checkPermission();
        final on = await Geolocator.isLocationServiceEnabled();
        if (on && (perm == LocationPermission.always || perm == LocationPermission.whileInUse)) {
          final last = await Geolocator.getLastKnownPosition();
          final pos = last ??
              await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 8)));
          _setMe(LatLng(pos.latitude, pos.longitude));
        }
      } catch (_) {}
    } else {
      _f.maxKm ??= houmaKm;
    }
    await _load(recenter: true);
  }

  void _setMe(LatLng p) {
    _me = p;
    _f.lat = p.latitude;
    _f.lng = p.longitude;
    _f.maxKm = houmaKm;
  }

  Future<void> _loadChips() async {
    try {
      final cats = await CatalogRepo.categories();
      // Les commerces d'abord
      cats.sort((a, b) => ((a['kind'] == 'commerce') ? 0 : 1).compareTo((b['kind'] == 'commerce') ? 0 : 1));
      final cid = _f.categoryId;
      final subs = cid == null ? <DbRow>[] : await CatalogRepo.subcategories(cid);
      if (mounted) setState(() { _cats = cats; _subs = subs; });
    } catch (_) {}
  }

  Future<void> _load({bool recenter = false}) async {
    setState(() { _loading = true; _failed = false; });
    try {
      final data = await SearchRepo.search(_f, limit: 50);
      // Radar : les ventes flash en cours autour de la position (une par boutique)
      final flash = <String, DbRow>{};
      final lat = _f.lat ?? _me?.latitude, lng = _f.lng ?? _me?.longitude;
      if (lat != null && lng != null) {
        try {
          final fl = await supabase.rpc('flash_offers_near', params: {
            'p_lat': lat,
            'p_lng': lng,
            'p_limit': 80,
            'p_governorate': _f.governorateId,
            'p_delegation': _f.delegationId,
          }) as List;
          for (final r in fl) {
            final m = Map<String, dynamic>.from(r as Map);
            flash.putIfAbsent('${m['owner_id']}', () => m);
          }
        } catch (_) {}
      }
      final rows = <DbRow>[
        for (final p in data) <String, dynamic>{...p, if (flash['${p['user_id']}'] != null) '_flash': flash['${p['user_id']}']}
      ];
      if (!mounted) return;
      setState(() { _all = rows; _pros = _filtered(rows); _loading = false; _selected = 0; });
      if (_pages.hasClients) _pages.jumpToPage(0);
      if (recenter) WidgetsBinding.instance.addPostFrameCallback((_) => _recenter());
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; });
    }
  }

  static bool hasOffer(DbRow p) => ((p['promo_count'] as num?) ?? 0) > 0 || p['_flash'] != null;

  List<DbRow> _filtered(List<DbRow> rows) => _offersOnly ? rows.where(hasOffer).toList() : rows;

  void _toggleOffers() {
    tapFeedback();
    setState(() {
      _offersOnly = !_offersOnly;
      _pros = _filtered(_all);
      _selected = 0;
    });
    if (_pages.hasClients) _pages.jumpToPage(0);
  }

  LatLng? _pointOf(DbRow p) =>
      p['latitude'] == null ? null : LatLng((p['latitude'] as num).toDouble(), (p['longitude'] as num).toDouble());

  void _move(LatLng p, double zoom) {
    if (!_mapReady) return;
    try {
      _map.move(p, zoom);
      setState(() => _zoom = zoom);
    } catch (_) {}
  }

  /// La 7ouma du client si on la connaît, sinon tous les résultats.
  void _recenter() {
    if (_me != null) {
      _move(_me!, 15);
      return;
    }
    final pts = [for (final p in _pros) if (_pointOf(p) != null) _pointOf(p)!];
    if (pts.isEmpty) {
      if (_zoneCenter != null) _move(_zoneCenter!, 12);
      return;
    }
    var minLat = pts.first.latitude, maxLat = minLat, minLng = pts.first.longitude, maxLng = minLng;
    for (final p in pts) {
      minLat = math.min(minLat, p.latitude);
      maxLat = math.max(maxLat, p.latitude);
      minLng = math.min(minLng, p.longitude);
      maxLng = math.max(maxLng, p.longitude);
    }
    final span = math.max(maxLat - minLat, maxLng - minLng);
    final zoom = pts.length == 1 || span < 0.02 ? 15.0 : (span < 0.1 ? 13.0 : (span < 0.5 ? 10.0 : (span < 1.5 ? 9.0 : (span < 4 ? 7.0 : 6.0))));
    _move(LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2), zoom);
  }

  /// Bouton « Ma 7ouma » : demande la position et montre le quartier.
  Future<void> _goHouma() async {
    tapFeedback();
    final p = await getUserLocation(context);
    if (p == null || !mounted) return;
    // « Ma 7ouma » = autour du téléphone : on enlève le filtre de zone pour ne rien cacher
    setState(() {
      _f.governorateId = null;
      _f.delegationId = null;
      _zoneCenter = null;
      _setMe(p);
    });
    _move(p, 15);
    await _load();
  }

  Future<void> _widen() async {
    tapFeedback();
    setState(() => _f.maxKm = null);
    await _load(recenter: _me == null);
    if (_me != null) _move(_me!, 12);
  }

  Future<void> _pickCategory(String? id) async {
    tapFeedback();
    setState(() { _f.categoryId = id; _f.subcategoryId = null; _subs = []; });
    _loadChips();
    await _load(recenter: _me == null);
  }

  Future<void> _pickSub(String? id) async {
    tapFeedback();
    setState(() => _f.subcategoryId = id);
    await _load(recenter: _me == null);
  }

  Future<void> _setKind(String? k) async {
    tapFeedback();
    setState(() => _f.kind = _f.kind == k ? null : k);
    await _load(recenter: _me == null);
  }

  void _select(DbRow p) {
    final i = _pros.indexOf(p);
    if (i < 0) return;
    tapFeedback();
    setState(() => _selected = i);
    if (_pages.hasClients) _pages.animateToPage(i, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  void _onPage(int i) {
    setState(() => _selected = i);
    final pt = _pointOf(_pros[i]);
    if (pt != null) _move(pt, math.max(_zoom, _pros[i]['is_exact'] == true ? 15.0 : 12.0));
  }

  void _showList(List<DbRow> list) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.75),
        child: ListView.separated(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          itemCount: list.length + 1,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (_, i) {
            if (i == 0) return Text('${list.length} ${tr('pros_available')}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18));
            return ProCard(pro: list[i - 1], categoryId: _f.categoryId);
          },
        ),
      ),
    );
  }

  /// Regroupe les pins proches à l'écran (cellules de ~64 px selon le zoom).
  List<Marker> _markers() {
    final cellDeg = 64 * 360 / (256 * math.pow(2, _zoom));
    final cells = <String, List<DbRow>>{};
    for (final p in _pros) {
      final pt = _pointOf(p);
      if (pt == null) continue;
      final key = '${(pt.latitude / cellDeg).floor()}:${(pt.longitude / cellDeg).floor()}';
      cells.putIfAbsent(key, () => []).add(p);
    }
    final selectedPro = _pros.isEmpty || _selected >= _pros.length ? null : _pros[_selected];
    final out = <Marker>[];
    for (final list in cells.values) {
      if (list.length == 1) {
        final p = list.first;
        final sel = identical(p, selectedPro);
        out.add(Marker(
          point: _pointOf(p)!,
          width: sel ? 60 : 48,
          height: sel ? 72 : 58,
          alignment: Alignment.topCenter,
          child: GestureDetector(onTap: () => _select(p), child: _BizPin(pro: p, selected: sel)),
        ));
      } else {
        var lat = 0.0, lng = 0.0;
        for (final p in list) {
          lat += _pointOf(p)!.latitude;
          lng += _pointOf(p)!.longitude;
        }
        final center = LatLng(lat / list.length, lng / list.length);
        final shops = list.where((p) => p['account_kind'] == 'commerce').length;
        out.add(Marker(
          point: center,
          width: 56,
          height: 56,
          child: GestureDetector(
            onTap: () {
              tapFeedback();
              if (_zoom >= 16) {
                _showList(list);
              } else {
                _move(center, math.min(_zoom + 2, 17));
              }
            },
            child: _ClusterPin(count: list.length, shops: shops),
          ),
        ));
      }
    }
    if (_me != null) out.add(Marker(point: _me!, width: 34, height: 34, child: const _MePin()));
    return out;
  }

  /// Puce façon Google Maps : pilule blanche avec ombre douce, petite icône colorée + libellé.
  Widget _chip({required Widget leading, required String label, required bool selected, required VoidCallback onTap}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: selected ? const Color(0xFFE8F0FE) : AppColors.card,
          elevation: 2,
          shadowColor: Colors.black38,
          shape: StadiumBorder(side: BorderSide(color: selected ? const Color(0xFF1A73E8) : Colors.transparent)),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Container(
              height: 36,
              padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 14, 0),
              alignment: Alignment.center,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                IconTheme(data: const IconThemeData(size: 18), child: leading),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: selected ? const Color(0xFF1A73E8) : AppColors.text)),
              ]),
            ),
          ),
        ),
      );

  /// Icône Google Maps pour une catégorie (sinon boutique / outils)
  static const Map<String, (IconData, Color)> _gIcons = {
    'restaurants': (Icons.restaurant, Color(0xFFF29900)),
    'cafes': (Icons.local_cafe, Color(0xFFF29900)),
    'patisseries': (Icons.cake, Color(0xFFF29900)),
    'boulangeries': (Icons.bakery_dining, Color(0xFFF29900)),
    'fruits-legumes': (Icons.eco, Color(0xFF1E8E3E)),
    'epiceries': (Icons.local_grocery_store, Color(0xFF1A73E8)),
    'supermarches': (Icons.shopping_cart, Color(0xFF1A73E8)),
    'boucheries': (Icons.set_meal, Color(0xFFF29900)),
    'poissonneries': (Icons.set_meal, Color(0xFF1A73E8)),
    'pharmacies': (Icons.local_pharmacy, Color(0xFFD93025)),
    'lavage-auto': (Icons.local_car_wash, Color(0xFF1A73E8)),
    'coiffure': (Icons.content_cut, Color(0xFF9334E6)),
    'beaute-bien-etre': (Icons.spa, Color(0xFF9334E6)),
    'vetements': (Icons.checkroom, Color(0xFF1A73E8)),
    'telephonie': (Icons.smartphone, Color(0xFF1A73E8)),
    'quincaillerie': (Icons.hardware, Color(0xFF5F6368)),
    'librairies': (Icons.menu_book, Color(0xFF1A73E8)),
    'fleuristes': (Icons.local_florist, Color(0xFFD93025)),
    'plomberie': (Icons.plumbing, Color(0xFF1A73E8)),
    'electricite': (Icons.electrical_services, Color(0xFFF29900)),
    'climatisation-chauffage': (Icons.ac_unit, Color(0xFF1A73E8)),
    'menage-nettoyage': (Icons.cleaning_services, Color(0xFF1E8E3E)),
    'reparation-bricolage': (Icons.handyman, Color(0xFF5F6368)),
    'peinture-decoration': (Icons.format_paint, Color(0xFF9334E6)),
    'menuiserie': (Icons.carpenter, Color(0xFF8D6E63)),
    'serrurerie': (Icons.key, Color(0xFF5F6368)),
    'jardinage': (Icons.yard, Color(0xFF1E8E3E)),
    'demenagement': (Icons.local_shipping, Color(0xFF5F6368)),
    'transport-livraison': (Icons.delivery_dining, Color(0xFF1A73E8)),
    'informatique': (Icons.computer, Color(0xFF1A73E8)),
    'electromenager': (Icons.kitchen, Color(0xFF5F6368)),
    'photo-evenements': (Icons.photo_camera, Color(0xFF9334E6)),
    'cours-formation': (Icons.school, Color(0xFF1A73E8)),
    'services-automobiles': (Icons.car_repair, Color(0xFF5F6368)),
    'travaux-renovation': (Icons.construction, Color(0xFFF29900)),
  };

  Widget _catIcon(DbRow c) {
    final g = _gIcons[c['slug']];
    if (g != null) return Icon(g.$1, color: g.$2);
    return Icon((c['kind'] ?? 'service') == 'commerce' ? Icons.storefront : Icons.handyman,
        color: const Color(0xFF5F6368));
  }

  Widget _chipsBar() {
    final cid = _f.categoryId;
    final children = <Widget>[
      _chip(leading: const Icon(Icons.local_fire_department, color: Color(0xFFD93025)), label: tr('radar_offers'), selected: _offersOnly, onTap: _toggleOffers),
    ];
    if (cid == null) {
      children.add(_chip(leading: const Icon(Icons.storefront, color: Color(0xFF1A73E8)), label: tr('commerces_word'), selected: _f.kind == 'commerce', onTap: () => _setKind('commerce')));
      children.add(_chip(leading: const Icon(Icons.handyman, color: Color(0xFF5F6368)), label: tr('services_word'), selected: _f.kind == 'service', onTap: () => _setKind('service')));
      for (final c in _cats.where((c) => _f.kind == null || (c['kind'] ?? 'service') == _f.kind)) {
        children.add(_chip(leading: _catIcon(c), label: nameOf(c), selected: false, onTap: () => _pickCategory(c['id'] as String)));
      }
    } else {
      final cat = _cats.where((c) => c['id'] == cid).toList();
      children.add(_chip(
        leading: Icon(Icons.close, color: AppColors.text),
        label: tr('all_services'),
        selected: false,
        onTap: () => _pickCategory(null),
      ));
      if (cat.isNotEmpty) {
        children.add(_chip(leading: _catIcon(cat.first), label: nameOf(cat.first), selected: _f.subcategoryId == null, onTap: () => _pickSub(null)));
      }
      for (final s in _subs) {
        children.add(_chip(
          leading: const SizedBox(width: 0),
          label: nameOf(s),
          selected: _f.subcategoryId == s['id'],
          onTap: () => _pickSub(_f.subcategoryId == s['id'] ? null : s['id'] as String),
        ));
      }
    }
    return SizedBox(
      height: 56,
      child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(12, 10, 12, 8), children: children),
    );
  }

  Widget _roundButton({required IconData icon, required String tooltip, required VoidCallback onTap, bool hot = false, String? label}) => Pressable(
        child: Material(
          color: hot ? AppColors.primary : AppColors.card,
          elevation: 5,
          shadowColor: Colors.black38,
          shape: label == null ? const CircleBorder() : const StadiumBorder(),
          child: InkWell(
            customBorder: label == null ? const CircleBorder() : const StadiumBorder(),
            onTap: onTap,
            child: Tooltip(
              message: tooltip,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: label == null ? 12 : 16, vertical: 12),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 22, color: hot ? AppColors.onPrimary : (icon == Icons.my_location_rounded ? const Color(0xFF1A73E8) : AppColors.text)),
                  if (label != null) ...[
                    const SizedBox(width: 8),
                    Text(label, style: TextStyle(fontWeight: FontWeight.w800, color: hot ? AppColors.onPrimary : AppColors.text)),
                  ],
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _bottom() {
    if (_failed) {
      return _InfoCard(emoji: '📡', text: tr('error_generic'), action: tr('retry'), onAction: () => _load());
    }
    if (_loading && _pros.isEmpty) {
      return const _InfoCard(emoji: '📍', text: '', loading: true);
    }
    if (_pros.isEmpty && _offersOnly && _all.isNotEmpty) {
      return _InfoCard(emoji: '🔥', text: tr('radar_no_offers'), action: tr('radar_all'), onAction: _toggleOffers);
    }
    if (_pros.isEmpty) {
      if (_f.maxKm != null && _me != null) {
        return _InfoCard(emoji: '🏘️', text: tr('houma_empty'), action: tr('houma_widen'), onAction: _widen);
      }
      return _InfoCard(emoji: '🔍', text: tr('no_pros_hint'));
    }
    return SizedBox(
      height: 148,
      child: PageView.builder(
        controller: _pages,
        itemCount: _pros.length,
        onPageChanged: _onPage,
        itemBuilder: (_, i) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: _MiniCard(pro: _pros[i], selected: i == _selected),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _me ?? tunisiaCenter,
            initialZoom: _me == null ? 6.3 : 15,
            maxZoom: 19,
            minZoom: 5,
            onMapReady: () {
              _mapReady = true;
              if (_me != null) _zoom = 15;
            },
            onPositionChanged: (camera, hasGesture) {
              // On recalcule les regroupements seulement quand le zoom change vraiment
              if ((camera.zoom - _zoom).abs() >= 0.5) {
                final z = camera.zoom;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && (z - _zoom).abs() >= 0.5) setState(() => _zoom = z);
                });
              }
            },
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: [
            const BaseMapLayer(),
            if (_me != null && _f.maxKm != null)
              CircleLayer(circles: [
                CircleMarker(
                  point: _me!,
                  radius: _f.maxKm! * 1000,
                  useRadiusInMeter: true,
                  color: AppColors.primary.withValues(alpha: 0.05),
                  borderColor: AppColors.primary.withValues(alpha: 0.35),
                  borderStrokeWidth: 1.5,
                ),
              ]),
            MarkerLayer(markers: _markers()),
          ],
        ),
        Positioned(top: 0, left: 0, right: 0, child: _chipsBar()),
        if (_loading) const Positioned(top: 0, left: 0, right: 0, child: LinearProgressIndicator(minHeight: 3)),
        PositionedDirectional(
          end: 12,
          top: 72,
          child: Column(children: [
            _roundButton(icon: Icons.my_location_rounded, tooltip: tr('my_houma'), onTap: _goHouma, hot: _me == null),
            const SizedBox(height: 10),
            _roundButton(icon: Icons.view_list_rounded, tooltip: tr('see_list'), onTap: () => _showList(_pros)),
          ]),
        ),
        if (_me != null && _f.maxKm != null && _pros.isNotEmpty)
          PositionedDirectional(
            start: 12,
            top: 72,
            child: _roundButton(icon: Icons.zoom_out_map_rounded, tooltip: tr('houma_widen'), label: tr('houma_widen'), onTap: _widen),
          ),
        const Positioned(left: 0, right: 0, bottom: 162, child: MapCredit()),
        Positioned(left: 0, right: 0, bottom: 12, child: _bottom()),
      ]);
}

/// Pin d'un commerce (rouge, avec l'émoji de son activité) ou d'un pro (blanc bordé de rouge, avec sa photo).
class _BizPin extends StatelessWidget {
  final DbRow pro;
  final bool selected;
  const _BizPin({required this.pro, required this.selected});

  @override
  Widget build(BuildContext context) {
    final commerce = pro['account_kind'] == 'commerce';
    final mainCat = pro['main_category'] is Map ? Map<String, dynamic>.from(pro['main_category'] as Map) : null;
    final emoji = mainCat == null ? (commerce ? '🏪' : '🛠️') : categoryLook(mainCat).$1;
    final photo = pro['photo_path'] as String?;
    final open = pro['open_now'] == true;
    final head = Container(
      width: selected ? 52 : 42,
      height: selected ? 52 : 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: commerce ? AppColors.primary : AppColors.card,
        border: Border.all(color: commerce ? Colors.white : AppColors.primary, width: 3),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      alignment: Alignment.center,
      child: !commerce && photo != null
          ? ClipOval(
              child: Image.network(publicPhotoUrl(photo), width: 40, height: 40, fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => Text(emoji, style: const TextStyle(fontSize: 18))),
            )
          : Text(emoji, style: TextStyle(fontSize: selected ? 24 : 19, height: 1)),
    );
    return AnimatedScale(
      scale: 1,
      duration: const Duration(milliseconds: 200),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Stack(clipBehavior: Clip.none, children: [
          head,
          if (_ExploreViewState.hasOffer(pro))
            Positioned(
              left: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(color: AppColors.accent, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                child: Text(pro['_flash'] != null ? '⚡' : '🔥', style: const TextStyle(fontSize: 10, height: 1)),
              ),
            ),
          if (commerce)
            Positioned(
              right: -1,
              top: -1,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(color: open ? AppColors.green : const Color(0xFF9CA3AF), shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
              ),
            ),
        ]),
        CustomPaint(size: const Size(14, 9), painter: _TailPainter(commerce ? AppColors.primary : AppColors.primary)),
      ]),
    );
  }
}

class _TailPainter extends CustomPainter {
  final Color color;
  _TailPainter(this.color);
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _TailPainter old) => old.color != color;
}

class _ClusterPin extends StatelessWidget {
  final int count;
  final int shops;
  const _ClusterPin({required this.count, required this.shops});
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.primary,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 3))],
        ),
        alignment: Alignment.center,
        child: Text('$count', style: TextStyle(color: AppColors.onPrimary, fontWeight: FontWeight.w900, fontSize: 18)),
      );
}

class _MePin extends StatelessWidget {
  const _MePin();
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(shape: BoxShape.circle, color: const Color(0xFF1C1C1E).withValues(alpha: 0.18)),
        alignment: Alignment.center,
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF1C1C1E),
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
          ),
        ),
      );
}

/// Fiche courte dans le carrousel du bas : photo, nom, activité, distance, ouvert / note, promo.
class _MiniCard extends StatelessWidget {
  final DbRow pro;
  final bool selected;
  const _MiniCard({required this.pro, required this.selected});

  @override
  Widget build(BuildContext context) {
    final commerce = pro['account_kind'] == 'commerce';
    final mainCat = pro['main_category'] is Map ? Map<String, dynamic>.from(pro['main_category'] as Map) : null;
    final img = (pro['cover_path'] as String?) ?? (pro['photo_path'] as String?);
    final dist = pro['distance_km'] as num?;
    final rated = ((pro['rating_count'] as num?) ?? 0) > 0;
    final promos = (pro['promo_count'] as num?) ?? 0;
    final flash = pro['_flash'] is Map ? Map<String, dynamic>.from(pro['_flash'] as Map) : null;
    final flashPrice = flash?['flash_price'] as num?;
    final fallback = mainCat == null
        ? Container(width: 104, height: 112, color: AppColors.soft, alignment: Alignment.center, child: Text(commerce ? '🏪' : '🛠️', style: const TextStyle(fontSize: 34)))
        : CategoryVisual(category: mainCat, size: 104, radius: 0);
    return AnimatedScale(
      scale: selected ? 1 : 0.96,
      duration: const Duration(milliseconds: 220),
      child: Pressable(
        scale: 0.98,
        child: Material(
          color: AppColors.card,
          elevation: selected ? 8 : 3,
          shadowColor: Colors.black38,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              tapFeedback();
              Navigator.push(context, MaterialPageRoute(builder: (_) => ProProfileScreen(proId: pro['user_id'] as String)));
            },
            child: Row(children: [
              SizedBox(
                width: 104,
                height: 148,
                child: img == null
                    ? fallback
                    : Image.network(publicPhotoUrl(img), fit: BoxFit.cover, errorBuilder: (context, error, stack) => fallback),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(color: commerce ? AppColors.primary : AppColors.surface, borderRadius: BorderRadius.circular(20)),
                        child: Text(commerce ? tr('kind_commerce') : tr('kind_pro'),
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: commerce ? AppColors.onPrimary : AppColors.text)),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(message: tr('verified'), child: const Icon(Icons.verified_rounded, size: 16, color: Color(0xFFE62117))),
                      if (promos > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(20)),
                          child: Text('🔥 ${tr('promo_word')}', style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: AppColors.goldDark)),
                        ),
                      ],
                    ]),
                    const SizedBox(height: 6),
                    Text((pro['business_name'] as String?) ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(
                      [if (mainCat != null) nameOf(mainCat), if (dist != null) '${dist.toStringAsFixed(dist < 10 ? 1 : 0)} ${tr('km')}'].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                    ),
                    if (flash != null)
                      InkWell(
                        onTap: () => openFlashOffer(context, flash),
                        child: Text(
                          '⚡ ${flash['product_title'] ?? flash['title'] ?? ''}${flashPrice == null ? '' : ' · ${flashPrice.toStringAsFixed(3)} ${tr('tnd')}'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5, color: AppColors.green),
                        ),
                      ),
                    if (flash != null || promos > 0)
                      Text('⚠️ ${tr('radar_unconfirmed')}',
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 10.5)),
                    const SizedBox(height: 4),
                    Row(children: [
                      if (commerce) OpenBadge(open: pro['open_now'] == true),
                      if (commerce && rated) const SizedBox(width: 8),
                      if (rated) ...[
                        const Icon(Icons.star_rounded, size: 16, color: AppColors.gold),
                        const SizedBox(width: 2),
                        Text('${pro['rating_avg']}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ],
                      const Spacer(),
                      Icon(Icons.chevron_right_rounded, size: 14, color: AppColors.textSecondary),
                    ]),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  final String emoji;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final bool loading;
  const _InfoCard({required this.emoji, required this.text, this.action, this.onAction, this.loading = false});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Material(
          color: AppColors.card,
          elevation: 4,
          shadowColor: Colors.black26,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: loading
                ? const SizedBox(height: 40, child: Center(child: CircularProgressIndicator()))
                : Row(children: [
                    Text(emoji, style: const TextStyle(fontSize: 30)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
                    if (action != null) ...[
                      const SizedBox(width: 8),
                      FilledButton(onPressed: onAction, child: Text(action!)),
                    ],
                  ]),
          ),
        ),
      );
}
