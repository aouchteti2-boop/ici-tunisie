// « Quartier + » : paniers, cadeau, Ramadan / Aïd, liste partagée, ouvert près de moi, alertes prix,
// happy hours, packs entre voisins, carnet de crédit (kridi), événements, contrats d'entretien,
// avant / après, prix fixes réservables, 9adhia, (carte des commandes : delivery_maps.dart).
import 'dart:async';
import '../../core/acting_shop.dart';
import 'dart:math' as math;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config.dart';
import '../../core/contact.dart';
import '../../core/glass.dart';
import '../../core/image_shrink.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../drivers/drivers.dart' show DeliveryRequestScreen;
import '../geo/location_controller.dart';
import '../map/user_location.dart';
import '../pro/price.dart' show fmtNum;
import '../pro/pro_errors.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl, pickAndUploadProPhoto, removeProPhotoQuietly;
import '../search/pro_profile_screen.dart';
import '../search/search_repo.dart';

String _m(num v) => '${fmtNum(v)} ${tr('tnd')}';
String _two(int n) => n.toString().padLeft(2, '0');
String _hm(dynamic t) {
  final s = '${t ?? ''}';
  return s.length >= 5 ? s.substring(0, 5) : s;
}

String _dateTime(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  return '${_two(d.day)}/${_two(d.month)} ${_two(d.hour)}:${_two(d.minute)}';
}

String _date(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  return '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

String get _me => myUidOrNull ?? '';

Future<List<Map<String, dynamic>>> _rows(String fn, [Map<String, dynamic>? params]) async {
  final r = await supabase.rpc(fn, params: params);
  return r is List ? r.map((e) => Map<String, dynamic>.from(e as Map)).toList() : <Map<String, dynamic>>[];
}

/// Lance une action serveur : message d'erreur clair si elle échoue. Renvoie true si ça a marché.
Future<bool> _act(BuildContext context, Future<dynamic> Function() f, {String? ok}) async {
  try {
    await f();
    if (ok != null && context.mounted) showMsg(context, ok);
    return true;
  } catch (e) {
    if (context.mounted) showMsg(context, proErrMsg(e), error: true);
    return false;
  }
}

Widget _box({required Widget child, VoidCallback? onTap, Color? color, EdgeInsets? margin}) => Container(
      margin: margin ?? const EdgeInsets.only(bottom: 10),
      child: Material(
        color: color ?? AppColors.card,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: child,
          ),
        ),
      ),
    );

Widget _thumb(String? path, {double size = 64, IconData icon = Icons.inventory_2_outlined}) => ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: size,
        height: size,
        child: path == null
            ? ColoredBox(color: AppColors.soft, child: Icon(icon, color: AppColors.textSecondary))
            : Image.network(publicPhotoUrl(path),
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    ColoredBox(color: AppColors.soft, child: Icon(icon, color: AppColors.textSecondary))),
      ),
    );

Widget _pill(String text, {bool red = false, IconData? icon}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: red ? AppColors.softRed : AppColors.surface,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[
          Icon(icon, size: 13, color: red ? AppColors.red : AppColors.textSecondary),
          const SizedBox(width: 4),
        ],
        Text(text,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: red ? AppColors.red : AppColors.text)),
      ]),
    );

Widget _loadingOr<T>(AsyncSnapshot<T> snap, Widget Function(T data) build, {Future<void> Function()? retry}) {
  if (snap.hasError) {
    return Center(child: TextButton(onPressed: retry, child: Text(tr('retry'))));
  }
  if (!snap.hasData) return const Center(child: CircularProgressIndicator());
  return build(snap.data as T);
}

void _openShop(BuildContext context, String? id) {
  if (id == null) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => ProProfileScreen(proId: id)));
}

/// Choisir un commerce (pour envoyer une liste ou proposer un pack).
Future<DbRow?> pickShop(BuildContext context, {String? exclude}) => showModalBottomSheet<DbRow>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _ShopPicker(exclude: exclude),
    );

class _ShopPicker extends StatefulWidget {
  final String? exclude;
  const _ShopPicker({this.exclude});
  @override
  State<_ShopPicker> createState() => _ShopPickerState();
}

class _ShopPickerState extends State<_ShopPicker> {
  final _q = TextEditingController();
  List<DbRow> _list = const [];
  bool _busy = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() => _busy = true);
    try {
      final f = SearchFilters()
        ..q = _q.text.trim()
        ..kind = 'commerce'
        ..governorateId = LocationController.i.governorateId;
      final l = await SearchRepo.search(f, limit: 30);
      if (mounted) setState(() => _list = l.where((p) => p['user_id'] != widget.exclude).toList());
    } catch (_) {
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _q,
                autofocus: true,
                decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('qp_pick_shop')),
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 350), _search);
                },
              ),
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(
              child: ListView(children: [
                for (final p in _list)
                  ListTile(
                    leading: _thumb(p['photo_path'] as String?, size: 42, icon: Icons.storefront_outlined),
                    title: Text('${p['business_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${p['category_name'] ?? p['address_text'] ?? ''}', maxLines: 1),
                    onTap: () => Navigator.pop(context, p),
                  ),
              ]),
            ),
          ]),
        ),
      );
}

// ════════════════════════════════════════════════════════════════════
// Accueil client : saison + raccourcis « Quartier + »
// ════════════════════════════════════════════════════════════════════

class QuartierPlusHome extends StatelessWidget {
  const QuartierPlusHome({super.key});

  Widget _tile(BuildContext context, IconData icon, String label, Widget Function() page, {bool red = false}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 10),
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
            child: Container(
              width: 96,
              padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: red ? AppColors.red : AppColors.accent,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon, color: red ? Colors.white : AppColors.onAccent, size: 22),
                ),
                const SizedBox(height: 8),
                Text(label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, height: 1.15)),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const SeasonBanner(),
        const SizedBox(height: 22),
        Text(tr('qp_title'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 2),
        Text(tr('qp_sub'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        const SizedBox(height: 10),
        SizedBox(
          height: 108,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            _tile(context, Icons.shopping_basket_rounded, tr('qp_baskets'),
                () => ZoneProductsScreen(kind: 'basket', title: tr('qp_baskets'))),
            _tile(context, Icons.near_me_rounded, tr('qp_open_now'), () => const OpenNowScreen(), red: true),
            _tile(context, Icons.checklist_rounded, tr('qp_lists'), () => const ShoppingListsScreen()),
            _tile(context, Icons.two_wheeler_rounded, tr('qp_errand'), () => const DeliveryRequestScreen(errand: true)),
            _tile(context, Icons.event_rounded, tr('qp_events'), () => const EventsScreen()),
            _tile(context, Icons.handshake_rounded, tr('qp_bundles'),
                () => ZoneProductsScreen(kind: 'bundle', title: tr('qp_bundles'))),
            _tile(context, Icons.menu_book_rounded, tr('qp_kridi'), () => const MyCreditsScreen()),
            _tile(context, Icons.build_circle_rounded, tr('qp_maintenance'), () => const MaintenanceScreen()),
            _tile(context, Icons.notifications_active_rounded, tr('qp_price_alerts'), () => const MyPriceAlertsScreen()),
          ]),
        ),
      ]);
}

// ───── Mode Ramadan / Aïd ─────

/// Coucher du soleil (algorithme NOAA simplifié, précision ± 2 min), en UTC.
DateTime? sunsetUtc(DateTime day, double lat, double lng) {
  double rad(double d) => d * math.pi / 180;
  double deg(double r) => r * 180 / math.pi;
  double norm(double v, double m) => ((v % m) + m) % m;
  final n = day.difference(DateTime(day.year, 1, 1)).inDays + 1;
  final lngHour = lng / 15;
  final t = n + ((18 - lngHour) / 24);
  final mAnom = 0.9856 * t - 3.289;
  final l = norm(mAnom + 1.916 * math.sin(rad(mAnom)) + 0.020 * math.sin(rad(2 * mAnom)) + 282.634, 360);
  var ra = norm(deg(math.atan(0.91764 * math.tan(rad(l)))), 360);
  ra = (ra + ((l / 90).floor() * 90 - (ra / 90).floor() * 90)) / 15;
  final sinDec = 0.39782 * math.sin(rad(l));
  final cosDec = math.cos(math.asin(sinDec));
  final cosH = (math.cos(rad(90.833)) - sinDec * math.sin(rad(lat))) / (cosDec * math.cos(rad(lat)));
  if (cosH > 1 || cosH < -1) return null;
  final h = deg(math.acos(cosH)) / 15;
  final tLocal = h + ra - 0.06571 * t - 6.622;
  final ut = norm(tLocal - lngHour, 24);
  return DateTime.utc(day.year, day.month, day.day).add(Duration(seconds: (ut * 3600).round()));
}

class SeasonBanner extends StatefulWidget {
  const SeasonBanner({super.key});
  @override
  State<SeasonBanner> createState() => _SeasonBannerState();
}

class _SeasonBannerState extends State<SeasonBanner> {
  String _mode = 'off';
  LatLng _pos = const LatLng(36.8065, 10.1815);
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted && _mode == 'ramadan') setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('season_mode');
      final c = await LocationController.i.center();
      if (!mounted) return;
      setState(() {
        _mode = (r is Map ? r['mode'] as String? : null) ?? 'off';
        if (c != null) _pos = c;
      });
    } catch (_) {}
  }

  DateTime? _iftar() {
    final now = DateTime.now();
    for (var i = 0; i < 2; i++) {
      final d = DateTime(now.year, now.month, now.day).add(Duration(days: i));
      final s = sunsetUtc(d, _pos.latitude, _pos.longitude);
      if (s == null) return null;
      final maghrib = s.toLocal().add(const Duration(minutes: 3));
      if (maghrib.isAfter(now)) return maghrib;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_mode != 'ramadan' && _mode != 'aid') return const SizedBox.shrink();
    final ramadan = _mode == 'ramadan';
    final iftar = ramadan ? _iftar() : null;
    String? left;
    if (iftar != null) {
      final m = iftar.difference(DateTime.now()).inMinutes;
      left = m >= 60 ? '${m ~/ 60} h ${_two(m % 60)}' : '$m min';
    }
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF1C1C1E), Color(0xFF3A1A18)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(ramadan ? '🌙' : '🎉', style: const TextStyle(fontSize: 30)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(ramadan ? 'season_ramadan' : 'season_aid'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 19)),
                Text(tr(ramadan ? 'season_ramadan_sub' : 'season_aid_sub'),
                    style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
              ]),
            ),
          ]),
          if (iftar != null) ...[
            const SizedBox(height: 14),
            Row(children: [
              const Icon(Icons.nights_stay_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text('${tr('season_iftar_in')} $left',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
              const Spacer(),
              Text('${_two(iftar.hour)}:${_two(iftar.minute)}',
                  style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 2),
            Text(tr('season_iftar_note'), style: const TextStyle(color: Colors.white54, fontSize: 10.5)),
          ],
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black),
                onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => ZoneProductsScreen(
                            kind: ramadan ? 'ramadan' : 'aid',
                            title: tr(ramadan ? 'season_ramadan_products' : 'season_aid_products')))),
                icon: const Icon(Icons.shopping_bag_rounded, size: 18),
                label: Text(tr(ramadan ? 'season_ramadan_products' : 'season_aid_products'),
                    style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ───── Produits de la zone : paniers / packs / Ramadan / Aïd ─────

class ZoneProductsScreen extends StatefulWidget {
  final String kind;
  final String title;
  const ZoneProductsScreen({super.key, required this.kind, required this.title});
  @override
  State<ZoneProductsScreen> createState() => _ZoneProductsScreenState();
}

class _ZoneProductsScreenState extends State<ZoneProductsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();

  Future<List<Map<String, dynamic>>> _load() => _rows('zone_products', {
        'p_kind': widget.kind,
        'p_governorate': LocationController.i.governorateId,
        'p_delegation': LocationController.i.delegationId,
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(widget.title)),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) => _loadingOr(snap, (list) {
            if (list.isEmpty) {
              return EmptyState(icon: Icons.shopping_basket_outlined, message: tr('qp_zone_empty_${widget.kind}'));
            }
            return RefreshIndicator(
              onRefresh: () async => setState(() => _f = _load()),
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                if (widget.kind == 'basket')
                  Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(tr('qp_baskets_hint'), style: TextStyle(color: AppColors.textSecondary))),
                for (final p in list)
                  _box(
                    onTap: () => _openShop(context, p['commerce_id'] as String?),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _thumb(p['image_path'] as String?, size: 78),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${p['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                          const SizedBox(height: 2),
                          Text('🏪 ${p['shop'] ?? ''}${p['partner'] != null ? ' + ${p['partner']}' : ''}',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                          if (((p['basket_contents'] as String?) ?? '').isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text('🧺 ${p['basket_contents']}', maxLines: 3, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5)),
                          ],
                          const SizedBox(height: 8),
                          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            Text(_m((p['flash_price'] ?? p['price']) as num),
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                            if (p['flash_price'] != null)
                              Text(_m(p['price'] as num),
                                  style: TextStyle(
                                      color: AppColors.textSecondary,
                                      fontSize: 12,
                                      decoration: TextDecoration.lineThrough)),
                            if (p['partner'] != null) _pill(tr('qp_bundle_badge'), icon: Icons.handshake_outlined),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
              ]),
            );
          }, retry: () async => setState(() => _f = _load())),
        ),
      );
}

// ───── Ouvert près de moi ─────

class OpenNowScreen extends StatefulWidget {
  const OpenNowScreen({super.key});
  @override
  State<OpenNowScreen> createState() => _OpenNowScreenState();
}

class _OpenNowScreenState extends State<OpenNowScreen> {
  int _radius = 500;
  LatLng? _pos;
  List<Map<String, dynamic>>? _list;
  bool _gps = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate());
  }

  Future<void> _locate() async {
    LatLng? p = await getUserLocation(context);
    _gps = p != null;
    p ??= await LocationController.i.center();
    p ??= const LatLng(36.8065, 10.1815);
    _pos = p;
    _load();
  }

  Future<void> _load() async {
    final p = _pos;
    if (p == null) return;
    setState(() => _list = null);
    try {
      final l = await _rows('open_now_near', {'p_lat': p.latitude, 'p_lng': p.longitude, 'p_radius_m': _radius});
      if (mounted) setState(() => _list = l);
    } catch (_) {
      if (mounted) setState(() => _list = []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('qp_open_now'))),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(children: [
            for (final r in const [500, 1000, 2000])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  label: Text(r < 1000 ? '$r m' : '${r ~/ 1000} km'),
                  selected: _radius == r,
                  showCheckmark: false,
                  onSelected: (_) {
                    setState(() => _radius = r);
                    _load();
                  },
                ),
              ),
            const Spacer(),
            IconButton(onPressed: _locate, icon: const Icon(Icons.my_location_rounded)),
          ]),
        ),
        if (!_gps && _pos != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(tr('qp_open_now_zone'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ),
        Expanded(
          child: list == null
              ? const Center(child: CircularProgressIndicator())
              : list.isEmpty
                  ? EmptyState(icon: Icons.storefront_outlined, message: tr('qp_open_now_empty'))
                  : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                      for (final s in list)
                        _box(
                          onTap: () => _openShop(context, s['user_id'] as String?),
                          child: Row(children: [
                            _thumb(s['photo_path'] as String?, size: 54, icon: Icons.storefront_outlined),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${s['business_name'] ?? ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                                if (s['category'] != null)
                                  Text('${s['category']}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                                const SizedBox(height: 6),
                                Wrap(spacing: 6, runSpacing: 4, children: [
                                  _pill('${s['distance_m']} m', icon: Icons.place_outlined),
                                  _pill('${s['walk_min']} min', icon: Icons.directions_walk_rounded),
                                  _pill('${tr('qp_closes_at')} ${_hm(s['closes_at'])}', red: true, icon: Icons.schedule),
                                ]),
                              ]),
                            ),
                            IconButton.filledTonal(
                              onPressed: () => openDirections(context, s['lat'] as num?, s['lng'] as num?),
                              icon: const Icon(Icons.directions_rounded),
                            ),
                          ]),
                        ),
                    ]),
        ),
      ]),
    );
  }
}

// ───── Liste de courses partagée ─────

class ShoppingListsScreen extends StatefulWidget {
  const ShoppingListsScreen({super.key});
  @override
  State<ShoppingListsScreen> createState() => _ShoppingListsScreenState();
}

class _ShoppingListsScreenState extends State<ShoppingListsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _rows('my_shopping_lists');

  void _reload() => setState(() => _f = _rows('my_shopping_lists'));

  Future<void> _create() async {
    final c = TextEditingController();
    final title = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('sl_new')),
        content: TextField(
            controller: c,
            autofocus: true,
            maxLength: 60,
            decoration: InputDecoration(hintText: tr('sl_new_hint'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('create'))),
        ],
      ),
    );
    if (title == null || !mounted) return;
    try {
      final l = await supabase.rpc('shopping_list_create', params: {'p_title': title});
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ShoppingListScreen(listId: '${(l as Map)['id']}')));
      _reload();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _join() async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('sl_join')),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 6,
          textCapitalization: TextCapitalization.characters,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 6),
          decoration: const InputDecoration(hintText: 'ABC123'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('go_join_btn'))),
        ],
      ),
    );
    if (code == null || code.trim().length < 4 || !mounted) return;
    try {
      final l = await supabase.rpc('shopping_list_join', params: {'p_code': code.trim()});
      if (!mounted) return;
      await Navigator.push(context, MaterialPageRoute(builder: (_) => ShoppingListScreen(listId: '${(l as Map)['id']}')));
      _reload();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('qp_lists')), actions: [
          TextButton.icon(onPressed: _join, icon: const Icon(Icons.vpn_key_rounded), label: Text(tr('sl_join_short'))),
        ]),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          onPressed: _create,
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('sl_new'), style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) => _loadingOr(snap, (list) {
            if (list.isEmpty) return EmptyState(icon: Icons.checklist_rounded, message: tr('sl_empty'));
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
              for (final l in list)
                _box(
                  onTap: () async {
                    await Navigator.push(
                        context, MaterialPageRoute(builder: (_) => ShoppingListScreen(listId: '${l['id']}')));
                    _reload();
                  },
                  child: Row(children: [
                    const Icon(Icons.checklist_rounded, size: 30),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${l['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                        Text(
                            '${(l['items'] as List).where((i) => (i as Map)['done'] != true).length} ${tr('sl_to_buy')} · ${((l['members'] as List?) ?? const []).join(', ')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded),
                  ]),
                ),
            ]);
          }, retry: () async => _reload()),
        ),
      );
}

class ShoppingListScreen extends StatefulWidget {
  final String listId;
  const ShoppingListScreen({super.key, required this.listId});
  @override
  State<ShoppingListScreen> createState() => _ShoppingListScreenState();
}

class _ShoppingListScreenState extends State<ShoppingListScreen> {
  Map<String, dynamic>? _l;
  final _text = TextEditingController();
  final _qty = TextEditingController();
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 15), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    _text.dispose();
    _qty.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('shopping_list_get', params: {'p_list': widget.listId});
      if (mounted) setState(() => _l = Map<String, dynamic>.from(r as Map));
    } catch (_) {}
  }

  Future<void> _edit(String action, {String? item, String? text, String? qty}) async {
    try {
      final r = await supabase.rpc('shopping_list_edit',
          params: {'p_list': widget.listId, 'p_action': action, 'p_item': item, 'p_text': text, 'p_qty': qty});
      if (mounted) setState(() => _l = Map<String, dynamic>.from(r as Map));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _add() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    _text.clear();
    final q = _qty.text.trim();
    _qty.clear();
    await _edit('add', text: t, qty: q);
  }

  Future<void> _send() async {
    final shop = await pickShop(context);
    if (shop == null || !mounted) return;
    await _act(context,
        () => supabase.rpc('shopping_list_send', params: {'p_list': widget.listId, 'p_commerce': shop['user_id']}),
        ok: tr('sl_sent').replaceAll('{shop}', '${shop['business_name'] ?? ''}'));
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    final items = ((l?['items'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return Scaffold(
      appBar: GlassAppBar(title: Text('${l?['title'] ?? tr('qp_lists')}'), actions: [
        if (l != null)
          IconButton(
            tooltip: tr('sl_share'),
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: () => shareText(
                context,
                tr('sl_share_text')
                    .replaceAll('{title}', '${l['title']}')
                    .replaceAll('{code}', '${l['code']}')),
          ),
        PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'clear') await _edit('clear_done');
            if (v == 'leave') {
              final ok = await _act(
                  context, () => supabase.rpc('shopping_list_leave', params: {'p_list': widget.listId}));
              if (ok && context.mounted) Navigator.pop(context);
            }
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'clear', child: Text(tr('sl_clear_done'))),
            PopupMenuItem(value: 'leave', child: Text(l?['is_owner'] == true ? tr('sl_delete') : tr('sl_leave'))),
          ],
        ),
      ]),
      body: l == null
          ? const Center(child: CircularProgressIndicator())
          : Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Row(children: [
                  Expanded(
                    child: Text('${tr('go_code')} : ${l['code']} · ${((l['members'] as List?) ?? const []).join(', ')}',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  ),
                ]),
              ),
              Expanded(
                child: items.isEmpty
                    ? EmptyState(icon: Icons.edit_note_rounded, message: tr('sl_items_empty'))
                    : ListView(padding: const EdgeInsets.fromLTRB(8, 8, 8, 16), children: [
                        for (final i in items)
                          Dismissible(
                            key: ValueKey(i['id']),
                            direction: DismissDirection.endToStart,
                            background: Container(
                                alignment: AlignmentDirectional.centerEnd,
                                padding: const EdgeInsets.symmetric(horizontal: 20),
                                color: AppColors.softRed,
                                child: const Icon(Icons.delete_outline_rounded, color: AppColors.red)),
                            onDismissed: (_) => _edit('delete', item: '${i['id']}'),
                            child: CheckboxListTile(
                              value: i['done'] == true,
                              onChanged: (_) => _edit('toggle', item: '${i['id']}'),
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text('${i['text']}${i['qty'] != null ? ' × ${i['qty']}' : ''}',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      decoration: i['done'] == true ? TextDecoration.lineThrough : null,
                                      color: i['done'] == true ? AppColors.textSecondary : AppColors.text)),
                              subtitle: i['by'] == null
                                  ? null
                                  : Text('${tr('sl_added_by')} ${i['by']}', style: const TextStyle(fontSize: 11.5)),
                            ),
                          ),
                      ]),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Expanded(
                        flex: 3,
                        child: TextField(
                          controller: _text,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _add(),
                          decoration: InputDecoration(hintText: tr('sl_add_hint'), isDense: true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 70,
                        child: TextField(
                          controller: _qty,
                          onSubmitted: (_) => _add(),
                          decoration: InputDecoration(hintText: tr('sl_qty'), isDense: true),
                        ),
                      ),
                      IconButton.filled(onPressed: _add, icon: const Icon(Icons.add_rounded)),
                    ]),
                    const SizedBox(height: 8),
                    AppButton(
                      label: tr('sl_send_shop'),
                      icon: Icons.storefront_rounded,
                      onPressed: items.any((i) => i['done'] != true) ? _send : null,
                    ),
                  ]),
                ),
              ),
            ]),
    );
  }
}

// ───── Alertes de baisse de prix ─────

class PriceAlertButton extends StatelessWidget {
  final String productId;
  final num price;
  const PriceAlertButton({super.key, required this.productId, required this.price});

  Future<void> _open(BuildContext context) async {
    if (supabase.auth.currentUser == null) return;
    final c = TextEditingController(text: fmtNum((price * 0.9 * 10).floor() / 10));
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('pa2_title')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('pa2_sub').replaceAll('{price}', _m(price))),
          const SizedBox(height: 10),
          TextField(
            controller: c,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('pa2_target'), suffixText: tr('tnd')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, 'off'), child: Text(tr('pa2_remove'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('pa2_save'))),
        ],
      ),
    );
    if (v == null || !context.mounted) return;
    final target = v == 'off' ? null : num.tryParse(v.trim().replaceAll(',', '.'));
    await _act(context, () => supabase.rpc('price_alert_set', params: {'p_product': productId, 'p_target': target}),
        ok: target == null ? tr('pa2_removed') : tr('pa2_saved'));
  }

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('pa2_title'),
        visualDensity: VisualDensity.compact,
        onPressed: () => _open(context),
        icon: const Icon(Icons.trending_down_rounded, size: 20),
      );
}

class MyPriceAlertsScreen extends StatefulWidget {
  const MyPriceAlertsScreen({super.key});
  @override
  State<MyPriceAlertsScreen> createState() => _MyPriceAlertsScreenState();
}

class _MyPriceAlertsScreenState extends State<MyPriceAlertsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _rows('my_price_alerts');

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('qp_price_alerts'))),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) => _loadingOr(snap, (list) {
            if (list.isEmpty) return EmptyState(icon: Icons.trending_down_rounded, message: tr('pa2_empty'));
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              for (final a in list)
                _box(
                  onTap: () => _openShop(context, a['commerce_id'] as String?),
                  child: Row(children: [
                    _thumb(a['image_path'] as String?, size: 54),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${a['title']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                        Text('${a['shop'] ?? ''}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        const SizedBox(height: 4),
                        Text('${_m(a['price'] as num)} → ${tr('pa2_below')} ${_m(a['target'] as num)}',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                      ]),
                    ),
                    IconButton(
                      onPressed: () async {
                        final ok = await _act(context,
                            () => supabase.rpc('price_alert_set', params: {'p_product': a['product_id'], 'p_target': null}));
                        if (ok) setState(() => _f = _rows('my_price_alerts'));
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ]),
                ),
            ]);
          }),
        ),
      );
}

// ───── Happy hours ─────

Future<int?> happyHourPercent(String commerceId) async {
  try {
    final r = await supabase.rpc('happy_hour_now', params: {'p_commerce': commerceId});
    return r is Map ? (r['percent'] as num?)?.toInt() : null;
  } catch (_) {
    return null;
  }
}

/// Applique la remise happy hour aux produits (sans variantes) si elle est plus forte que le prix affiché.
void applyHappyHour(List<Map<String, dynamic>> products, int? pct) {
  if (pct == null || pct <= 0) return;
  for (final p in products) {
    if (p['variants'] is List && (p['variants'] as List).isNotEmpty) continue;
    final base = (p['normal_price'] ?? p['price']) as num;
    final hh = (base * (100 - pct) / 100 * 1000).round() / 1000;
    if (hh < (p['price'] as num)) {
      p['normal_price'] = base;
      p['price'] = hh;
      p['happy'] = true;
    }
  }
}

class HappyHourBanner extends StatelessWidget {
  final String commerceId;
  const HappyHourBanner({super.key, required this.commerceId});

  @override
  Widget build(BuildContext context) => FutureBuilder<dynamic>(
        future: supabase.rpc('happy_hour_now', params: {'p_commerce': commerceId}),
        builder: (context, snap) {
          final r = snap.data;
          if (r is! Map) return const SizedBox.shrink();
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(18)),
            child: Row(children: [
              const Icon(Icons.local_fire_department_rounded, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                    tr('hh_banner').replaceAll('{p}', '${r['percent']}').replaceAll('{t}', _hm(r['ends'])),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
              ),
            ]),
          );
        },
      );
}

class HappyHoursScreen extends StatefulWidget {
  const HappyHoursScreen({super.key});
  @override
  State<HappyHoursScreen> createState() => _HappyHoursScreenState();
}

class _HappyHoursScreenState extends State<HappyHoursScreen> {
  List<Map<String, dynamic>>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.from('happy_hours').select().eq('commerce_id', _me).order('created_at');
      if (mounted) setState(() => _list = List<Map<String, dynamic>>.from(r));
    } catch (_) {
      if (mounted) setState(() => _list = []);
    }
  }

  Future<void> _add() async {
    final days = <int>{1, 2, 3, 4, 5};
    var start = const TimeOfDay(hour: 15, minute: 0);
    var end = const TimeOfDay(hour: 17, minute: 0);
    var pct = 20.0;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('hh_new'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(tr('hh_hint'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 14),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (var d = 1; d <= 7; d++)
                  FilterChip(
                    label: Text(tr('ro_d$d')),
                    selected: days.contains(d),
                    showCheckmark: false,
                    onSelected: (v) => set(() => v ? days.add(d) : days.remove(d)),
                  ),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final t = await showTimePicker(context: ctx, initialTime: start);
                      if (t != null) set(() => start = t);
                    },
                    child: Text('${tr('hh_from')} ${_two(start.hour)}:${_two(start.minute)}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final t = await showTimePicker(context: ctx, initialTime: end);
                      if (t != null) set(() => end = t);
                    },
                    child: Text('${tr('hh_to')} ${_two(end.hour)}:${_two(end.minute)}'),
                  ),
                ),
              ]),
              const SizedBox(height: 12),
              Text('${tr('hh_discount')} : -${pct.round()} %', style: const TextStyle(fontWeight: FontWeight.w900)),
              Slider(value: pct, min: 5, max: 70, divisions: 13, onChanged: (v) => set(() => pct = v)),
              const SizedBox(height: 8),
              AppButton(label: tr('save'), icon: Icons.check_rounded, onPressed: () => Navigator.pop(ctx, true)),
            ]),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (end.hour * 60 + end.minute <= start.hour * 60 + start.minute || days.isEmpty) {
      showMsg(context, tr('hh_invalid'), error: true);
      return;
    }
    final saved = await _act(
        context,
        () => supabase.from('happy_hours').insert({
              'commerce_id': _me,
              'weekdays': (days.toList()..sort()),
              'start_time': '${_two(start.hour)}:${_two(start.minute)}',
              'end_time': '${_two(end.hour)}:${_two(end.minute)}',
              'percent': pct.round(),
            }));
    if (saved) _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('hh_title'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        onPressed: _add,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('hh_new'), style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
              Text(tr('hh_explain'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              if (list.isEmpty) EmptyState(icon: Icons.local_fire_department_outlined, message: tr('hh_empty')),
              for (final h in list)
                _box(
                  child: Row(children: [
                    Text('-${h['percent']}%', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${_hm(h['start_time'])} → ${_hm(h['end_time'])}',
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text([for (final d in (h['weekdays'] as List)) tr('ro_d$d')].join(' · '),
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                      ]),
                    ),
                    Switch.adaptive(
                      value: h['active'] == true,
                      onChanged: (v) async {
                        if (await _act(context,
                            () => supabase.from('happy_hours').update({'active': v}).eq('id', h['id']))) {
                          _load();
                        }
                      },
                    ),
                    IconButton(
                      onPressed: () async {
                        if (await _act(context, () => supabase.from('happy_hours').delete().eq('id', h['id']))) _load();
                      },
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ]),
                ),
            ]),
    );
  }
}

// ───── Commande : cadeau + heure souhaitée ─────

class OrderExtrasValue {
  bool gift = false;
  final name = TextEditingController();
  final phone = TextEditingController();
  final message = TextEditingController();
  DateTime? wantedAt;
  bool get isEmpty => !gift && wantedAt == null;
  void dispose() {
    name.dispose();
    phone.dispose();
    message.dispose();
  }
}

Future<void> saveOrderExtras(String orderId, OrderExtrasValue v) async {
  if (v.isEmpty) return;
  await supabase.rpc('commerce_order_extras', params: {
    'p_order': orderId,
    'p_gift_name': v.gift ? v.name.text.trim() : null,
    'p_gift_phone': v.gift ? v.phone.text.trim() : null,
    'p_gift_message': v.gift ? v.message.text.trim() : null,
    'p_wanted_at': v.wantedAt?.toUtc().toIso8601String(),
  });
}

class OrderExtrasForm extends StatefulWidget {
  final OrderExtrasValue value;
  final bool delivery;
  const OrderExtrasForm({super.key, required this.value, required this.delivery});
  @override
  State<OrderExtrasForm> createState() => _OrderExtrasFormState();
}

class _OrderExtrasFormState extends State<OrderExtrasForm> {
  OrderExtrasValue get v => widget.value;

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context, firstDate: now, lastDate: now.add(const Duration(days: 7)), initialDate: now);
    if (d == null || !mounted) return;
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(now.add(const Duration(hours: 1))));
    if (t == null) return;
    final when = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    if (when.isBefore(now.add(const Duration(minutes: 20)))) {
      if (mounted) showMsg(context, tr('ox_time_too_soon'), error: true);
      return;
    }
    setState(() => v.wantedAt = when);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Heure souhaitée : précommande (pain, gâteau…) ou iftar
        _box(
          onTap: _pickTime,
          child: Row(children: [
            const Icon(Icons.schedule_rounded),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr(widget.delivery ? 'ox_time_delivery' : 'ox_time_pickup'),
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                    v.wantedAt == null
                        ? tr('ox_time_asap')
                        : '${_two(v.wantedAt!.day)}/${_two(v.wantedAt!.month)} ${_two(v.wantedAt!.hour)}:${_two(v.wantedAt!.minute)}',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ]),
            ),
            if (v.wantedAt != null)
              IconButton(onPressed: () => setState(() => v.wantedAt = null), icon: const Icon(Icons.close_rounded))
            else
              const Icon(Icons.chevron_right_rounded),
          ]),
        ),
        // Cadeau
        if (widget.delivery)
          _box(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: v.gift,
                onChanged: (x) => setState(() => v.gift = x),
                secondary: const Icon(Icons.card_giftcard_rounded),
                title: Text(tr('ox_gift'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(tr('ox_gift_sub')),
              ),
              if (v.gift) ...[
                TextField(controller: v.name, maxLength: 80, decoration: InputDecoration(labelText: tr('ox_gift_name'))),
                TextField(
                    controller: v.phone,
                    keyboardType: TextInputType.phone,
                    maxLength: 20,
                    decoration: InputDecoration(labelText: tr('ox_gift_phone'))),
                TextField(
                    controller: v.message,
                    maxLength: 300,
                    maxLines: 2,
                    decoration: InputDecoration(labelText: tr('ox_gift_message'), hintText: tr('ox_gift_message_hint'))),
                Text(tr('ox_gift_address'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ],
            ]),
          ),
      ]);
}

/// Dans le détail d'une commande : cadeau + heure souhaitée.
class OrderExtrasInfo extends StatelessWidget {
  final Map<String, dynamic> order;
  const OrderExtrasInfo({super.key, required this.order});

  @override
  Widget build(BuildContext context) {
    final gift = order['gift_name'] as String?;
    final wanted = order['wanted_at'];
    if (gift == null && wanted == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.softRed, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (wanted != null)
          Row(children: [
            const Icon(Icons.schedule_rounded, color: AppColors.red, size: 20),
            const SizedBox(width: 8),
            Expanded(
                child: Text('${tr('ox_wanted')} : ${_dateTime(wanted)}',
                    style: const TextStyle(fontWeight: FontWeight.w900))),
          ]),
        if (gift != null) ...[
          if (wanted != null) const SizedBox(height: 8),
          Row(children: [
            const Icon(Icons.card_giftcard_rounded, color: AppColors.red, size: 20),
            const SizedBox(width: 8),
            Expanded(
                child: Text('${tr('ox_gift_for')} $gift · ${order['gift_phone'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w900))),
          ]),
          if (((order['gift_message'] as String?) ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 28),
              child: Text('« ${order['gift_message']} »', style: const TextStyle(fontStyle: FontStyle.italic)),
            ),
        ],
      ]),
    );
  }
}

// ───── Packs entre voisins ─────

class BundlesScreen extends StatefulWidget {
  const BundlesScreen({super.key});
  @override
  State<BundlesScreen> createState() => _BundlesScreenState();
}

class _BundlesScreenState extends State<BundlesScreen> {
  late Future<List<Map<String, dynamic>>> _f = _rows('my_bundles');
  void _reload() => setState(() => _f = _rows('my_bundles'));

  Future<void> _propose() async {
    final products = List<Map<String, dynamic>>.from(await supabase
        .from('commerce_products')
        .select('id, title, price, image_path')
        .eq('commerce_id', _me)
        .eq('is_active', true)
        .isFilter('deleted_at', null)
        .order('title'));
    if (!mounted) return;
    if (products.isEmpty) {
      showMsg(context, tr('bd_no_products'), error: true);
      return;
    }
    final product = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.6,
        child: ListView(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(tr('bd_pick_product'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          ),
          for (final p in products)
            ListTile(
              leading: _thumb(p['image_path'] as String?, size: 42),
              title: Text('${p['title']}'),
              subtitle: Text(_m(p['price'] as num)),
              onTap: () => Navigator.pop(ctx, p),
            ),
        ]),
      ),
    );
    if (product == null || !mounted) return;
    final shop = await pickShop(context, exclude: _me);
    if (shop == null || !mounted) return;
    final ok = await _act(context,
        () => supabase.rpc('bundle_propose', params: {'p_product': product['id'], 'p_partner': shop['user_id']}),
        ok: tr('bd_proposed'));
    if (ok) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('qp_bundles'))),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          onPressed: _propose,
          icon: const Icon(Icons.handshake_rounded),
          label: Text(tr('bd_propose'), style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) => _loadingOr(snap, (list) {
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
              Text(tr('bd_explain'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              if (list.isEmpty) EmptyState(icon: Icons.handshake_outlined, message: tr('bd_empty')),
              for (final b in list)
                _box(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      _thumb(b['image_path'] as String?, size: 50),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${b['title']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                          Text('${b['owner_shop']} + ${b['partner_shop']}',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        ]),
                      ),
                      _pill(tr('bd_status_${b['status']}'), red: b['status'] == 'pending'),
                    ]),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, children: [
                      if (b['status'] == 'pending' && b['mine'] != true) ...[
                        FilledButton(
                          onPressed: () async {
                            if (await _act(context,
                                () => supabase.rpc('bundle_answer', params: {'p_product': b['id'], 'p_accept': true}))) {
                              _reload();
                            }
                          },
                          child: Text(tr('accept')),
                        ),
                        OutlinedButton(
                          onPressed: () async {
                            if (await _act(context,
                                () => supabase.rpc('bundle_answer', params: {'p_product': b['id'], 'p_accept': false}))) {
                              _reload();
                            }
                          },
                          child: Text(tr('decline')),
                        ),
                      ] else
                        TextButton.icon(
                          onPressed: () async {
                            if (await _act(context, () => supabase.rpc('bundle_remove', params: {'p_product': b['id']}))) {
                              _reload();
                            }
                          },
                          icon: const Icon(Icons.link_off_rounded, size: 18),
                          label: Text(tr('bd_remove')),
                        ),
                    ]),
                  ]),
                ),
            ]);
          }),
        ),
      );
}

// ───── Carnet de crédit (kridi) ─────

class MyCreditsScreen extends StatefulWidget {
  const MyCreditsScreen({super.key});
  @override
  State<MyCreditsScreen> createState() => _MyCreditsScreenState();
}

class _MyCreditsScreenState extends State<MyCreditsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _rows('credit_accounts_list');

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('qp_kridi'))),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) => _loadingOr(snap, (list) {
            final mine = list.where((a) => a['commerce_id'] != _me).toList();
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Text(tr('kr_client_explain'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              if (mine.isEmpty) EmptyState(icon: Icons.menu_book_outlined, message: tr('kr_client_empty')),
              for (final a in mine)
                _box(
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => CreditAccountScreen(account: a, asShop: false))),
                  child: Row(children: [
                    const Icon(Icons.storefront_rounded, size: 28),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${a['shop']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
                    Text(_m(a['balance'] as num),
                        style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: (a['balance'] as num) > 0 ? AppColors.red : AppColors.text)),
                  ]),
                ),
            ]);
          }),
        ),
      );
}

class CreditBookScreen extends StatefulWidget {
  const CreditBookScreen({super.key});
  @override
  State<CreditBookScreen> createState() => _CreditBookScreenState();
}

class _CreditBookScreenState extends State<CreditBookScreen> {
  List<Map<String, dynamic>>? _list;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await _rows('credit_accounts_list');
      if (mounted) setState(() => _list = l.where((a) => a['commerce_id'] == _me).toList());
    } catch (_) {
      if (mounted) setState(() => _list = []);
    }
  }

  Future<void> _add() async {
    final name = TextEditingController(), phone = TextEditingController(), limit = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('kr_add')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, maxLength: 80, decoration: InputDecoration(labelText: tr('kr_name'))),
            TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: tr('phone'), helperText: tr('kr_phone_help'))),
            TextField(
                controller: limit,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('kr_limit'), suffixText: tr('tnd'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('save'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final saved = await _act(
        context,
        () => supabase.rpc('credit_add_customer', params: {
              'p_name': name.text.trim(),
              'p_phone': phone.text.trim(),
              'p_limit': num.tryParse(limit.text.trim().replaceAll(',', '.')),
            }));
    if (saved) _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _list;
    final list = all?.where((a) => '${a['name']} ${a['phone']}'.toLowerCase().contains(_q.toLowerCase())).toList();
    final total = (all ?? const []).fold<num>(0, (s, a) => s + (a['balance'] as num));
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('kr_title'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        onPressed: _add,
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: Text(tr('kr_add'), style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: list == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(22)),
                  child: Row(children: [
                    Expanded(
                      child: Text(tr('kr_total'),
                          style: TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w800)),
                    ),
                    Text(_m(total),
                        style: TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w900, fontSize: 22)),
                  ]),
                ),
                const SizedBox(height: 12),
                TextField(
                  decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('kr_search')),
                  onChanged: (v) => setState(() => _q = v),
                ),
                const SizedBox(height: 12),
                if (list.isEmpty) EmptyState(icon: Icons.menu_book_outlined, message: tr('kr_empty')),
                for (final a in list)
                  _box(
                    onTap: () async {
                      await Navigator.push(
                          context, MaterialPageRoute(builder: (_) => CreditAccountScreen(account: a, asShop: true)));
                      _load();
                    },
                    child: Row(children: [
                      CircleAvatar(
                          backgroundColor: AppColors.surface,
                          child: Text('${a['name']}'.isEmpty ? '?' : '${a['name']}'[0].toUpperCase(),
                              style: const TextStyle(fontWeight: FontWeight.w900))),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${a['name']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                          Text('${a['phone']}${a['linked'] == true ? ' · ${tr('kr_linked')}' : ''}',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        ]),
                      ),
                      Text(_m(a['balance'] as num),
                          style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: (a['balance'] as num) > 0 ? AppColors.red : AppColors.text)),
                    ]),
                  ),
              ]),
            ),
    );
  }
}

class CreditAccountScreen extends StatefulWidget {
  final Map<String, dynamic> account;
  final bool asShop;
  const CreditAccountScreen({super.key, required this.account, required this.asShop});
  @override
  State<CreditAccountScreen> createState() => _CreditAccountScreenState();
}

class _CreditAccountScreenState extends State<CreditAccountScreen> {
  late Map<String, dynamic> _a = widget.account;
  List<Map<String, dynamic>>? _entries;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await _rows('credit_entries_list', {'p_account': _a['id']});
      if (mounted) setState(() => _entries = l);
    } catch (_) {
      if (mounted) setState(() => _entries = []);
    }
  }

  Future<void> _entry(bool credit) async {
    final amount = TextEditingController(), note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr(credit ? 'kr_credit' : 'kr_payment')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
              controller: amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: tr('kr_amount'), suffixText: tr('tnd'))),
          TextField(controller: note, maxLength: 200, decoration: InputDecoration(labelText: tr('kr_note'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('save'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final v = num.tryParse(amount.text.trim().replaceAll(',', '.'));
    if (v == null || v <= 0) {
      showMsg(context, tr('invalid_price'), error: true);
      return;
    }
    try {
      final r = await supabase.rpc('credit_add_entry',
          params: {'p_account': _a['id'], 'p_amount': credit ? v : -v, 'p_note': note.text.trim()});
      if (!mounted) return;
      setState(() => _a = Map<String, dynamic>.from(r as Map));
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bal = _a['balance'] as num;
    final entries = _entries;
    return Scaffold(
      appBar: GlassAppBar(title: Text(widget.asShop ? '${_a['name']}' : '${_a['shop']}'), actions: [
        if (widget.asShop) ...[
          IconButton(onPressed: () => callPhone(context, _a['phone'] as String?), icon: const Icon(Icons.call_outlined)),
          IconButton(
            onPressed: () => openWhatsApp(context, _a['phone'] as String?),
            icon: const Icon(Icons.chat_outlined),
          ),
          if (bal == 0)
            IconButton(
              onPressed: () async {
                if (await _act(context, () => supabase.rpc('credit_delete_customer', params: {'p_account': _a['id']})) &&
                    context.mounted) {
                  Navigator.pop(context);
                }
              },
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: bal > 0 ? AppColors.softRed : AppColors.surface,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(children: [
            Text(tr(bal > 0 ? 'kr_owes' : 'kr_settled'), style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 4),
            Text(_m(bal), style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: bal > 0 ? AppColors.red : null)),
            if (_a['limit'] != null)
              Text('${tr('kr_limit')} : ${_m(_a['limit'] as num)}',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ]),
        ),
        if (widget.asShop) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _entry(true),
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('kr_credit')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: bal > 0 ? () => _entry(false) : null,
                icon: const Icon(Icons.remove_rounded),
                label: Text(tr('kr_payment')),
              ),
            ),
          ]),
          if (_a['linked'] != true)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(tr('kr_not_linked'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
        ],
        const SizedBox(height: 18),
        Text(tr('kr_history'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        const SizedBox(height: 8),
        if (entries == null)
          const Center(child: CircularProgressIndicator())
        else if (entries.isEmpty)
          Text(tr('kr_no_entries'), style: TextStyle(color: AppColors.textSecondary))
        else
          for (final e in entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon((e['amount'] as num) > 0 ? Icons.shopping_bag_outlined : Icons.payments_outlined),
              title: Text(((e['note'] as String?) ?? '').isEmpty
                  ? tr((e['amount'] as num) > 0 ? 'kr_credit' : 'kr_payment')
                  : '${e['note']}'),
              subtitle: Text(_dateTime(e['created_at'])),
              trailing: Text('${(e['amount'] as num) > 0 ? '+' : '−'}${_m((e['amount'] as num).abs())}',
                  style: TextStyle(
                      fontWeight: FontWeight.w900, color: (e['amount'] as num) > 0 ? AppColors.red : AppColors.text)),
            ),
      ]),
    );
  }
}

// ───── Événements ─────

Widget _eventCard(BuildContext context, Map<String, dynamic> e, Future<void> Function() reload, {bool showShop = true}) {
  final full = e['capacity'] != null && (e['going'] as num) >= (e['capacity'] as num) && e['i_go'] != true;
  return _box(
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (e['photo_path'] != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
                aspectRatio: 16 / 9,
                child: Image.network(publicPhotoUrl(e['photo_path'] as String),
                    fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink())),
          ),
        ),
      Row(children: [
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            Text('${DateTime.parse('${e['starts_at']}').toLocal().day}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
            Text(tr('month_${DateTime.parse('${e['starts_at']}').toLocal().month}'),
                style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            Text(
                '${_dateTime(e['starts_at'])}${e['ends_at'] != null ? ' → ${_hm(DateTime.parse('${e['ends_at']}').toLocal().toIso8601String().substring(11))}' : ''}',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            if (showShop)
              InkWell(
                onTap: () => _openShop(context, e['pro_id'] as String?),
                child: Text('🏪 ${e['shop'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
              ),
          ]),
        ),
      ]),
      if (((e['description'] as String?) ?? '').isNotEmpty) ...[
        const SizedBox(height: 8),
        Text('${e['description']}'),
      ],
      const SizedBox(height: 8),
      Row(children: [
        _pill('${e['going']}${e['capacity'] != null ? ' / ${e['capacity']}' : ''} ${tr('ev_going')}',
            icon: Icons.people_alt_outlined),
        const Spacer(),
        if (e['mine'] != true)
          e['i_go'] == true
              ? OutlinedButton.icon(
                  onPressed: () async {
                    if (await _act(
                        context, () => supabase.rpc('event_rsvp', params: {'p_event': e['id'], 'p_going': false}))) {
                      reload();
                    }
                  },
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(tr('ev_i_go')),
                )
              : FilledButton.icon(
                  onPressed: full
                      ? null
                      : () async {
                          if (await _act(context,
                              () => supabase.rpc('event_rsvp', params: {'p_event': e['id'], 'p_going': true}),
                              ok: tr('ev_see_you'))) {
                            reload();
                          }
                        },
                  icon: const Icon(Icons.event_available_rounded, size: 18),
                  label: Text(full ? tr('ev_full') : tr('ev_join')),
                ),
      ]),
    ]),
  );
}

class EventsScreen extends StatefulWidget {
  const EventsScreen({super.key});
  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      _rows('events_list', {'p_governorate': LocationController.i.governorateId, 'p_pro': null});

  Future<void> _reload() async => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('qp_events'))),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) => _loadingOr(snap, (list) {
            if (list.isEmpty) return EmptyState(icon: Icons.event_outlined, message: tr('ev_empty'));
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                for (final e in list) _eventCard(context, e, _reload),
              ]),
            );
          }, retry: _reload),
        ),
      );
}

/// Sur la fiche d'un commerce / pro : ses événements à venir.
class ShopEventsSection extends StatefulWidget {
  final String proId;
  const ShopEventsSection({super.key, required this.proId});
  @override
  State<ShopEventsSection> createState() => _ShopEventsSectionState();
}

class _ShopEventsSectionState extends State<ShopEventsSection> {
  List<Map<String, dynamic>> _list = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await _rows('events_list', {'p_governorate': null, 'p_pro': widget.proId});
      if (mounted) setState(() => _list = l);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('qp_events'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        const SizedBox(height: 8),
        for (final e in _list) _eventCard(context, e, _load, showShop: false),
      ]),
    );
  }
}

class MyEventsScreen extends StatefulWidget {
  const MyEventsScreen({super.key});
  @override
  State<MyEventsScreen> createState() => _MyEventsScreenState();
}

class _MyEventsScreenState extends State<MyEventsScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => _rows('events_list', {'p_governorate': null, 'p_pro': _me});
  Future<void> _reload() async => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? e]) async {
    final title = TextEditingController(text: e?['title'] as String? ?? '');
    final desc = TextEditingController(text: e?['description'] as String? ?? '');
    final cap = TextEditingController(text: e?['capacity']?.toString() ?? '');
    final tomorrow = DateTime.now().add(const Duration(days: 1));
    var start = DateTime.tryParse('${e?['starts_at'] ?? ''}')?.toLocal() ??
        DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 18);
    DateTime? end = DateTime.tryParse('${e?['ends_at'] ?? ''}')?.toLocal();
    String? photo = e?['photo_path'] as String?;
    String? newPhoto;
    Future<DateTime?> pick(BuildContext ctx, DateTime init) async {
      final d = await showDatePicker(
          context: ctx, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 90)), initialDate: init);
      if (d == null || !ctx.mounted) return null;
      final t = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(init));
      if (t == null) return null;
      return DateTime(d.year, d.month, d.day, t.hour, t.minute);
    }

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(e == null ? tr('ev_new') : tr('ev_edit'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              if (photo != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(publicPhotoUrl(photo!), height: 130, fit: BoxFit.cover),
                ),
              TextButton.icon(
                onPressed: () async {
                  final p = await pickAndUploadProPhoto(ctx, 'events');
                  if (p != null) set(() => photo = newPhoto = p);
                },
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(tr('product_photo')),
              ),
              TextField(controller: title, maxLength: 80, decoration: InputDecoration(labelText: tr('ev_name'))),
              TextField(
                  controller: desc,
                  maxLength: 800,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: tr('product_description'))),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final d = await pick(ctx, start);
                      if (d != null) set(() => start = d);
                    },
                    child: Text('${tr('ev_start')} ${_dateTime(start.toIso8601String())}'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final d = await pick(ctx, end ?? start.add(const Duration(hours: 2)));
                      if (d != null) set(() => end = d);
                    },
                    child: Text(end == null ? tr('ev_end_opt') : '${tr('ev_end')} ${_dateTime(end!.toIso8601String())}'),
                  ),
                ),
              ]),
              TextField(
                  controller: cap,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(labelText: tr('ev_capacity'), helperText: tr('ev_capacity_help'))),
              const SizedBox(height: 16),
              AppButton(label: tr('save'), icon: Icons.check_rounded, onPressed: () => Navigator.pop(ctx, true)),
            ]),
          ),
        ),
      ),
    );
    if (ok != true || !mounted) {
      if (newPhoto != null) await removeProPhotoQuietly(newPhoto);
      return;
    }
    final saved = await _act(
        context,
        () => supabase.rpc('event_save', params: {
              'p_id': e?['id'],
              'p_title': title.text.trim(),
              'p_description': desc.text.trim(),
              'p_starts_at': start.toUtc().toIso8601String(),
              'p_ends_at': end?.toUtc().toIso8601String(),
              'p_photo': photo,
              'p_capacity': int.tryParse(cap.text.trim()),
            }),
        ok: e == null ? tr('ev_published') : null);
    if (saved) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('ev_mine'))),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.accent,
          foregroundColor: AppColors.onAccent,
          onPressed: () => _edit(),
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('ev_new'), style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) => _loadingOr(snap, (list) {
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 100), children: [
              Text(tr('ev_explain'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              if (list.isEmpty) EmptyState(icon: Icons.event_outlined, message: tr('ev_mine_empty')),
              for (final e in list)
                Stack(children: [
                  _eventCard(context, e, _reload, showShop: false),
                  PositionedDirectional(
                    top: 4,
                    end: 4,
                    child: PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'edit') _edit(e);
                        if (v == 'delete' &&
                            await _act(context, () => supabase.rpc('event_delete', params: {'p_id': e['id']}))) {
                          _reload();
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'edit', child: Text(tr('ev_edit'))),
                        PopupMenuItem(value: 'delete', child: Text(tr('delete'))),
                      ],
                    ),
                  ),
                ]),
            ]);
          }, retry: _reload),
        ),
      );
}

// ───── Contrats d'entretien ─────

Future<void> requestMaintenance(BuildContext context, DbRow pro) async {
  final title = TextEditingController();
  final note = TextEditingController();
  var every = 6;
  var first = DateTime.now().add(const Duration(days: 7));
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('mt_new'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(tr('mt_new_sub').replaceAll('{pro}', '${pro['business_name'] ?? ''}'),
              style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          TextField(
              controller: title,
              maxLength: 80,
              decoration: InputDecoration(labelText: tr('mt_what'), hintText: tr('mt_what_hint'))),
          Text(tr('mt_every'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, children: [
            for (final m in const [1, 3, 6, 12])
              ChoiceChip(
                label: Text(tr('mt_every_n').replaceAll('{n}', '$m')),
                selected: every == m,
                showCheckmark: false,
                onSelected: (_) => set(() => every = m),
              ),
          ]),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () async {
              final d = await showDatePicker(
                  context: ctx,
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                  initialDate: first);
              if (d != null) set(() => first = d);
            },
            icon: const Icon(Icons.event_rounded),
            label: Text('${tr('mt_first')} ${_two(first.day)}/${_two(first.month)}/${first.year}'),
          ),
          TextField(controller: note, maxLength: 400, maxLines: 2, decoration: InputDecoration(labelText: tr('kr_note'))),
          const SizedBox(height: 12),
          AppButton(label: tr('mt_send'), icon: Icons.send_rounded, onPressed: () => Navigator.pop(ctx, true)),
        ]),
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  await _act(
      context,
      () => supabase.rpc('maintenance_request', params: {
            'p_pro': pro['user_id'],
            'p_title': title.text.trim(),
            'p_every_months': every,
            'p_first_date': '${first.year}-${_two(first.month)}-${_two(first.day)}',
            'p_note': note.text.trim(),
          }),
      ok: tr('mt_sent'));
}

class MaintenanceScreen extends StatefulWidget {
  const MaintenanceScreen({super.key});
  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  late Future<List<Map<String, dynamic>>> _f = _rows('my_maintenance');
  void _reload() => setState(() => _f = _rows('my_maintenance'));

  Future<void> _do(Map<String, dynamic> m, String action) async {
    num? price;
    if (action == 'accept') {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('mt_accept')),
          content: TextField(
              controller: c,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: tr('mt_price'), suffixText: tr('tnd'))),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('accept'))),
          ],
        ),
      );
      if (ok != true) return;
      price = num.tryParse(c.text.trim().replaceAll(',', '.'));
    }
    if (!mounted) return;
    if (await _act(context,
        () => supabase.rpc('maintenance_action', params: {'p_id': m['id'], 'p_action': action, 'p_price': price}))) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('qp_maintenance'))),
        body: FutureBuilder<List<Map<String, dynamic>>>(
          future: _f,
          builder: (context, snap) => _loadingOr(snap, (list) {
            return ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
              Text(tr('mt_explain'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
              if (list.isEmpty) EmptyState(icon: Icons.build_circle_outlined, message: tr('mt_empty')),
              for (final m in list)
                _box(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.build_circle_rounded, size: 30),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${m['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                          Text(m['as_pro'] == true ? '👤 ${m['client_name']}' : '🛠️ ${m['pro_name']}',
                              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                        ]),
                      ),
                      _pill(tr('mt_status_${m['status']}'), red: m['status'] == 'pending'),
                    ]),
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 4, children: [
                      _pill(tr('mt_every_n').replaceAll('{n}', '${m['every_months']}'), icon: Icons.repeat_rounded),
                      _pill('${tr('mt_next')} ${_date(m['next_date'])}', icon: Icons.event_rounded),
                      if (m['price'] != null) _pill(_m(m['price'] as num), icon: Icons.payments_outlined),
                      if (m['last_done'] != null) _pill('${tr('mt_last')} ${_date(m['last_done'])}'),
                    ]),
                    if (((m['note'] as String?) ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('${m['note']}', style: const TextStyle(fontSize: 13)),
                    ],
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, children: [
                      if (m['as_pro'] == true && m['status'] == 'pending') ...[
                        FilledButton(onPressed: () => _do(m, 'accept'), child: Text(tr('accept'))),
                        OutlinedButton(onPressed: () => _do(m, 'decline'), child: Text(tr('decline'))),
                      ],
                      if (m['as_pro'] == true && m['status'] == 'active') ...[
                        FilledButton.icon(
                            onPressed: () => _do(m, 'done'),
                            icon: const Icon(Icons.check_rounded, size: 18),
                            label: Text(tr('mt_done'))),
                        if (m['client_phone'] != null)
                          IconButton.filledTonal(
                              onPressed: () => callPhone(context, m['client_phone'] as String?),
                              icon: const Icon(Icons.call_outlined)),
                      ],
                      TextButton(
                          onPressed: () => _do(m, 'cancel'),
                          child: Text(tr('mt_cancel'), style: const TextStyle(color: AppColors.error))),
                    ]),
                  ]),
                ),
            ]);
          }, retry: () async => _reload()),
        ),
      );
}

// ───── Prix fixes réservables ─────

Future<void> bookFixedService(BuildContext context, DbRow pro, DbRow service) async {
  if (supabase.auth.currentUser == null) return;
  final now = DateTime.now();
  final day = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 30)),
      initialDate: now.add(const Duration(days: 1)),
      helpText: '${service['title']}');
  if (day == null || !context.mounted) return;
  List<DateTime> slots = [];
  try {
    final r = await _rows('available_slots', {
      'p_professional': pro['user_id'],
      'p_from': '${day.year}-${_two(day.month)}-${_two(day.day)}',
      'p_days': 1,
      'p_duration': 120,
    });
    slots = [for (final s in r) DateTime.parse('${s['slot_start']}')]
        .where((d) => d.isAfter(DateTime.now().toUtc().add(const Duration(minutes: 30))))
        .toList();
  } catch (_) {}
  if (!context.mounted) return;
  if (slots.isEmpty) {
    showMsg(context, tr('fx_no_slot'), error: true);
    return;
  }
  DateTime? slot;
  final street = TextEditingController();
  final note = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${service['title']}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            Text('${_m(service['price'] as num)}${service['travel_fee'] != null ? ' + ${_m(service['travel_fee'] as num)} ${tr('travel_fee_short')}' : ''}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(tr('fx_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            const SizedBox(height: 12),
            Text(tr('fx_slot'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final s in slots)
                ChoiceChip(
                  label: Text('${_two(s.toLocal().hour)}:${_two(s.toLocal().minute)}'),
                  selected: slot == s,
                  showCheckmark: false,
                  onSelected: (_) => set(() => slot = s),
                ),
            ]),
            const SizedBox(height: 10),
            TextField(controller: street, decoration: InputDecoration(labelText: tr('fx_address'))),
            TextField(
                controller: note, maxLength: 300, decoration: InputDecoration(labelText: tr('kr_note'), hintText: tr('fx_note_hint'))),
            const SizedBox(height: 10),
            AppButton(
                label: tr('fx_book'),
                icon: Icons.event_available_rounded,
                onPressed: slot == null || street.text.trim().length < 3 ? null : () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    ),
  );
  if (ok != true || slot == null || !context.mounted) return;
  final gov = LocationController.i.governorateId ?? (pro['governorate_id'] as num?)?.toInt();
  await _act(
      context,
      () => supabase.rpc('book_fixed_service', params: {
            'p_service': service['id'],
            'p_starts_at': slot!.toUtc().toIso8601String(),
            'p_governorate': gov,
            'p_delegation': LocationController.i.delegationId,
            'p_locality': null,
            'p_address': street.text.trim(),
            'p_note': note.text.trim(),
          }),
      ok: tr('fx_booked'));
}

// ───── Avant / après ─────

class BeforeAfterView extends StatefulWidget {
  final String before;
  final String after;
  const BeforeAfterView({super.key, required this.before, required this.after});
  @override
  State<BeforeAfterView> createState() => _BeforeAfterViewState();
}

class _BeforeAfterViewState extends State<BeforeAfterView> {
  double _x = 0.5;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => GestureDetector(
          onHorizontalDragUpdate: (d) => setState(() => _x = (d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0)),
          onTapDown: (d) => setState(() => _x = (d.localPosition.dx / c.maxWidth).clamp(0.0, 1.0)),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(fit: StackFit.expand, children: [
              Image.network(publicPhotoUrl(widget.after), fit: BoxFit.cover),
              ClipRect(
                clipper: _LeftClip(_x),
                child: Image.network(publicPhotoUrl(widget.before), fit: BoxFit.cover),
              ),
              Positioned(
                left: c.maxWidth * _x - 1.5,
                top: 0,
                bottom: 0,
                child: Container(width: 3, color: Colors.white),
              ),
              Positioned(
                left: c.maxWidth * _x - 18,
                top: 0,
                bottom: 0,
                child: const Center(
                  child: CircleAvatar(
                      radius: 18,
                      backgroundColor: Colors.white,
                      child: Icon(Icons.compare_arrows_rounded, color: Colors.black)),
                ),
              ),
              Positioned(left: 10, top: 10, child: _pill(tr('ba_before'))),
              Positioned(right: 10, top: 10, child: _pill(tr('ba_after'), red: true)),
            ]),
          ),
        ),
      );
}

class _LeftClip extends CustomClipper<Rect> {
  final double x;
  _LeftClip(this.x);
  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width * x, size.height);
  @override
  bool shouldReclip(_LeftClip old) => old.x != x;
}

void showBeforeAfter(BuildContext context, DbRow item) => showDialog(
      context: context,
      builder: (_) => Dialog(
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          BeforeAfterView(before: item['before_path'] as String, after: item['storage_path'] as String),
          if (((item['caption'] as String?) ?? '').isNotEmpty)
            Padding(padding: const EdgeInsets.all(12), child: Text('${item['caption']}')),
        ]),
      ),
    );

/// Pro : ajouter un avant / après (2 photos). Renvoie true si ajouté.
Future<bool> addBeforeAfter(BuildContext context) async {
  showMsg(context, tr('ba_pick_before'));
  final before = await pickAndUploadProPhoto(context, 'portfolio');
  if (before == null || !context.mounted) return false;
  showMsg(context, tr('ba_pick_after'));
  final after = await pickAndUploadProPhoto(context, 'portfolio');
  if (after == null || !context.mounted) {
    await removeProPhotoQuietly(before);
    return false;
  }
  final cap = TextEditingController();
  final caption = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('ba_caption')),
      content: TextField(controller: cap, maxLength: 200, decoration: InputDecoration(hintText: tr('ba_caption_hint'))),
      actions: [FilledButton(onPressed: () => Navigator.pop(ctx, cap.text), child: Text(tr('save')))],
    ),
  );
  if (!context.mounted) return false;
  return _act(
      context,
      () => supabase.from('portfolio_items').insert({
            'user_id': _me,
            'storage_path': after,
            'before_path': before,
            'caption': (caption ?? '').trim().isEmpty ? null : caption!.trim(),
          }),
      ok: tr('ba_added'));
}

// ───── 9adhia (courses d'achats) ─────

class ErrandBox extends StatelessWidget {
  final Map<String, dynamic> job;
  final bool asDriver;
  final Future<void> Function() onChanged;
  const ErrandBox({super.key, required this.job, required this.asDriver, required this.onChanged});

  Future<void> _sendReceipt(BuildContext context) async {
    final amount = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('er_receipt')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('er_receipt_hint')),
          TextField(
            controller: amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('er_receipt_amount'), suffixText: tr('tnd')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('er_receipt_photo'))),
        ],
      ),
    );
    final v = num.tryParse(amount.text.trim().replaceAll(',', '.'));
    if (ok != true || v == null || !context.mounted) return;
    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final f = res?.files.firstOrNull;
    if (f?.bytes == null || !context.mounted) return;
    try {
      final light = await shrinkForUpload(f!.bytes!, 'image/jpeg');
      final path = '${job['id']}/receipt_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await supabase.storage
          .from('delivery-proofs')
          .uploadBinary(path, light.$1, fileOptions: FileOptions(contentType: light.$2));
      await supabase.rpc('delivery_set_receipt', params: {'p_job': job['id'], 'p_amount': v, 'p_photo': path});
      if (context.mounted) showMsg(context, tr('er_receipt_sent'));
      await onChanged();
    } catch (e) {
      if (context.mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _seeReceipt(BuildContext context) async {
    try {
      final url = await supabase.storage.from('delivery-proofs').createSignedUrl('${job['receipt_path']}', 300);
      if (!context.mounted) return;
      showDialog(
          context: context,
          builder: (_) => Dialog(child: ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.network(url))));
    } catch (e) {
      if (context.mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = job['receipt_amount'] as num?;
    final fee = (job['price_offer'] as num?) ?? 0;
    final s = '${job['status']}';
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.softRed, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.shopping_basket_rounded, color: AppColors.red),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('er_badge'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
          if (job['errand_budget'] != null) _pill('${tr('er_budget_short')} ${_m(job['errand_budget'] as num)}'),
        ]),
        const SizedBox(height: 8),
        Text('${job['errand_items'] ?? ''}', style: const TextStyle(height: 1.35)),
        const SizedBox(height: 10),
        if (receipt != null) ...[
          Row(children: [
            Expanded(child: Text(tr('er_receipt_amount'))),
            Text(_m(receipt), style: const TextStyle(fontWeight: FontWeight.w900)),
          ]),
          Row(children: [
            Expanded(child: Text(tr('er_fee'))),
            Text(_m(fee), style: const TextStyle(fontWeight: FontWeight.w900)),
          ]),
          const Divider(),
          Row(children: [
            Expanded(child: Text(tr('er_total'), style: const TextStyle(fontWeight: FontWeight.w900))),
            Text(_m(receipt + fee), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          ]),
          if (job['receipt_path'] != null)
            TextButton.icon(
              onPressed: () => _seeReceipt(context),
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(tr('er_receipt_see')),
            ),
        ] else if (asDriver && (s == 'accepted' || s == 'picked_up'))
          FilledButton.icon(
            onPressed: () => _sendReceipt(context),
            icon: const Icon(Icons.receipt_long_rounded),
            label: Text(tr('er_receipt')),
          )
        else
          Text(tr('er_wait_receipt'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
      ]),
    );
  }
}
