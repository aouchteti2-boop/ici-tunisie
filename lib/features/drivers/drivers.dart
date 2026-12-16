import '../guest/visitor.dart' show GuestBadge;
import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:async';
import 'dart:math' as math;
import '../../core/acting_shop.dart';
import '../calls/calls.dart' show FreeCallButton, InAppMessageButton;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/art.dart';
import '../../core/config.dart';
import '../../core/contact.dart';
import '../../core/doc_pick.dart';
import '../../core/glass.dart';
import '../../core/client_mode.dart';
import '../../core/profile_completion.dart';
import '../../core/home_hero.dart';
import '../../core/image_shrink.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/notif_prompt.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_picker.dart';
import '../geo/location_controller.dart';
import '../map/base_map.dart';
import '../map/user_location.dart';
import 'delivery_maps.dart';
import 'delivery_extras.dart';
import '../plus/quartier_plus.dart' show ErrandBox;
import '../pro/price.dart' show fmtNum;

// =====================================================================================
// Livreurs : annuaire (client / commerçant), demande de course, suivi, et l'espace livreur.
// Toute la logique est côté serveur (migration 065) ; ici on affiche et on appelle les fonctions.
// =====================================================================================

String _money(Object? v) => v == null ? '—' : '${fmtNum(v as num)} ${tr('tnd')}';

String _errText(Object e) => e is PostgrestException ? e.message : tr('error_generic');

/// Livreur : proposer un autre prix au client (prix hybride). Pas pour les commandes boutique (prix fixe).
Future<void> proposeDeliveryPrice(BuildContext context, DbRow j, {VoidCallback? done}) async {
  final base = (j['price_offer'] as num?) ?? 0;
  final c = TextEditingController(text: fmtNum(base + 1));
  final v = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('dof_title')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('dof_hint').replaceAll('{price}', _money(base)), style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
        const SizedBox(height: 12),
        TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(suffixText: tr('tnd')),
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('dof_send'))),
      ],
    ),
  );
  final price = num.tryParse((v ?? '').replaceAll(',', '.').trim());
  if (price == null) return;
  try {
    await supabase.rpc('delivery_make_offer', params: {'p_job': j['id'], 'p_price': price});
    if (context.mounted) showMsg(context, tr('dof_sent'));
    done?.call();
  } catch (e) {
    if (context.mounted) showMsg(context, _errText(e), error: true);
  }
}

/// Demandeur : les contre-offres des livreurs, à accepter en un geste
class DeliveryOffersBox extends StatefulWidget {
  final String jobId;
  final VoidCallback onAccepted;
  const DeliveryOffersBox({super.key, required this.jobId, required this.onAccepted});
  @override
  State<DeliveryOffersBox> createState() => _DeliveryOffersBoxState();
}

class _DeliveryOffersBoxState extends State<DeliveryOffersBox> {
  List<DbRow> _offers = [];
  Timer? _t;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 8), (_) => _load());
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('delivery_offers_list', params: {'p_job': widget.jobId}) as List;
      if (mounted) setState(() => _offers = [for (final o in r) Map<String, dynamic>.from(o as Map)]);
    } catch (_) {}
  }

  Future<void> _accept(DbRow o) async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('delivery_accept_offer', params: {'p_offer': o['id']});
      if (mounted) showMsg(context, tr('dof_accepted'));
      widget.onAccepted();
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
      _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_offers.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(20)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr('dof_list_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 2),
        Text(tr('dof_list_sub'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        for (final o in _offers)
          Builder(builder: (_) {
            final d = o['driver'] is Map ? Map<String, dynamic>.from(o['driver'] as Map) : <String, dynamic>{};
            final name = '${d['name'] ?? ''}';
            return Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                DriverAvatar(d, size: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name, style: const TextStyle(fontWeight: FontWeight.w900)),
                    if (d['rating'] != null)
                      Text('★ ${d['rating']}', style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                  ]),
                ),
                Text(_money(o['price']), style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF1565D8))),
                const SizedBox(width: 8),
                FilledButton(onPressed: _busy ? null : () => _accept(o), child: Text(tr('dof_take'))),
              ]),
            );
          }),
      ]),
    );
  }
}

const vehicles = ['moto', 'voiture', 'velo', 'pied', 'camionnette'];

/// Distance à vol d'oiseau en km
double kmBetween(LatLng a, LatLng b) => const Distance().as(LengthUnit.Meter, a, b) / 1000;

String _two(int v) => v.toString().padLeft(2, '0');
String _when(DateTime d) => '${_two(d.day)}/${_two(d.month)} ${_two(d.hour)}:${_two(d.minute)}';

/// Suivi du livreur en temps réel pendant ses courses en cours :
/// • position GPS en continu, diffusée chaque seconde sur le canal privé « delivery:<course> » (le client voit
///   le livreur bouger en direct) ;
/// • points enregistrés par lots toutes les 5 s (trajet réel, et secours si le temps réel est coupé).
class DriverTracker {
  DriverTracker._();
  static StreamSubscription<Position>? _sub;
  static Timer? _tick, _flush, _refresh;
  static final Map<String, RealtimeChannel> _channels = {};
  static final List<Map<String, dynamic>> _buffer = [];
  static Position? _pos;
  static DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);
  static Position? _lastBuffered;
  static bool get running => _sub != null;

  /// Dernière position connue du livreur (pour sa carte)
  static final last = ValueNotifier<LatLng?>(null);

  /// Position actuelle (sans message d'erreur) : sert à la carte du livreur
  static Future<LatLng?> locate() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 12)));
      return last.value = LatLng(pos.latitude, pos.longitude);
    } catch (_) {
      return null;
    }
  }

  static LocationSettings _settings() {
    if (kIsWeb) return const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 0);
    if (defaultTargetPlatform == TargetPlatform.android) {
      // Service au premier plan : le suivi continue écran verrouillé (notification permanente)
      return AndroidSettings(
          accuracy: LocationAccuracy.best,
          distanceFilter: 0,
          intervalDuration: const Duration(seconds: 1),
          foregroundNotificationConfig: ForegroundNotificationConfig(
            notificationTitle: tr('bg_track_title'),
            notificationText: tr('bg_track_text'),
            enableWakeLock: true,
            setOngoing: true,
          ));
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
          accuracy: LocationAccuracy.bestForNavigation,
          distanceFilter: 0,
          activityType: ActivityType.automotiveNavigation,
          pauseLocationUpdatesAutomatically: false);
    }
    return const LocationSettings(accuracy: LocationAccuracy.best, distanceFilter: 0);
  }

  static Future<void> start() async {
    if (_sub != null) return;
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return;
    } catch (_) {
      return;
    }
    if (_sub != null) return;
    await _refreshJobs();
    if (_channels.isEmpty) return;
    _sub = Geolocator.getPositionStream(locationSettings: _settings()).listen(_onPos, onError: (_) {});
    // Chaque seconde : diffuser la dernière position (même à l'arrêt, le client voit que c'est « en direct »)
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_pos != null && DateTime.now().difference(_lastSent) >= const Duration(milliseconds: 950)) _broadcast();
    });
    _flush = Timer.periodic(const Duration(seconds: 5), (_) => _flushNow());
    _refresh = Timer.periodic(const Duration(seconds: 30), (_) => _refreshJobs());
  }

  static void stop() {
    _sub?.cancel();
    _sub = null;
    _tick?.cancel();
    _flush?.cancel();
    _refresh?.cancel();
    _tick = _flush = _refresh = null;
    for (final c in _channels.values) {
      supabase.removeChannel(c);
    }
    _channels.clear();
    _buffer.clear();
  }

  static void _onPos(Position p) {
    _pos = p;
    last.value = LatLng(p.latitude, p.longitude);
    if (DateTime.now().difference(_lastSent) >= const Duration(milliseconds: 900)) _broadcast();
    // Trajet enregistré : un point tous les 4 m (ou toutes les 5 s à l'arrêt)
    final b = _lastBuffered;
    final moved = b == null ? 999.0 : Geolocator.distanceBetween(b.latitude, b.longitude, p.latitude, p.longitude);
    if (b == null || moved >= 4 || p.timestamp.difference(b.timestamp).inSeconds >= 5) {
      _lastBuffered = p;
      _buffer.add({
        'lat': p.latitude,
        'lng': p.longitude,
        'h': p.heading.isFinite && p.heading >= 0 ? p.heading : null,
        's': p.speed.isFinite && p.speed >= 0 ? p.speed : null,
        't': p.timestamp.toUtc().toIso8601String(),
      });
      if (_buffer.length > 600) _buffer.removeRange(0, _buffer.length - 600);
    }
  }

  static void _broadcast() {
    final p = _pos;
    if (p == null) return;
    _lastSent = DateTime.now();
    final payload = {
      'lat': p.latitude,
      'lng': p.longitude,
      'h': p.heading.isFinite && p.heading >= 0 ? p.heading : null,
      's': p.speed.isFinite && p.speed >= 0 ? p.speed : null,
      't': DateTime.now().toUtc().millisecondsSinceEpoch,
    };
    for (final c in _channels.values) {
      c.sendBroadcastMessage(event: 'pos', payload: payload).catchError((_) => ChannelResponse.error);
    }
  }

  static Future<void> _flushNow() async {
    if (_buffer.isEmpty || _channels.isEmpty) return;
    final points = List<Map<String, dynamic>>.from(_buffer);
    _buffer.clear();
    for (final id in _channels.keys.toList()) {
      try {
        final n = await supabase.rpc('delivery_track_push', params: {'p_job': id, 'p_points': points});
        if (n == -1) _close(id);
      } catch (_) {
        // pas de réseau : on garde les points pour le prochain envoi
        if (_buffer.length < 600) _buffer.insertAll(0, points);
        return;
      }
    }
    if (_channels.isEmpty) stop();
  }

  static void _close(String id) {
    final c = _channels.remove(id);
    if (c != null) supabase.removeChannel(c);
  }

  static Future<void> _refreshJobs() async {
    try {
      final r = await supabase.rpc('driver_active_jobs');
      final ids = (r as List? ?? const []).map((e) => '$e').toSet();
      for (final id in _channels.keys.where((k) => !ids.contains(k)).toList()) {
        _close(id);
      }
      for (final id in ids.where((k) => !_channels.containsKey(k))) {
        _channels[id] = supabase
            .channel('delivery:$id', opts: const RealtimeChannelConfig(private: true))
            .subscribe();
      }
      if (ids.isEmpty && _sub != null) stop();
    } catch (_) {}
  }
}

/// Choisir un point sur la carte (épingle au centre, comme Uber / Google Maps)
class MapPointPicker extends StatefulWidget {
  final String title;
  final LatLng? initial;
  const MapPointPicker({super.key, required this.title, this.initial});
  @override
  State<MapPointPicker> createState() => _MapPointPickerState();
}

class _MapPointPickerState extends State<MapPointPicker> {
  final _map = MapController();
  late LatLng _center = widget.initial ?? tunisiaCenter;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    if (widget.initial == null) {
      LocationController.i.center().then((c) {
        if (c != null && mounted) {
          setState(() => _center = c);
          if (_ready) _map.move(c, 15);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(widget.title)),
        body: Stack(children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: widget.initial == null ? 13 : 16,
              onMapReady: () => _ready = true,
              onPositionChanged: (cam, _) => _center = cam.center,
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
            ),
            children: const [BaseMapLayer()],
          ),
          const IgnorePointer(
            child: Center(
              child: Padding(
                padding: EdgeInsets.only(bottom: 40),
                child: Icon(Icons.location_on, size: 48, color: AppColors.red),
              ),
            ),
          ),
          Positioned(
            right: 14,
            top: 14,
            child: FloatingActionButton.small(
              heroTag: 'me',
              onPressed: () async {
                final me = await getUserLocation(context);
                if (me != null) {
                  _center = me;
                  _map.move(me, 17);
                }
              },
              child: const Icon(Icons.my_location_rounded),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: SafeArea(
              child: AppButton(label: tr('dj_use_point'), icon: Icons.check_rounded, onPressed: () => Navigator.pop(context, _center)),
            ),
          ),
          const Positioned(left: 0, right: 0, bottom: 90, child: MapCredit()),
        ]),
      );
}

LatLng? _ll(Object? lat, Object? lng) =>
    lat is num && lng is num ? LatLng(lat.toDouble(), lng.toDouble()) : null;

IconData vehicleIcon(String? v) => switch (v) {
      'voiture' => Icons.directions_car_outlined,
      'velo' => Icons.pedal_bike_outlined,
      'pied' => Icons.directions_walk_outlined,
      'camionnette' => Icons.local_shipping_outlined,
      _ => Icons.two_wheeler_outlined,
    };

String vehicleLabel(String? v) => tr('veh_${v ?? 'moto'}');

/// Niveau du livreur : Nouveau / Bronze / Argent / Or (selon livraisons et notes)
Widget levelBadge(String? level, {bool big = false}) {
  final l = level ?? 'new';
  final c = switch (l) {
    'gold' => const Color(0xFFC9A227),
    'silver' => const Color(0xFF8E8E93),
    'bronze' => const Color(0xFFA0522D),
    _ => const Color(0xFF1A73E8),
  };
  return Container(
    padding: EdgeInsets.symmetric(horizontal: big ? 10 : 7, vertical: big ? 4 : 2),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(l == 'new' ? Icons.fiber_new_rounded : Icons.military_tech_rounded, size: big ? 18 : 14, color: c),
      const SizedBox(width: 3),
      Text(tr('lvl_$l'), style: TextStyle(fontSize: big ? 13 : 11, fontWeight: FontWeight.w800, color: c)),
    ]),
  );
}

/// Statut affiché d'une course
String jobStatusLabel(String s) => tr('dj_$s');

Color jobStatusColor(String s) => switch (s) {
      'pending' => AppColors.warning,
      'accepted' || 'picked_up' => AppColors.accent,
      'delivered' => AppColors.accent,
      _ => AppColors.textSecondary,
    };

// ------------------------------------------------------------------ Carte d'un livreur
class DriverAvatar extends StatelessWidget {
  final DbRow d;
  final double size;
  const DriverAvatar(this.d, {super.key, this.size = 52});
  @override
  Widget build(BuildContext context) {
    final name = (d['name'] as String?)?.trim() ?? '';
    final online = d['is_online'] == true;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(clipBehavior: Clip.none, children: [
        Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(size * 0.3)),
          child: name.isEmpty
              ? Icon(vehicleIcon(d['vehicle'] as String?), color: AppColors.text)
              : Text(name.characters.first.toUpperCase(),
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: size * 0.4, color: AppColors.text)),
        ),
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            width: size * 0.42,
            height: size * 0.42,
            decoration: BoxDecoration(
              color: AppColors.card,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: Icon(vehicleIcon(d['vehicle'] as String?), size: size * 0.24, color: AppColors.text),
          ),
        ),
        if (online)
          Positioned(
            right: -1,
            top: -1,
            child: Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                  color: const Color(0xFF34C759), shape: BoxShape.circle, border: Border.all(color: AppColors.card, width: 2)),
            ),
          ),
      ]),
    );
  }
}

class _DriverTile extends StatelessWidget {
  final DbRow d;
  final VoidCallback onRequest;
  const _DriverTile({required this.d, required this.onRequest});

  @override
  Widget build(BuildContext context) {
    final rating = d['rating'];
    final online = d['is_online'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => Navigator.push(
              context, LenaRoute(builder: (_) => DriverPublicScreen(driverId: d['user_id'] as String))),
          child: Row(children: [
            DriverAvatar(d),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text((d['name'] as String?) ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.verified_outlined, size: 16),
                  const SizedBox(width: 6),
                  levelBadge(d['level'] as String?),
                ]),
                const SizedBox(height: 2),
                Text(
                  [
                    vehicleLabel(d['vehicle'] as String?),
                    if (rating != null) '★ $rating (${d['rating_count']})',
                    '${d['done_count'] ?? 0} ${tr('drv_deliveries')}',
                  ].join(' · '),
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: online ? const Color(0x2234C759) : AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(online ? tr('drv_online') : tr('drv_offline'),
                        style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: online ? const Color(0xFF248A3D) : AppColors.textSecondary)),
                  ),
                  const SizedBox(width: 8),
                  if (d['base_price'] != null)
                    Text('${tr('drv_from')} ${_money(d['base_price'])}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                ]),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => callPhone(context, d['phone'] as String?),
              icon: const Icon(Icons.call_outlined, size: 18),
              label: Text(tr('call')),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => openWhatsApp(context, d['phone'] as String?),
              icon: const Icon(Icons.chat_outlined, size: 18),
              label: const Text('WhatsApp'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: FilledButton(
              onPressed: onRequest,
              child: FittedBox(child: Text(tr('drv_request'))),
            ),
          ),
        ]),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Annuaire (client / commerçant)
class DriversScreen extends StatefulWidget {
  /// Commande d'un commerçant à faire livrer (adresse de départ / d'arrivée pré-remplies)
  final String? orderId;
  final String? pickup;
  final String? dropoff;
  final String? details;
  const DriversScreen({super.key, this.orderId, this.pickup, this.dropoff, this.details});
  @override
  State<DriversScreen> createState() => _DriversScreenState();
}

class _DriversScreenState extends State<DriversScreen> {
  List<DbRow>? _list;
  bool _onlineOnly = false;

  @override
  void initState() {
    super.initState();
    LocationController.i.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    LocationController.i.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await supabase.rpc('drivers_near', params: {
        'p_gov': LocationController.i.governorateId,
        'p_deleg': LocationController.i.delegationId,
      });
      if (mounted) setState(() => _list = [for (final r in res as List) Map<String, dynamic>.from(r as Map)]);
    } catch (e) {
      if (mounted) {
        setState(() => _list = []);
        showMsg(context, _errText(e), error: true);
      }
    }
  }

  Future<void> _request(DbRow? driver) async {
    final ok = await Navigator.push<bool>(
      context,
      LenaRoute(
        builder: (_) => DeliveryRequestScreen(
          driver: driver,
          orderId: widget.orderId,
          pickup: widget.pickup,
          dropoff: widget.dropoff,
          details: widget.details,
        ),
      ),
    );
    if (ok == true && mounted && widget.orderId != null) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final all = _list;
    final list = all == null ? null : (_onlineOnly ? all.where((d) => d['is_online'] == true).toList() : all);
    final online = all?.where((d) => d['is_online'] == true).length ?? 0;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('drv_title')), actions: [
        IconButton(
          tooltip: tr('dj_mine'),
          icon: const Icon(Icons.receipt_long_outlined),
          onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => const MyDeliveriesScreen())),
        ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
          const LocationChip(),
          const SizedBox(height: 12),
          // Demande à tous les livreurs en ligne de la zone
          Material(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: () => _request(null),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  const Icon(Icons.campaign_outlined, color: AppColors.onAccent, size: 30),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('drv_broadcast'),
                          style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w900, fontSize: 15.5)),
                      const SizedBox(height: 2),
                      Text('${tr('drv_broadcast_sub')} ($online ${tr('drv_online').toLowerCase()})',
                          style: TextStyle(color: AppColors.onAccent.withValues(alpha: 0.8), fontSize: 12.5)),
                    ]),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: AppColors.onAccent),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: Text(tr('drv_near'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            ),
            FilterChip(
              label: Text(tr('drv_online_only')),
              selected: _onlineOnly,
              onSelected: (v) => setState(() => _onlineOnly = v),
            ),
          ]),
          const SizedBox(height: 10),
          if (list == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (list.isEmpty)
            EmptyState(icon: Icons.two_wheeler_outlined, message: tr('drv_none'))
          else
            for (final d in list) _DriverTile(d: d, onRequest: () => _request(d)),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Fiche publique + avis
class DriverPublicScreen extends StatefulWidget {
  final String driverId;
  const DriverPublicScreen({super.key, required this.driverId});
  @override
  State<DriverPublicScreen> createState() => _DriverPublicScreenState();
}

class _DriverPublicScreenState extends State<DriverPublicScreen> {
  DbRow? _d;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    supabase.rpc('driver_public', params: {'p_driver': widget.driverId}).then((r) {
      if (mounted) setState(() { _d = r == null ? null : Map<String, dynamic>.from(r as Map); _loaded = true; });
    }).catchError((_) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('drv_profile'))),
      body: !_loaded
          ? const Center(child: CircularProgressIndicator())
          : d == null
              ? EmptyState(icon: Icons.two_wheeler_outlined, message: tr('drv_unavailable'))
              : ListView(padding: const EdgeInsets.all(20), children: [
                  Row(children: [
                    DriverAvatar(d, size: 72),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text((d['name'] as String?) ?? '', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        levelBadge(d['level'] as String?, big: true),
                        Text('${vehicleLabel(d['vehicle'] as String?)} · ${d['delegation'] ?? d['governorate'] ?? ''}',
                            style: TextStyle(color: AppColors.textSecondary)),
                        if (d['rating'] != null)
                          Text('★ ${d['rating']} · ${d['rating_count']} ${tr('reviews')}',
                              style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ]),
                  if (((d['bio'] as String?) ?? '').isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(d['bio'] as String),
                  ],
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(
                        child: OutlinedButton.icon(
                            onPressed: () => callPhone(context, d['phone'] as String?),
                            icon: const Icon(Icons.call_outlined),
                            label: Text(tr('call')))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: FilledButton.icon(
                            onPressed: () => Navigator.push(context,
                                LenaRoute(builder: (_) => DeliveryRequestScreen(driver: d))),
                            icon: const Icon(Icons.send_outlined),
                            label: Text(tr('drv_request')))),
                  ]),
                  const SizedBox(height: 22),
                  Text(tr('reviews'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  if ((d['reviews'] as List? ?? []).isEmpty)
                    Text(tr('no_reviews'), style: TextStyle(color: AppColors.textSecondary))
                  else
                    for (final r in d['reviews'] as List)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${'★' * ((r['rating'] as num?)?.toInt() ?? 0)}  ${r['author'] ?? ''}'),
                        subtitle: ((r['comment'] as String?) ?? '').isEmpty ? null : Text(r['comment'] as String),
                      ),
                ]),
    );
  }
}

// ------------------------------------------------------------------ Demander une course
class DeliveryRequestScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_delivery';

  final DbRow? driver;
  final String? orderId;
  final String? pickup;
  final String? dropoff;
  final String? details;

  /// Course « 9adhia » : le livreur achète la liste puis livre.
  final bool errand;
  const DeliveryRequestScreen(
      {super.key, this.driver, this.orderId, this.pickup, this.dropoff, this.details, this.errand = false});
  @override
  State<DeliveryRequestScreen> createState() => _DeliveryRequestScreenState();
}

class _DeliveryRequestScreenState extends State<DeliveryRequestScreen> {
  final _form = GlobalKey<FormState>();
  late final _pickup = TextEditingController(text: widget.pickup ?? '');
  late final _dropoff = TextEditingController(text: widget.dropoff ?? '');
  late final _details = TextEditingController(text: widget.details ?? '');
  late final _price = TextEditingController(
      text: widget.driver?['base_price'] == null ? '' : fmtNum(widget.driver!['base_price'] as num));
  final _phone = TextEditingController();
  late bool _errand = widget.errand;
  final _errandItems = TextEditingController();
  final _budget = TextEditingController();
  bool _busy = false;
  LatLng? _pickPos;
  LatLng? _dropPos;
  DateTime? _later;
  Map<String, dynamic> _pricing = const {'base': 3, 'per_km': 0.8};

  @override
  void initState() {
    super.initState();
    supabase.rpc('delivery_pricing').then((r) {
      if (r is Map && mounted) setState(() => _pricing = Map<String, dynamic>.from(r));
    }).catchError((_) {});
  }

  double? get _km => _pickPos != null && _dropPos != null ? kmBetween(_pickPos!, _dropPos!) : null;

  /// Prix conseillé : prix de base (du livreur, sinon Houmti) + prix au km, arrondi au 0,5 DT
  double? get _suggested {
    final km = _km;
    if (km == null) return null;
    final base = (widget.driver?['base_price'] as num?)?.toDouble() ?? (_pricing['base'] as num? ?? 3).toDouble();
    final perKm = (_pricing['per_km'] as num? ?? 0.8).toDouble();
    final v = ((base + perKm * km) * 10).round() / 10;
    return math.max((_pricing['min'] as num? ?? 3).toDouble(), v);
  }

  Future<void> _pick(bool pickup) async {
    final p = await Navigator.push<LatLng>(
      context,
      LenaRoute(
          builder: (_) => MapPointPicker(
              title: pickup ? tr('dj_pickup') : tr('dj_dropoff'), initial: pickup ? _pickPos : _dropPos)),
    );
    if (p == null || !mounted) return;
    setState(() => pickup ? _pickPos = p : _dropPos = p);
    final sug = _suggested;
    if (sug != null && _price.text.trim().isEmpty) _price.text = fmtNum(sug);
  }

  Future<void> _pickLater() async {
    final now = DateTime.now();
    final d = await showDatePicker(
        context: context, firstDate: now, lastDate: now.add(const Duration(days: 14)), initialDate: _later ?? now);
    if (d == null || !mounted) return;
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay.fromDateTime(_later ?? now.add(const Duration(hours: 1))));
    if (t == null) return;
    final when = DateTime(d.year, d.month, d.day, t.hour, t.minute);
    if (when.isBefore(now.add(const Duration(minutes: 15)))) {
      if (mounted) showMsg(context, tr('dj_later_soon'), error: true);
      return;
    }
    setState(() => _later = when);
  }

  /// Mes adresses enregistrées (Profil → Mes adresses) : texte + point sur la carte en un geste
  Future<void> _fromSaved(bool pickup) async {
    List<DbRow> list = [];
    try {
      final r = await supabase
          .from('addresses')
          .select()
          .eq('user_id', myUid)
          .order('is_default', ascending: false);
      list = List<DbRow>.from(r);
    } catch (_) {}
    if (!mounted) return;
    if (list.isEmpty) {
      showMsg(context, tr('dj_no_saved'));
      return;
    }
    final a = await showModalBottomSheet<DbRow>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(12, 0, 12, 20), children: [
        for (final a in list)
          ListTile(
            leading: Icon(a['is_default'] == true ? Icons.home_outlined : Icons.place_outlined),
            title: Text((a['label'] as String?) ?? ''),
            subtitle: Text([a['street'], a['locality']].where((x) => x != null && '$x'.isNotEmpty).join(', ')),
            onTap: () => Navigator.pop(ctx, a),
          ),
      ]),
    );
    if (a == null || !mounted) return;
    final text = [a['label'], a['street'], a['locality'], a['complement']]
        .where((x) => x != null && '$x'.trim().isNotEmpty)
        .join(', ');
    final pos = _ll(a['latitude'], a['longitude']);
    setState(() {
      if (pickup) {
        _pickup.text = text;
        if (pos != null) _pickPos = pos;
      } else {
        _dropoff.text = text;
        if (pos != null) _dropPos = pos;
      }
    });
    final sug = _suggested;
    if (sug != null && _price.text.trim().isEmpty) _price.text = fmtNum(sug);
  }

  Widget _mapBtn(bool pickup) {
    final set = pickup ? _pickPos != null : _dropPos != null;
    return Row(children: [
      TextButton.icon(
        onPressed: () => _pick(pickup),
        icon: Icon(set ? Icons.check_circle_rounded : Icons.map_outlined, size: 18),
        label: Text(set ? tr('dj_on_map_set') : tr('dj_on_map')),
      ),
      TextButton.icon(
        onPressed: () => _fromSaved(pickup),
        icon: const Icon(Icons.bookmark_outline_rounded, size: 18),
        label: Text(tr('dj_saved')),
      ),
    ]);
  }

  @override
  void dispose() {
    for (final c in [_pickup, _dropoff, _details, _price, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    final gov = LocationController.i.governorateId;
    if (widget.driver == null && gov == null) {
      showMsg(context, tr('choose_zone'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final id = await supabase.rpc('delivery_create', params: {
        'p_driver': widget.driver?['user_id'],
        'p_gov': gov,
        'p_deleg': LocationController.i.delegationId,
        'p_pickup': _pickup.text.trim(),
        'p_dropoff': _dropoff.text.trim(),
        'p_details': _details.text.trim(),
        'p_price': num.tryParse(_price.text.trim().replaceAll(',', '.')),
        'p_phone': _phone.text.trim(),
        'p_order': widget.orderId,
        'p_pickup_lat': _pickPos?.latitude,
        'p_pickup_lng': _pickPos?.longitude,
        'p_drop_lat': _dropPos?.latitude,
        'p_drop_lng': _dropPos?.longitude,
        'p_scheduled_at': _later?.toUtc().toIso8601String(),
      });
      if (_errand && id is String) {
        await supabase.rpc('delivery_set_errand', params: {
          'p_job': id,
          'p_items': _errandItems.text.trim(),
          'p_budget': num.tryParse(_budget.text.trim().replaceAll(',', '.')),
        });
      }
      if (!mounted) return;
      showMsg(context, widget.driver == null ? tr('dj_sent_all') : tr('dj_sent'));
      Navigator.pop(context, true);
      Navigator.push(context, LenaRoute(builder: (_) => DeliveryDetailScreen(jobId: id as String)));
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Prix : boutons − / + par 0,5 DT
  void _bump(double step) {
    final cur = double.tryParse(_price.text.trim().replaceAll(',', '.')) ?? _suggested ?? 3;
    final v = math.max(1.0, ((cur + step) * 2).round() / 2);
    setState(() => _price.text = fmtNum(v));
  }

  Widget _pointRow({required bool pickup}) {
    const blue = Color(0xFF1565D8), orange = Color(0xFFF2551D);
    final set = pickup ? _pickPos != null : _dropPos != null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 4, 4),
      child: Row(children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: pickup ? blue : orange, shape: BoxShape.circle),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextFormField(
            controller: pickup ? _pickup : _dropoff,
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              isDense: true,
              labelText: tr(pickup ? 'dj_pickup' : 'dj_dropoff'),
            ),
            validator: (v) => (v ?? '').trim().length < 3 ? tr('required') : null,
          ),
        ),
        IconButton(
          tooltip: tr('dj_saved'),
          onPressed: () => _fromSaved(pickup),
          icon: Icon(Icons.bookmark_outline_rounded, color: AppColors.textSecondary),
        ),
        IconButton(
          tooltip: tr('dj_on_map'),
          onPressed: () => _pick(pickup),
          icon: Icon(set ? Icons.check_circle_rounded : Icons.map_outlined, color: set ? const Color(0xFF16A34A) : blue),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF1565D8), orange = Color(0xFFF2551D), ink = Color(0xFF0B1F3A);
    final d = widget.driver;
    final card = BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(20),
      boxShadow: [BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 14, offset: const Offset(0, 4))],
    );
    Widget kind(bool errand, IconData icon, String label) {
      final sel = _errand == errand;
      return Expanded(
        child: GestureDetector(
          onTap: () {
            tapFeedback();
            setState(() => _errand = errand);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
            decoration: BoxDecoration(
              color: sel ? blue.withValues(alpha: 0.08) : AppColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: sel ? blue : AppColors.border, width: sel ? 2 : 1.5),
            ),
            child: Column(children: [
              Icon(icon, color: sel ? blue : AppColors.textSecondary),
              const SizedBox(height: 4),
              Text(label, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: sel ? blue : AppColors.text)),
            ]),
          ),
        ),
      );
    }

    final km = _km;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr(widget.orderId != null ? 'dj_new' : (_errand ? 'ch_errand' : 'ch_send')))),
      body: Form(
        key: _form,
        child: ListView(padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 8, 16, 32), children: [
          // 1) Les livreurs en ligne autour (ou le livreur choisi)
          if (d == null && widget.orderId == null)
            OnlineDriversMap(around: _pickPos)
          else if (d != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(12),
              decoration: card,
              child: Row(children: [
                DriverAvatar(d, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('${tr('dj_to_driver')} ${d['name'] ?? ''}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                ),
              ]),
            ),
          // 2) Envoyer un objet / Acheter pour moi
          if (widget.orderId == null) ...[
            Row(children: [
              kind(false, Icons.send_rounded, tr('ch_send')),
              const SizedBox(width: 10),
              kind(true, Icons.shopping_cart_rounded, tr('ch_errand')),
            ]),
            const SizedBox(height: 14),
          ],
          // 3) Départ → Arrivée
          Container(
            decoration: card,
            child: Column(children: [
              _pointRow(pickup: true),
              Padding(padding: const EdgeInsetsDirectional.only(start: 38), child: Divider(height: 1, color: AppColors.border)),
              _pointRow(pickup: false),
            ]),
          ),
          // 4) Acheter pour moi : quoi et quel budget
          if (_errand) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
              decoration: card,
              child: Column(children: [
                TextFormField(
                  controller: _errandItems,
                  maxLines: 4,
                  minLines: 2,
                  maxLength: 1500,
                  decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      labelText: tr('er_items'),
                      hintText: tr('er_items_hint')),
                  validator: (v) => _errand && (v ?? '').trim().length < 3 ? tr('required') : null,
                ),
                TextFormField(
                  controller: _budget,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                      labelText: tr('er_budget'), suffixText: tr('tnd'), prefixIcon: const Icon(Icons.shopping_basket_outlined, size: 20)),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          // 5) Le prix : conseillé par Lena, − / + pour l'ajuster
          Container(
            padding: const EdgeInsets.all(14),
            decoration: card,
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(km == null ? tr('dj_price') : '${tr('dj_suggested')} · ${km.toStringAsFixed(1)} km',
                      style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                  TextFormField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: blue),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      filled: false,
                      isDense: true,
                      hintText: km == null ? tr('dj_price_hint_map') : null,
                      hintStyle: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                      suffixText: tr('tnd'),
                    ),
                    validator: (v) {
                      final t = (v ?? '').trim().replaceAll(',', '.');
                      if (t.isEmpty) return _pickPos != null && _dropPos != null ? null : tr('dj_price_required');
                      final n = num.tryParse(t);
                      return n == null || n <= 0 ? tr('invalid_price') : null;
                    },
                  ),
                ]),
              ),
              IconButton.outlined(onPressed: () => _bump(-0.5), icon: const Icon(Icons.remove_rounded)),
              const SizedBox(width: 6),
              IconButton.filled(
                style: IconButton.styleFrom(backgroundColor: blue, foregroundColor: Colors.white),
                onPressed: () => _bump(0.5),
                icon: const Icon(Icons.add_rounded),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
            child: Text(tr('dj_price_tip'), style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ),
          const SizedBox(height: 10),
          // 6) Le reste, rangé : détails, téléphone, plus tard
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 6),
              childrenPadding: EdgeInsets.zero,
              title: Text(_later == null ? tr('dj_more') : '${tr('dj_more')} · ${_when(_later!)}',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
              children: [
                TextFormField(
                  controller: _details,
                  maxLines: 3,
                  maxLength: 600,
                  decoration: InputDecoration(labelText: tr('dj_details'), hintText: tr('dj_details_hint')),
                ),
                TextFormField(
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                      labelText: tr('dj_phone'), hintText: tr('dj_phone_hint'), prefixIcon: const Icon(Icons.call_outlined, size: 20)),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(value: false, icon: const Icon(Icons.bolt_rounded), label: Text(tr('dj_now'))),
                    ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.schedule_rounded),
                        label: Text(_later == null ? tr('dj_later') : _when(_later!))),
                  ],
                  selected: {_later != null},
                  onSelectionChanged: (v) {
                    if (v.first) {
                      _pickLater();
                    } else {
                      setState(() => _later = null);
                    }
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // 7) Un seul gros bouton
          SizedBox(
            height: 56,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: orange,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              onPressed: _busy ? null : _send,
              icon: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded),
              label: Text(d == null ? tr('dj_find') : tr('dj_send')),
            ),
          ),
          const SizedBox(height: 10),
          Text(tr('dj_cash_note'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Liste des courses
Future<List<DbRow>> _myDeliveries() async {
  final res = await supabase.rpc('my_deliveries');
  return [for (final r in res as List) Map<String, dynamic>.from(r as Map)];
}

class _JobCard extends StatelessWidget {
  final DbRow j;
  final VoidCallback? onChanged;
  final Widget? trailing;
  const _JobCard({required this.j, this.onChanged, this.trailing});

  @override
  Widget build(BuildContext context) {
    final s = (j['shown_status'] as String?) ?? (j['status'] as String);
    final asDriver = j['mine_as_driver'] == true;
    final who = asDriver
        ? ((j['shop_name'] as String?) ?? (j['requester_name'] as String?) ?? '')
        : ((j['driver'] as Map?)?['name'] as String? ?? tr('dj_waiting_driver'));
    final created = DateTime.tryParse('${j['created_at']}')?.toLocal();
    final rr = (j['requester_rating'] as Map?)?['rating'];
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () async {
          await Navigator.push(
              context, LenaRoute(builder: (_) => DeliveryDetailScreen(jobId: j['id'] as String)));
          onChanged?.call();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              StatusBadge(label: jobStatusLabel(s), color: jobStatusColor(s)),
              if (j['direct'] == true && asDriver) ...[
                const SizedBox(width: 6),
                StatusBadge(label: tr('dj_for_you'), color: AppColors.red),
              ],
              const Spacer(),
              if (j['price_offer'] != null)
                Text(_money(j['price_offer']), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ]),
            const SizedBox(height: 10),
            _Route(pickup: j['pickup_address'] as String? ?? '', dropoff: j['dropoff_address'] as String? ?? ''),
            if (j['nearest'] == true || j['dist_m'] != null) ...[
              const SizedBox(height: 8),
              Text(
                  [
                    if (j['dist_m'] != null)
                      '📍 ${(j['dist_m'] as num) >= 1000 ? '${((j['dist_m'] as num) / 1000).toStringAsFixed(1)} km' : '${j['dist_m']} m'} ${tr('dispatch_from_you')}',
                    if (j['nearest'] == true) '⚡ ${tr('dispatch_nearest')}',
                  ].join(' · '),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
            ],
            if (j['errand'] == true) ...[
              const SizedBox(height: 8),
              Text('🛒 ${tr('er_badge')} : ${j['errand_items'] ?? ''}',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            ],
            const SizedBox(height: 8),
            Row(children: [
              Icon(asDriver ? Icons.person_outline : Icons.two_wheeler_outlined, size: 16, color: AppColors.textSecondary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                    [who, if (j['order_number'] != null) '#${j['order_number']}'].join(' · '),
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
              ),
              if (created != null)
                Text(
                    '${created.day.toString().padLeft(2, '0')}/${created.month.toString().padLeft(2, '0')} '
                    '${created.hour.toString().padLeft(2, '0')}:${created.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ]),
            if (j['scheduled_at'] != null || j['distance_km'] != null || (asDriver && rr != null))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 6, children: [
                  if (j['scheduled_at'] != null)
                    _mini(Icons.schedule_rounded,
                        '${tr('dj_planned')} ${_when(DateTime.parse('${j['scheduled_at']}').toLocal())}'),
                  if (j['distance_km'] != null) _mini(Icons.route_outlined, '${j['distance_km']} km'),
                  if (asDriver && rr != null) _mini(Icons.star_rounded, '$rr ${tr('dj_client_rating')}'),
                ]),
              ),
            if (trailing != null) ...[const SizedBox(height: 12), trailing!],
          ]),
        ),
      ),
    );
  }
}

Widget _mini(IconData i, String t) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(i, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(t, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
      ]),
    );

class _Route extends StatelessWidget {
  final String pickup;
  final String dropoff;
  const _Route({required this.pickup, required this.dropoff});
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Column(children: [
          const SizedBox(height: 3),
          Icon(Icons.trip_origin_rounded, size: 14, color: AppColors.text),
          Container(width: 2, height: 18, color: AppColors.border),
          const Icon(Icons.location_on, size: 16, color: AppColors.red),
        ]),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(pickup, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 12),
            Text(dropoff, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        ),
      ]);
}

/// « Mes courses » côté client / commerçant
class MyDeliveriesScreen extends StatefulWidget {
  const MyDeliveriesScreen({super.key});
  @override
  State<MyDeliveriesScreen> createState() => _MyDeliveriesScreenState();
}

class _MyDeliveriesScreenState extends State<MyDeliveriesScreen> {
  List<DbRow>? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await _myDeliveries();
      if (mounted) setState(() => _list = l.where((j) => j['mine_as_requester'] == true).toList());
    } catch (e) {
      if (mounted) setState(() => _list = []);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('dj_mine'))),
        body: RefreshIndicator(
          onRefresh: _load,
          child: _list == null
              ? const Center(child: CircularProgressIndicator())
              : _list!.isEmpty
                  ? ListView(children: [EmptyState(icon: Icons.two_wheeler_outlined, message: tr('dj_none'))])
                  : ListView(padding: const EdgeInsets.all(16), children: [
                      for (final j in _list!) _JobCard(j: j, onChanged: _load),
                    ]),
        ),
      );
}

// ------------------------------------------------------------------ Détail d'une course
class DeliveryDetailScreen extends StatefulWidget {
  final String jobId;
  const DeliveryDetailScreen({super.key, required this.jobId});
  @override
  State<DeliveryDetailScreen> createState() => _DeliveryDetailScreenState();
}

class _DeliveryDetailScreenState extends State<DeliveryDetailScreen> {
  DbRow? _j;
  bool _loaded = false;
  bool _busy = false;
  Timer? _timer;

  /// Client / commerçant : position du livreur chaque seconde + trajet réel
  LiveTrack? _live;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    final l = _live;
    _live = null;
    // après que la carte a retiré son écouteur
    WidgetsBinding.instance.addPostFrameCallback((_) => l?.dispose());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('delivery_get', params: {'p_job': widget.jobId});
      final j = r == null ? null : Map<String, dynamic>.from(r as Map);
      final moving = j != null && (j['status'] == 'accepted' || j['status'] == 'picked_up');
      if (j != null && j['mine_as_driver'] != true && moving && _live == null) {
        _live = LiveTrack(widget.jobId)..start();
      } else if (!moving && _live != null) {
        final l = _live;
        _live = null;
        WidgetsBinding.instance.addPostFrameCallback((_) => l?.dispose());
      }
      // Livreur pendant la course : sa position est envoyée au client toutes les 20 s
      if (j != null && j['mine_as_driver'] == true && (j['status'] == 'accepted' || j['status'] == 'picked_up')) {
        DriverTracker.start();
      }
      if (mounted) setState(() { _j = j; _loaded = true; });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  /// « Livré » : le destinataire donne son code à 4 chiffres (ou le livreur ajoute une photo)
  Future<void> _deliver() async {
    final code = TextEditingController();
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('dj_code_title')),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('dj_code_ask')),
          const SizedBox(height: 12),
          TextField(
            controller: code,
            autofocus: true,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 10),
          ),
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, 'photo'),
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(tr('dj_proof_photo')),
          ),
          TextButton.icon(
            onPressed: () => Navigator.pop(ctx, 'sign'),
            icon: const Icon(Icons.draw_outlined),
            label: Text(tr('dj_proof_sign')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('back'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, 'code'), child: Text(tr('dj_mark_delivered'))),
        ],
      ),
    );
    if (choice == null) return;
    String? proof;
    if (choice == 'sign') {
      final png = await captureSignature(context);
      if (png == null || !mounted) return;
      setState(() => _busy = true);
      try {
        proof = '${widget.jobId}/sign_${DateTime.now().millisecondsSinceEpoch}.png';
        await supabase.storage
            .from('delivery-proofs')
            .uploadBinary(proof, png, fileOptions: const FileOptions(contentType: 'image/png'));
      } catch (e) {
        if (mounted) {
          setState(() => _busy = false);
          showMsg(context, _errText(e), error: true);
        }
        return;
      }
    }
    if (choice == 'photo') {
      final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
      final f = res?.files.firstOrNull;
      if (f?.bytes == null || !mounted) return;
      setState(() => _busy = true);
      try {
        final light = await shrinkForUpload(f!.bytes!, 'image/jpeg');
        proof = '${widget.jobId}/${DateTime.now().millisecondsSinceEpoch}.jpg';
        await supabase.storage
            .from('delivery-proofs')
            .uploadBinary(proof, light.$1, fileOptions: FileOptions(contentType: light.$2));
      } catch (e) {
        if (mounted) {
          setState(() => _busy = false);
          showMsg(context, _errText(e), error: true);
        }
        return;
      }
    }
    Object? res;
    await _run(() async {
      res = await supabase.rpc('delivery_advance',
          params: {'p_job': widget.jobId, 'p_status': 'delivered', 'p_code': code.text.trim(), 'p_proof': proof});
    });
    if (!mounted) return;
    // Code faux : 5 essais au maximum, ensuite photo de remise obligatoire
    if (res == 'bad_code') {
      showMsg(context, tr('dj_code_bad'), error: true);
      return;
    }
    if (res == 'locked') {
      showMsg(context, tr('dj_code_locked'), error: true);
      return;
    }
    DriverTracker.stop();
  }

  Future<void> _rateRequester() async {
    var rating = 5;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('dj_rate_client')),
          content: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                  onPressed: () => set(() => rating = i),
                  icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, size: 32)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('back'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('send'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _run(() => supabase.rpc('requester_review', params: {'p_job': widget.jobId, 'p_rating': rating, 'p_comment': null}),
        ok: tr('dj_rated'));
  }

  Future<void> _openProof(String path) async {
    try {
      final url = await supabase.storage.from('delivery-proofs').createSignedUrl(path, 300);
      if (!mounted) return;
      showDialog(
          context: context,
          builder: (_) => Dialog(child: ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.network(url))));
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    }
  }

  Future<void> _run(Future<void> Function() f, {String? ok}) async {
    setState(() => _busy = true);
    try {
      await f();
      if (ok != null && mounted) showMsg(context, ok);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askReason(bool required) async {
    final c = TextEditingController();
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('dj_cancel')),
        content: TextField(controller: c, decoration: InputDecoration(labelText: tr('reason')), maxLength: 200),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('back'))),
          FilledButton(
              onPressed: () {
                if (required && c.text.trim().isEmpty) return;
                Navigator.pop(ctx, c.text.trim());
              },
              child: Text(tr('dj_cancel'))),
        ],
      ),
    );
    return r;
  }

  Future<void> _review() async {
    var rating = 5;
    final c = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('dj_rate')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => set(() => rating = i),
                  icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, size: 32),
                ),
            ]),
            TextField(controller: c, maxLength: 500, decoration: InputDecoration(labelText: tr('comment_optional'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('back'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('send'))),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _run(() => supabase.rpc('delivery_review',
        params: {'p_job': widget.jobId, 'p_rating': rating, 'p_comment': c.text.trim()}), ok: tr('dj_rated'));
  }

  Widget _step(String label, bool done, {bool last = false}) => Row(children: [
        Column(children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: done ? AppColors.accent : AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(color: done ? AppColors.accent : AppColors.border),
            ),
            child: done ? const Icon(Icons.check_rounded, size: 14, color: AppColors.onAccent) : null,
          ),
          if (!last) Container(width: 2, height: 22, color: done ? AppColors.accent : AppColors.border),
        ]),
        const SizedBox(width: 12),
        Padding(
          padding: EdgeInsets.only(bottom: last ? 0 : 22),
          child: Text(label, style: TextStyle(fontWeight: done ? FontWeight.w800 : FontWeight.w500)),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final j = _j;
    if (!_loaded) return Scaffold(appBar: GlassAppBar(), body: const Center(child: CircularProgressIndicator()));
    if (j == null) {
      return Scaffold(
          appBar: GlassAppBar(), body: EmptyState(icon: Icons.two_wheeler_outlined, message: tr('dj_gone')));
    }
    final s = (j['shown_status'] as String?) ?? (j['status'] as String);
    final asDriver = j['mine_as_driver'] == true || (j['mine_as_requester'] != true && j['order_client'] != true);
    final driver = j['driver'] is Map ? Map<String, dynamic>.from(j['driver'] as Map) : null;
    final rank = {'pending': 0, 'accepted': 1, 'picked_up': 2, 'delivered': 3}[s] ?? -1;
    final pending = s == 'pending';
    final actions = <Widget>[];
    if (asDriver) {
      if (pending) {
        actions.addAll([
          AppButton(
              label: tr('dj_accept'),
              icon: Icons.check_rounded,
              loading: _busy,
              onPressed: () => _run(() => supabase.rpc('delivery_respond', params: {'p_job': widget.jobId, 'p_accept': true}),
                  ok: tr('dj_accepted_ok'))),
          if (j['commerce_order_id'] == null && j['direct'] != true) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
                onPressed: _busy ? null : () => proposeDeliveryPrice(context, j, done: _load),
                icon: const Icon(Icons.price_change_outlined),
                label: Text(tr('dof_btn'))),
          ],
          const SizedBox(height: 8),
          OutlinedButton(
              onPressed: _busy
                  ? null
                  : () async {
                      await _run(() => supabase.rpc('delivery_respond', params: {'p_job': widget.jobId, 'p_accept': false}));
                      if (mounted) Navigator.pop(context);
                    },
              child: Text(tr('dj_decline'))),
        ]);
      } else if (s == 'accepted' || s == 'picked_up') {
        // Un seul très gros bouton qui change à chaque étape : J'ai récupéré → Livré (avec le code)
        actions.addAll([
          Text(tr(s == 'accepted' ? 'dj_step1' : 'dj_step2'),
              textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          SizedBox(
            height: 64,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: s == 'accepted' ? const Color(0xFF1565D8) : const Color(0xFF16A34A),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
              ),
              onPressed: _busy
                  ? null
                  : s == 'accepted'
                      ? () => _run(() => supabase.rpc('delivery_advance', params: {'p_job': widget.jobId, 'p_status': 'picked_up'}))
                      : _deliver,
              icon: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(s == 'accepted' ? Icons.inventory_2_rounded : Icons.done_all_rounded, size: 26),
              label: Text(s == 'accepted' ? tr('dj_mark_picked') : tr('dj_mark_delivered')),
            ),
          ),
          const SizedBox(height: 8),
          TextButton(
              onPressed: _busy
                  ? null
                  : () async {
                      final r = await _askReason(true);
                      if (r == null || r.isEmpty) return;
                      await _run(() => supabase.rpc('delivery_cancel', params: {'p_job': widget.jobId, 'p_reason': r}));
                    },
              child: Text(tr('dj_cancel'), style: const TextStyle(color: AppColors.error))),
        ]);
      } else if (s == 'delivered' && j['requester_reviewed'] != true) {
        actions.add(AppButton(label: tr('dj_rate_client'), icon: Icons.star_outline_rounded, onPressed: _rateRequester));
      }
    } else if (j['mine_as_requester'] == true) {
      if (s == 'pending' && j['commerce_order_id'] == null) {
        actions.add(DeliveryOffersBox(jobId: widget.jobId, onAccepted: _load));
      }
      if (s == 'pending' || s == 'accepted') {
        actions.add(TextButton(
            onPressed: _busy
                ? null
                : () async {
                    final r = await _askReason(false);
                    if (r == null) return;
                    await _run(() => supabase.rpc('delivery_cancel', params: {'p_job': widget.jobId, 'p_reason': r}));
                  },
            child: Text(tr('dj_cancel'), style: const TextStyle(color: AppColors.error))));
      }
      if (s == 'delivered' && j['reviewed'] != true) {
        actions.add(AppButton(label: tr('dj_rate'), icon: Icons.star_outline_rounded, onPressed: _review));
      }
      if (s == 'declined' || s == 'expired' || s == 'cancelled') {
        actions.add(AppButton(
            label: tr('dj_again'),
            icon: Icons.replay_rounded,
            onPressed: () => Navigator.pushReplacement(
                context,
                LenaRoute(
                    builder: (_) => DeliveryRequestScreen(
                        pickup: j['pickup_address'] as String?,
                        dropoff: j['dropoff_address'] as String?,
                        details: j['details'] as String?,
                        orderId: j['commerce_order_id'] as String?)))));
      }
    }
    final phone = j['requester_phone'] as String?;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('dj_title'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
          Row(children: [
            StatusBadge(label: jobStatusLabel(s), color: jobStatusColor(s)),
            const Spacer(),
            if (j['price_offer'] != null)
              Text(_money(j['price_offer']), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
                color: AppColors.card, borderRadius: BorderRadius.circular(20), border: Border.all(color: AppColors.border)),
            child: _Route(pickup: j['pickup_address'] as String? ?? '', dropoff: j['dropoff_address'] as String? ?? ''),
          ),
          if (j['scheduled_at'] != null) ...[
            const SizedBox(height: 10),
            _mini(Icons.schedule_rounded, '${tr('dj_planned')} ${_when(DateTime.parse('${j['scheduled_at']}').toLocal())}'),
          ],
          // Carte : départ, arrivée et position du livreur en direct
          if (_ll(j['pickup_lat'], j['pickup_lng']) != null ||
              _ll(j['dropoff_lat'], j['dropoff_lng']) != null ||
              _ll(j['driver_lat'], j['driver_lng']) != null ||
              (asDriver && DriverTracker.last.value != null)) ...[
            const SizedBox(height: 12),
            ValueListenableBuilder<LatLng?>(
              valueListenable: DriverTracker.last,
              builder: (_, mePos, __) => DeliveryMap(
                pickup: _ll(j['pickup_lat'], j['pickup_lng']),
                dropoff: _ll(j['dropoff_lat'], j['dropoff_lng']),
                driver: asDriver ? (s == 'accepted' || s == 'picked_up' ? mePos : null) : _ll(j['driver_lat'], j['driver_lng']),
                status: s,
                forDriver: asDriver,
                height: 320,
                live: asDriver ? null : _live,
                vehicle: (j['driver'] is Map ? (j['driver'] as Map)['vehicle'] : null) as String?,
              ),
            ),
            if (!asDriver && (s == 'accepted' || s == 'picked_up'))
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => shareTracking(context, widget.jobId),
                  icon: const Icon(Icons.share_location_rounded),
                  label: Text(tr('share_track')),
                ),
              ),
            if (!asDriver && _live == null && j['driver_loc_at'] != null && (s == 'accepted' || s == 'picked_up'))
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                    '${tr('dj_live')} ${_when(DateTime.parse('${j['driver_loc_at']}').toLocal())}',
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ),
          ],
          // Code de remise : à donner au livreur à l'arrivée
          if (j['delivery_code'] != null && (s == 'pending' || s == 'accepted' || s == 'picked_up')) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                const Icon(Icons.password_rounded),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('dj_code_give'))),
                Text('${j['delivery_code']}',
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: 6)),
              ]),
            ),
          ],
          if (j['proof_path'] != null && !asDriver) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _openProof(j['proof_path'] as String),
              icon: const Icon(Icons.photo_outlined),
              label: Text(tr('${j['proof_path']}'.contains('/sign_') ? 'dj_sign_see' : 'dj_proof_see')),
            ),
          ],
          if (j['errand'] == true)
            ErrandBox(job: j, asDriver: asDriver, onChanged: _load),
          if (((j['details'] as String?) ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(tr('dj_details'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            const SizedBox(height: 4),
            Text(j['details'] as String),
          ],
          if (j['cancel_reason'] != null) ...[
            const SizedBox(height: 12),
            Text('${tr('reason')} : ${j['cancel_reason']}', style: const TextStyle(color: AppColors.error)),
          ],
          const SizedBox(height: 20),
          if (rank >= 0) ...[
            _step(tr('dj_pending'), rank >= 0),
            _step(tr('dj_accepted'), rank >= 1),
            _step(tr('dj_picked_up'), rank >= 2),
            _step(tr('dj_delivered'), rank >= 3, last: true),
            const SizedBox(height: 20),
          ],
          // Contact
          if (!asDriver && driver != null)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                DriverAvatar(driver, size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text((driver['name'] as String?) ?? '', style: const TextStyle(fontWeight: FontWeight.w900)),
                    Text(vehicleLabel(driver['vehicle'] as String?), style: TextStyle(color: AppColors.textSecondary)),
                  ]),
                ),
                if (['accepted', 'picked_up', 'delivered'].contains(s)) ...[
                  InAppMessageButton(
                      onTap: () async => Navigator.push(
                          context,
                          LenaRoute(builder: (_) => DeliveryChatScreen(jobId: widget.jobId, title: (driver['name'] as String?) ?? '')))),
                  const SizedBox(width: 6),
                ],
                if (j['driver_id'] != null) FreeCallButton(userId: j['driver_id'] as String, name: driver['name'] as String?),
                IconButton.filledTonal(
                    onPressed: () => callPhone(context, driver['phone'] as String?), icon: const Icon(Icons.call_outlined)),
                IconButton.filledTonal(
                    onPressed: () => openWhatsApp(context, driver['phone'] as String?), icon: const Icon(Icons.chat_outlined)),
              ]),
            ),
          if (asDriver)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
              child: Row(children: [
                const ArtIcon(Icons.person_outline, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: Text((j['shop_name'] as String?) ?? (j['requester_name'] as String?) ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w900)),
                      ),
                      if (j['requester_is_guest'] == true) ...[const SizedBox(width: 6), const GuestBadge()],
                    ]),
                    Text(phone ?? tr('dj_phone_after_accept'), style: TextStyle(color: AppColors.textSecondary)),
                  ]),
                ),
                if (phone != null) ...[
                  InAppMessageButton(
                      onTap: () async => Navigator.push(
                          context,
                          LenaRoute(
                              builder: (_) => DeliveryChatScreen(
                                  jobId: widget.jobId,
                                  title: (j['shop_name'] as String?) ?? (j['requester_name'] as String?) ?? '')))),
                  const SizedBox(width: 6),
                  if (j['requester_id'] != null)
                    FreeCallButton(
                        userId: j['requester_id'] as String,
                        name: (j['shop_name'] as String?) ?? (j['requester_name'] as String?)),
                  IconButton.filledTonal(onPressed: () => callPhone(context, phone), icon: const Icon(Icons.call_outlined)),
                  IconButton.filledTonal(onPressed: () => openWhatsApp(context, phone), icon: const Icon(Icons.chat_outlined)),
                ],
              ]),
            ),
          const SizedBox(height: 20),
          ...actions,
          // Discussion dans l'app + signaler un problème
          if (driver != null && (j['mine_as_driver'] == true || j['mine_as_requester'] == true) &&
              ['accepted', 'picked_up', 'delivered', 'cancelled'].contains(s)) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              icon: const Icon(Icons.chat_bubble_outline),
              label: Text(asDriver ? tr('dc_with_client') : tr('dc_with_driver')),
              onPressed: () => Navigator.push(
                  context,
                  LenaRoute(
                      builder: (_) => DeliveryChatScreen(
                          jobId: widget.jobId,
                          title: asDriver
                              ? ((j['shop_name'] as String?) ?? (j['requester_name'] as String?) ?? '')
                              : ((driver['name'] as String?) ?? '')))),
            ),
          ],
          if (driver != null) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: Text(tr('di_title')),
              onPressed: () => reportDeliveryIssue(context, widget.jobId),
            ),
          ],
        ]),
      ),
    );
  }
}

// =====================================================================================
// Espace livreur
// =====================================================================================

/// Accueil du livreur : en ligne / hors ligne, gains, courses disponibles.
class DriverHomeTab extends StatefulWidget {
  const DriverHomeTab({super.key});
  @override
  State<DriverHomeTab> createState() => _DriverHomeTabState();
}

class _DriverHomeTabState extends State<DriverHomeTab> {
  String _firstName = '';
  DbRow? _me;
  DbRow? _stats;
  int _onlineMin = 0;
  List<DbRow>? _jobs;
  List<DbRow> _active = [];
  Timer? _timer;
  bool _switching = false;

  @override
  void initState() {
    super.initState();
    _load();
    DriverTracker.locate();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      _load();
      if (!DriverTracker.running) DriverTracker.locate();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Accepter / refuser une course proposée
  Future<void> _respond(DbRow j, bool accept) async {
    try {
      await supabase.rpc('delivery_respond', params: {'p_job': j['id'], 'p_accept': accept});
      if (accept && mounted) {
        showMsg(context, tr('dj_accepted_ok'));
        Navigator.push(context, LenaRoute(builder: (_) => DeliveryDetailScreen(jobId: j['id'] as String)));
      }
    } catch (e) {
      if (accept && mounted) showMsg(context, _errText(e), error: true);
    }
    _load();
  }

  void _openJob(DbRow j) async {
    await Navigator.push(context, LenaRoute(builder: (_) => DeliveryDetailScreen(jobId: j['id'] as String)));
    _load();
  }

  Future<void> _load() async {
    try {
      if (_firstName.isEmpty) {
        try {
          final p = await supabase.from('profiles').select('first_name').eq('id', supabase.auth.currentUser!.id).maybeSingle();
          _firstName = ((p?['first_name'] as String?) ?? '').trim();
        } catch (_) {}
      }
      final me = await supabase.rpc('my_driver_profile');
      final m = me == null ? null : Map<String, dynamic>.from(me as Map);
      List<DbRow> jobs = [];
      DbRow? st;
      List<DbRow> active = [];
      if (m?['status'] == 'approved') {
        final r = await supabase.rpc('driver_open_jobs');
        jobs = [for (final x in r as List) Map<String, dynamic>.from(x as Map)];
        st = Map<String, dynamic>.from(await supabase.rpc('driver_stats') as Map);
        try {
          final o = await supabase.rpc('my_online_today');
          if (o is Map) _onlineMin = ((o['minutes'] as num?) ?? 0).toInt();
        } catch (_) {}
        active = (await _myDeliveries())
            .where((j) => j['mine_as_driver'] == true && (j['status'] == 'accepted' || j['status'] == 'picked_up'))
            .toList();
      }
      if (m?['is_online'] == true) {
        // Position du livreur en ligne : sert à envoyer les courses d'abord aux plus proches
        DriverTracker.locate().then((p) => supabase.rpc('driver_heartbeat',
            params: {'p_lat': p?.latitude, 'p_lng': p?.longitude})).catchError((_) {});
      }
      if (active.isNotEmpty) {
        DriverTracker.start();
      } else {
        DriverTracker.stop();
      }
      if (mounted) setState(() { _me = m; _jobs = jobs; _stats = st; _active = active; });
    } catch (e) {
      if (mounted) setState(() => _jobs ??= []);
    }
  }

  Future<void> _toggle(bool on) async {
    setState(() => _switching = true);
    try {
      await supabase.rpc('driver_set_online', params: {'p_on': on});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Widget _stat(String label, Object? count, Object? amount) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
              color: AppColors.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 4),
            Text(_money(amount ?? 0), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            Text('${count ?? 0} ${tr('drv_deliveries')}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final me = _me;
    final bottom = MediaQuery.paddingOf(context).bottom;
    if (_jobs == null) return const Center(child: CircularProgressIndicator());
    final status = me?['status'] as String? ?? 'pending';
    final setupDone = me?['governorate_id'] != null;
    final online = me?['is_online'] == true;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + bottom), children: [
        // Panneau bleu (même style que la boutique) : mode client, en ligne, gains du jour
        FadeSlideIn(
          key: HomeTourKeys.drvStats,
          child: Container(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
            decoration: BoxDecoration(gradient: brandGradient, borderRadius: BorderRadius.circular(26)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                ClientModePill.driver(myName: _firstName),
                const Spacer(),
                if (status == 'approved' && setupDone)
                  KeyedSubtree(
                    key: HomeTourKeys.drvSwitch,
                    child: _switching
                        ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : GestureDetector(
                            onTap: () => _toggle(!online),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Text(online ? tr('drv_online_short') : tr('drv_offline_short'),
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                              const SizedBox(width: 6),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 46,
                                height: 26,
                                padding: const EdgeInsets.all(3),
                                alignment: online ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                                decoration: BoxDecoration(
                                  color: online ? Colors.white : Colors.white.withValues(alpha: 0.30),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: BoxDecoration(
                                      shape: BoxShape.circle, color: online ? const Color(0xFF16A34A) : Colors.white),
                                ),
                              ),
                            ]),
                          ),
                  ),
              ]),
              const SizedBox(height: 12),
              Text('${tr('drv_hi')}${_firstName.isEmpty ? '' : ' $_firstName'}',
                  style: TextStyle(fontSize: 15, color: Colors.white.withValues(alpha: 0.85))),
              if (status == 'approved' && setupDone) ...[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(_money(_stats?['today_amount'] ?? 0),
                      style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -1, color: Colors.white)),
                ),
                Text(tr('drv_earned_today'), style: TextStyle(fontSize: 12.5, color: Colors.white.withValues(alpha: 0.8))),
                const SizedBox(height: 14),
                Row(children: [
                  for (final (i, kv) in [
                    (tr('drv_deliveries'), '${_stats?['today_count'] ?? 0}'),
                    (tr('drv_week'), _money(_stats?['week_amount'] ?? 0)),
                  ].indexed) ...[
                    if (i > 0) const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(16)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(kv.$1, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.85))),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(kv.$2, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: Colors.white)),
                          ),
                        ]),
                      ),
                    ),
                  ],
                ]),
                const SizedBox(height: 12),
                // Objectif : au moins 2 h en ligne par jour
                Row(children: [
                  Icon(_onlineMin >= 120 ? Icons.check_circle_rounded : Icons.timer_outlined, color: Colors.white, size: 18),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                        _onlineMin >= 120
                            ? tr('drv_goal_done')
                            : tr('drv_goal').replaceAll('{t}', '${_onlineMin ~/ 60}h${(_onlineMin % 60).toString().padLeft(2, '0')}'),
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                ]),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (_onlineMin / 120).clamp(0.0, 1.0),
                    minHeight: 8,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                    color: _onlineMin >= 120 ? const Color(0xFF16A34A) : const Color(0xFFF2551D),
                  ),
                ),
              ] else
                Text(tr('drv_space'),
                    style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, letterSpacing: -0.6, color: Colors.white)),
            ]),
          ),
        ),
        const SizedBox(height: 14),
        ProfileCompletionCard(actions: {
          for (final k in const ['drv_vehicle', 'drv_zone', 'drv_price', 'drv_bio', 'drv_cin', 'drv_license', 'drv_license_exp', 'phone'])
            k: () async {
              await Navigator.push(context, LenaRoute(builder: (_) => const DriverSetupScreen()));
              _load();
            },
        }),
        if (status == 'approved' && setupDone) ...[
          const SizedBox(height: 14),
          // Course en cours : grosse carte, gros boutons
          if (_active.isNotEmpty) ...[
            _CurrentJobCard(job: _active.first, onOpen: () => _openJob(_active.first)),
            const SizedBox(height: 14),
          ],
        ],
        // Sans notifications, le livreur ne reçoit aucune course quand l'application est fermée
        const NotifPrompt(card: true),
        if (status != 'approved' || !setupDone)
          FadeSlideIn(
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(22)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(status == 'rejected' || status == 'suspended' ? Icons.error_outline : Icons.hourglass_top_rounded,
                      color: status == 'rejected' || status == 'suspended' ? AppColors.red : AppColors.text),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(!setupDone ? tr('drv_setup_title') : tr('drv_st_$status'),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(!setupDone ? tr('drv_setup_sub') : tr('drv_st_${status}_sub')),
                if (me?['review_note'] != null) ...[
                  const SizedBox(height: 6),
                  Text('${tr('reason')} : ${me!['review_note']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    await Navigator.push(context, LenaRoute(builder: (_) => const DriverSetupScreen()));
                    _load();
                  },
                  child: Text(tr('drv_setup_open')),
                ),
              ]),
            ),
          ),
        if (status == 'approved' && setupDone) ...[
          // Carte de travail : ma position, les courses disponibles (prix) et mes courses en cours
          ValueListenableBuilder<LatLng?>(
            key: HomeTourKeys.drvMap,
            valueListenable: DriverTracker.last,
            builder: (_, mePos, __) => DriverWorkMap(
              open: _jobs!,
              active: _active,
              me: mePos,
              vehicle: _me?['vehicle'] as String?,
              onOpen: _openJob,
              onLocate: () async {
                final p = await DriverTracker.locate();
                if (p == null && mounted) showMsg(context, tr('loc_denied'), error: true);
              },
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            levelBadge(me?['level'] as String?, big: true),
            const SizedBox(width: 8),
            Expanded(
              child: Text(tr('lvl_hint_${me?['level'] ?? 'new'}'),
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
          ]),
          if (((_stats?['commission_pct'] as num?) ?? 0) > 0) ...[
            const SizedBox(height: 8),
            Text('${tr('drv_commission_due')} : ${_money(_stats?['commission_due'])} (${_stats?['commission_pct']} %)',
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          ],
          if (_active.length > 1 || DriverTracker.running) ...[
            const SizedBox(height: 20),
            if (DriverTracker.running)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(children: [
                  const Icon(Icons.gps_fixed_rounded, size: 16, color: Color(0xFF1A73E8)),
                  const SizedBox(width: 6),
                  Text(tr('drv_sharing_pos'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                ]),
              ),
            Text(tr('drv_in_progress'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 10),
            for (final j in _active.skip(1)) _JobCard(j: j, onChanged: _load),
          ],
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text(tr('drv_open_jobs'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ]),
          const SizedBox(height: 6),
          if (_jobs!.isEmpty)
            EmptyState(icon: Icons.inbox_outlined, message: online ? tr('drv_no_jobs') : tr('drv_go_online'))
          else ...[
            // La prochaine course en grand : prix, distance, Accepter / Refuser sans défiler
            _NextJobCard(
              job: _jobs!.first,
              onDecline: () => _respond(_jobs!.first, false),
              onAccept: () => _respond(_jobs!.first, true),
              onPropose: _jobs!.first['commerce_order_id'] == null && _jobs!.first['direct'] != true
                  ? () => proposeDeliveryPrice(context, _jobs!.first, done: _load)
                  : null,
              onOpen: () => _openJob(_jobs!.first),
            ),
            if (_jobs!.length > 1)
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                  title: Text(tr('drv_other_jobs').replaceAll('{n}', '${_jobs!.length - 1}'),
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  children: [
                    for (final j in _jobs!.skip(1))
                      _JobCard(
                        j: j,
                        onChanged: _load,
                        trailing: Row(children: [
                          Expanded(
                            child: OutlinedButton(onPressed: () => _respond(j, false), child: Text(tr('dj_decline'))),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton(onPressed: () => _respond(j, true), child: Text(tr('dj_accept'))),
                          ),
                        ]),
                      ),
                  ],
                ),
              ),
          ],
        ],
      ]),
    );
  }
}

/// Historique du livreur (en cours + terminées)
class DriverCoursesTab extends StatefulWidget {
  const DriverCoursesTab({super.key});
  @override
  State<DriverCoursesTab> createState() => _DriverCoursesTabState();
}

class _DriverCoursesTabState extends State<DriverCoursesTab> {
  List<DbRow>? _list;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await _myDeliveries();
      if (mounted) setState(() => _list = l.where((j) => j['mine_as_driver'] == true).toList());
    } catch (_) {
      if (mounted) setState(() => _list = []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final l = _list;
    if (l == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + bottom), children: [
        // Relevé de la semaine (PDF) : courses, kilomètres réels, commission
        OutlinedButton.icon(
          onPressed: () => showWeekReport(context),
          icon: const Icon(Icons.picture_as_pdf_outlined),
          label: Text(tr('wr_title')),
        ),
        const SizedBox(height: 8),
        // Ma caisse : argent encaissé, à remettre aux boutiques, commission
        FilledButton.icon(
          onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => const DriverCashScreen())),
          icon: const Icon(Icons.account_balance_wallet_rounded),
          label: Text(tr('cash_title')),
        ),
        const SizedBox(height: 10),
        if (l.isEmpty) EmptyState(icon: Icons.receipt_long_outlined, message: tr('dj_none')),
        for (final j in l) _JobCard(j: j, onChanged: _load),
      ]),
    );
  }
}

/// Fiche du livreur : véhicule, zone, prix de base, présentation, pièces (CIN, permis).
class DriverSetupScreen extends StatefulWidget {
  const DriverSetupScreen({super.key});
  @override
  State<DriverSetupScreen> createState() => _DriverSetupScreenState();
}

class _DriverSetupScreenState extends State<DriverSetupScreen> {
  final _form = GlobalKey<FormState>();
  final _price = TextEditingController();
  final _bio = TextEditingController();
  String _vehicle = 'moto';
  int? _gov;
  int? _deleg;
  DbRow? _me;
  bool _loaded = false;
  bool _busy = false;
  DateTime? _licenseExp;

  @override
  void initState() {
    super.initState();
    supabase.rpc('my_driver_profile').then((r) {
      final m = r == null ? null : Map<String, dynamic>.from(r as Map);
      if (!mounted) return;
      setState(() {
        _me = m;
        _vehicle = (m?['vehicle'] as String?) ?? 'moto';
        _gov = m?['governorate_id'] as int?;
        _deleg = m?['delegation_id'] as int?;
        if (m?['base_price'] != null) _price.text = fmtNum(m!['base_price'] as num);
        _bio.text = (m?['bio'] as String?) ?? '';
        _licenseExp = DateTime.tryParse('${m?['license_expires'] ?? ''}');
        _loaded = true;
      });
    }).catchError((_) {
      if (mounted) setState(() => _loaded = true);
    });
  }

  @override
  void dispose() {
    _price.dispose();
    _bio.dispose();
    super.dispose();
  }

  Future<void> _upload(String kind) async {
    try {
      // PDF, PNG, JPG ou JPEG (photo de la galerie / de l'appareil, ou fichier)
      final doc = await pickDocument(context);
      if (doc == null || !mounted) return;
      if (doc.bytes.length > 10 * 1024 * 1024) {
        showMsg(context, tr('file_too_big'), error: true);
        return;
      }
      setState(() => _busy = true);
      final ext = doc.ext;
      final light = await shrinkForUpload(doc.bytes, doc.mime);
      final uid = supabase.auth.currentUser!.id;
      final path = '$uid/$kind-${DateTime.now().millisecondsSinceEpoch}.${light.$2 == 'image/jpeg' ? 'jpg' : ext}';
      await supabase.storage
          .from('driver-documents')
          .uploadBinary(path, light.$1, fileOptions: FileOptions(contentType: light.$2, upsert: true));
      await supabase.rpc('driver_set_documents',
          params: {'p_cin': kind == 'cin' ? path : null, 'p_license': kind == 'license' ? path : null});
      setState(() => _me = {...?_me, '${kind}_path': path});
      if (mounted) showMsg(context, tr('drv_doc_ok'));
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await supabase.rpc('driver_save_profile', params: {
        'p_vehicle': _vehicle,
        'p_gov': _gov,
        'p_deleg': _deleg,
        'p_price': num.tryParse(_price.text.trim().replaceAll(',', '.')),
        'p_bio': _bio.text.trim(),
      });
      if (!mounted) return;
      showMsg(context, tr('saved'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _docRow(String kind, String label) {
    final done = _me?['${kind}_path'] != null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(done ? Icons.check_circle_rounded : Icons.upload_file_outlined),
      title: Text(label),
      subtitle: Text(done ? tr('drv_doc_sent') : tr('drv_doc_missing')),
      trailing: TextButton(onPressed: _busy ? null : () => _upload(kind), child: Text(done ? tr('replace') : tr('send'))),
    );
  }

  Widget _setupStep(int n, String title) => Padding(
        padding: const EdgeInsets.only(top: 22, bottom: 12),
        child: Row(children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: const [Color(0xFF1565D8), Color(0xFFF2551D), Color(0xFF0B1F3A)][n - 1], shape: BoxShape.circle),
            child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('drv_setup_open'))),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _form,
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
                  // 3 étapes simples : véhicule et zone → papiers → prix et présentation
                  _setupStep(1, tr('drv_step1')),
                  Text(tr('drv_vehicle'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final v in vehicles)
                      ChoiceChip(
                        avatar: Icon(vehicleIcon(v), size: 18),
                        label: Text(vehicleLabel(v)),
                        selected: _vehicle == v,
                        onSelected: (_) => setState(() => _vehicle = v),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  Text(tr('drv_zone'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 4),
                  Text(tr('drv_zone_sub'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  const SizedBox(height: 10),
                  GeoPicker(
                    governorateId: _gov,
                    delegationId: _deleg,
                    requireDelegation: false,
                    onChanged: (g, d) => setState(() { _gov = g; _deleg = d; }),
                  ),
                  _setupStep(2, tr('drv_step2')),
                  Text(tr('drv_docs'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(tr('drv_docs_sub'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  _docRow('cin', tr('drv_doc_cin')),
                  _docRow('license', tr('drv_doc_license')),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_outlined),
                    title: Text(tr('drv_license_exp')),
                    subtitle: Text(_licenseExp == null
                        ? tr('drv_license_exp_none')
                        : '${_two(_licenseExp!.day)}/${_two(_licenseExp!.month)}/${_licenseExp!.year}'),
                    trailing: TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              final now = DateTime.now();
                              final d = await showDatePicker(
                                  context: context,
                                  firstDate: now,
                                  lastDate: DateTime(now.year + 15),
                                  initialDate: _licenseExp ?? now.add(const Duration(days: 365)));
                              if (d == null) return;
                              try {
                                await supabase.rpc('driver_set_license_expiry',
                                    params: {'p_date': '${d.year}-${_two(d.month)}-${_two(d.day)}'});
                                setState(() => _licenseExp = d);
                              } catch (e) {
                                if (mounted) showMsg(context, _errText(e), error: true);
                              }
                            },
                      child: Text(tr('change')),
                    ),
                  ),
                  _setupStep(3, tr('drv_step3')),
                  TextFormField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: tr('drv_base_price'), suffixText: tr('tnd')),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _bio,
                    maxLines: 3,
                    maxLength: 400,
                    decoration: InputDecoration(labelText: tr('drv_bio'), hintText: tr('drv_bio_hint')),
                  ),
                  const SizedBox(height: 16),
                  AppButton(label: tr('save'), loading: _busy, onPressed: _save),
                ]),
              ),
      );
}

// ------------------------------------------------------------------ Discussion livreur ↔ client
class DeliveryChatScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_messages';

  final String jobId;
  final String title;
  const DeliveryChatScreen({super.key, required this.jobId, required this.title});
  @override
  State<DeliveryChatScreen> createState() => _DeliveryChatScreenState();
}

class _DeliveryChatScreenState extends State<DeliveryChatScreen> {
  final _text = TextEditingController();
  List<DbRow> _msgs = [];
  Timer? _timer;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('delivery_chat', params: {'p_job': widget.jobId});
      if (mounted) setState(() => _msgs = [for (final x in r as List) Map<String, dynamic>.from(x as Map)]);
    } catch (_) {}
  }

  Future<void> _send([String? quick]) async {
    final t = (quick ?? _text.text).trim();
    if (t.isEmpty) return;
    setState(() => _sending = true);
    try {
      await supabase.rpc('delivery_chat_send', params: {'p_job': widget.jobId, 'p_body': t});
      if (quick == null) _text.clear();
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quick = [tr('dc_q1'), tr('dc_q2'), tr('dc_q3'), tr('dc_q4')];
    return Scaffold(
      appBar: GlassAppBar(title: Text(widget.title)),
      body: Column(children: [
        Expanded(
          child: _msgs.isEmpty
              ? EmptyState(icon: Icons.chat_bubble_outline, message: tr('dc_empty'))
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(14),
                  itemCount: _msgs.length,
                  itemBuilder: (_, i) {
                    final m = _msgs[i];
                    final mine = m['mine'] == true;
                    final at = DateTime.tryParse('${m['created_at']}')?.toLocal();
                    return Align(
                      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.75),
                        decoration: BoxDecoration(
                          color: mine ? AppColors.accent : AppColors.surface,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                          Text('${m['body']}', style: TextStyle(color: mine ? AppColors.onAccent : AppColors.text)),
                          if (at != null)
                            Text('${_two(at.hour)}:${_two(at.minute)}',
                                style: TextStyle(
                                    fontSize: 10.5,
                                    color: (mine ? AppColors.onAccent : AppColors.textSecondary).withValues(alpha: 0.7))),
                        ]),
                      ),
                    );
                  },
                ),
        ),
        SizedBox(
          height: 44,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final q in quick)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: ActionChip(label: Text(q), onPressed: _sending ? null : () => _send(q)),
              ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  maxLength: 500,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(hintText: tr('dc_hint'), counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : () => _send(),
                icon: const Icon(Icons.send_rounded),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Signaler un problème sur une course (colis abîmé, manquant, retard, comportement…)
Future<void> reportDeliveryIssue(BuildContext context, String jobId) async {
  const kinds = ['damaged', 'missing', 'late', 'behavior', 'payment', 'no_show', 'other'];
  var kind = 'late';
  final details = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('di_title'), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(tr('di_sub'), style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in kinds)
              ChoiceChip(label: Text(tr('di_$k')), selected: kind == k, onSelected: (_) => set(() => kind = k)),
          ]),
          const SizedBox(height: 12),
          TextField(
              controller: details,
              maxLines: 4,
              maxLength: 1000,
              decoration: InputDecoration(labelText: tr('di_details'))),
          const SizedBox(height: 8),
          AppButton(label: tr('send'), onPressed: () => Navigator.pop(ctx, true)),
        ]),
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    await supabase.rpc('delivery_report_issue', params: {'p_job': jobId, 'p_kind': kind, 'p_details': details.text.trim()});
    if (context.mounted) showMsg(context, tr('di_sent'));
  } catch (e) {
    if (context.mounted) showMsg(context, _errText(e), error: true);
  }
}


/// Course en cours sur l'accueil du livreur : départ → arrivée, appeler, itinéraire, et « glisser » pour la suite.
class _CurrentJobCard extends StatelessWidget {
  final DbRow job;
  final VoidCallback onOpen;
  const _CurrentJobCard({required this.job, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final picked = job['status'] == 'picked_up';
    const muted = Color(0xFF9DB7DD);
    Widget place(String label, String? addr) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: muted)),
          Text(addr ?? '—',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Colors.white)),
        ]);
    return Column(children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(24)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
              child: Text(tr('drv_in_progress').toUpperCase(),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: muted)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xFF1E3A63), borderRadius: BorderRadius.circular(8)),
              child: Text(tr('dj_${job['status']}'),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ]),
          const SizedBox(height: 14),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Column(children: [
                Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: muted, width: 3))),
                Container(width: 2, height: 34, color: const Color(0xFF2B4A75)),
                Container(width: 12, height: 12, decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.red)),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                place((job['shop_name'] as String?) ?? tr('dj_pickup'), job['pickup_address'] as String?),
                const SizedBox(height: 14),
                place('${tr('client')} · ${(job['requester_name'] as String?) ?? ''}', job['dropoff_address'] as String?),
              ]),
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            SizedBox(
              width: 62,
              height: 58,
              child: Material(
                color: const Color(0xFF1E3A63),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => callPhone(context, job['requester_phone'] as String?),
                  child: const Icon(Icons.call_rounded, color: Colors.white, size: 26),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: SizedBox(
                height: 58,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  onPressed: () => openDirections(
                    context,
                    (picked ? job['dropoff_lat'] : job['pickup_lat']) as num?,
                    (picked ? job['dropoff_lng'] : job['pickup_lng']) as num?,
                    address: (picked ? job['dropoff_address'] : job['pickup_address']) as String?,
                  ),
                  icon: const Icon(Icons.navigation_rounded, size: 24),
                  label: Text(tr('drv_itinerary'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            // Waze en un geste
            SizedBox(
              width: 62,
              height: 58,
              child: Material(
                color: const Color(0xFF33CCFF),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => openWaze(
                    context,
                    (picked ? job['dropoff_lat'] : job['pickup_lat']) as num?,
                    (picked ? job['dropoff_lng'] : job['pickup_lng']) as num?,
                    address: (picked ? job['dropoff_address'] : job['pickup_address']) as String?,
                  ),
                  child: const Center(
                    child: Text('Waze', style: TextStyle(color: Color(0xFF0B1F3A), fontWeight: FontWeight.w900, fontSize: 14)),
                  ),
                ),
              ),
            ),
          ]),
        ]),
      ),
      const SizedBox(height: 12),
      SlideToConfirm(label: tr(picked ? 'drv_slide_deliver' : 'drv_slide_pickup'), onDone: onOpen),
    ]);
  }
}

/// Gros bouton à glisser (évite les appuis par erreur en roulant)
class SlideToConfirm extends StatefulWidget {
  final String label;
  final VoidCallback onDone;
  const SlideToConfirm({super.key, required this.label, required this.onDone});
  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm> {
  double _x = 0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        const h = 66.0, knob = 56.0;
        final max = c.maxWidth - knob - 10;
        final p = max <= 0 ? 0.0 : (_x / max).clamp(0.0, 1.0);
        return Container(
          height: h,
          decoration: BoxDecoration(
            color: AppColors.red,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [BoxShadow(color: AppColors.red.withValues(alpha: 0.30), blurRadius: 18, offset: const Offset(0, 8))],
          ),
          child: Stack(alignment: Alignment.center, children: [
            Opacity(
              opacity: 1 - p,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: knob),
                child: Text(widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
              ),
            ),
            PositionedDirectional(
              start: 5 + _x,
              child: GestureDetector(
                onHorizontalDragUpdate: (d) {
                  final rtl = Directionality.of(context) == TextDirection.rtl;
                  setState(() => _x = (_x + (rtl ? -d.delta.dx : d.delta.dx)).clamp(0.0, max));
                },
                onHorizontalDragEnd: (_) {
                  if (_x >= max * 0.85) {
                    tapFeedback();
                    widget.onDone();
                  }
                  setState(() => _x = 0);
                },
                child: Container(
                  width: knob,
                  height: knob,
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.double_arrow_rounded, color: AppColors.red, size: 28),
                ),
              ),
            ),
          ]),
        );
      });
}


/// Petite carte des livreurs en ligne autour du client (positions arrondies), rafraîchie toutes les 20 s.
class OnlineDriversMap extends StatefulWidget {
  final LatLng? around;
  const OnlineDriversMap({super.key, this.around});
  @override
  State<OnlineDriversMap> createState() => _OnlineDriversMapState();
}

class _OnlineDriversMapState extends State<OnlineDriversMap> {
  final _map = MapController();
  LatLng? _center;
  List<DbRow> _drivers = [];
  int? _count;
  Timer? _t;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _init();
    _t = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void didUpdateWidget(covariant OnlineDriversMap old) {
    super.didUpdateWidget(old);
    if (widget.around != null && widget.around != old.around) {
      _center = widget.around;
      if (_ready) _map.move(_center!, 13.5);
      _load();
    }
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    _center = widget.around ?? await LocationController.i.center();
    if (mounted) setState(() {});
    _load();
  }

  Future<void> _load() async {
    final c = _center;
    if (c == null) {
      if (mounted) setState(() => _count = 0);
      return;
    }
    try {
      final r = await supabase.rpc('drivers_live_map', params: {'p_lat': c.latitude, 'p_lng': c.longitude});
      if (r is Map && mounted) {
        setState(() {
          _count = (r['count'] as num?)?.toInt() ?? 0;
          _drivers = [for (final d in (r['drivers'] as List? ?? const [])) Map<String, dynamic>.from(d as Map)];
        });
      }
    } catch (_) {
      if (mounted) setState(() => _count ??= 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF1565D8), orange = Color(0xFFF2551D), ink = Color(0xFF0B1F3A);
    final c = _center;
    final n = _count;
    final nearest = _drivers.isEmpty ? null : (_drivers.first['dist_m'] as num?);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: ink.withValues(alpha: 0.06), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: 170,
          child: c == null
              ? Container(color: AppColors.surface)
              : FlutterMap(
                  mapController: _map,
                  options: MapOptions(
                    initialCenter: c,
                    initialZoom: 13.5,
                    onMapReady: () => _ready = true,
                    interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag),
                  ),
                  children: [
                    const BaseMapLayer(),
                    MarkerLayer(markers: [
                      // Moi / le point de départ
                      Marker(
                        point: c,
                        width: 22,
                        height: 22,
                        child: Container(
                          decoration: BoxDecoration(
                            color: orange,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)],
                          ),
                        ),
                      ),
                      for (final d in _drivers)
                        Marker(
                          point: LatLng((d['lat'] as num).toDouble(), (d['lng'] as num).toDouble()),
                          width: 34,
                          height: 34,
                          child: Container(
                            decoration: BoxDecoration(
                              color: blue,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2.5),
                              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2))],
                            ),
                            child: Icon(vehicleIcon(d['vehicle'] as String?), size: 17, color: Colors.white),
                          ),
                        ),
                    ]),
                  ],
                ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Row(children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: (n ?? 0) > 0 ? const Color(0xFF16A34A) : AppColors.textSecondary,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: n == null
                  ? Text(tr('odm_loading'), style: TextStyle(color: AppColors.textSecondary, fontSize: 13.5))
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(
                          n == 0
                              ? tr('odm_none')
                              : tr(n == 1 ? 'odm_one' : 'odm_many').replaceAll('{n}', '$n'),
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: AppColors.text)),
                      Text(
                          n == 0
                              ? tr('odm_none_sub')
                              : nearest == null
                                  ? ''
                                  : tr('odm_nearest').replaceAll(
                                      '{d}', nearest < 1000 ? '${nearest.round()} m' : '${(nearest / 1000).toStringAsFixed(1)} km'),
                          style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                    ]),
            ),
          ]),
        ),
      ]),
    );
  }
}


/// La prochaine course proposée, en grand : adresse, distance, prix et deux gros boutons
class _NextJobCard extends StatelessWidget {
  final DbRow job;
  final VoidCallback onAccept;
  final VoidCallback onDecline;
  final VoidCallback? onPropose;
  final VoidCallback onOpen;
  const _NextJobCard({required this.job, required this.onAccept, required this.onDecline, this.onPropose, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF1565D8), green = Color(0xFF16A34A), muted = Color(0xFF9DB7DD);
    final dist = job['dist_m'] as num?;
    final km = job['distance_km'];
    final price = job['price_offer'];
    String fmtDist(num m) => m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} km' : '${m.round()} m';
    Widget place(String label, String? addr, Color dot) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Container(width: 12, height: 12, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(fontSize: 12, color: muted)),
              Text(addr ?? '—',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
            ]),
          ),
        ]);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(24)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(tr('drv_next_job').toUpperCase(),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, letterSpacing: 1.2, color: muted)),
          ),
          if (job['direct'] == true)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: const Color(0xFFF2551D), borderRadius: BorderRadius.circular(8)),
              child: Text(tr('dj_for_you'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
        ]),
        const SizedBox(height: 10),
        if (price != null)
          Text(_money(price), style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: -1)),
        Wrap(spacing: 8, runSpacing: 6, children: [
          if (dist != null)
            _pill(Icons.near_me_rounded, '${fmtDist(dist)} ${tr('dispatch_from_you')}'),
          if (km != null) _pill(Icons.route_rounded, '$km km'),
          if (job['errand'] == true) _pill(Icons.shopping_cart_rounded, tr('er_badge')),
        ]),
        const SizedBox(height: 14),
        InkWell(
          onTap: onOpen,
          child: Column(children: [
            place((job['shop_name'] as String?) ?? tr('dj_pickup'), job['pickup_address'] as String?, muted),
            const SizedBox(height: 12),
            place(tr('client'), job['dropoff_address'] as String?, AppColors.red),
          ]),
        ),
        const SizedBox(height: 18),
        Row(children: [
          Expanded(
            child: SizedBox(
              height: 58,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1E3A63),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: onDecline,
                child: Text(tr('dj_decline'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: SizedBox(
              height: 58,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: green,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: onAccept,
                icon: const Icon(Icons.check_rounded, size: 24),
                label: Text(tr('dj_accept'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
              ),
            ),
          ),
        ]),
        if (onPropose != null)
          TextButton(
            onPressed: onPropose,
            style: TextButton.styleFrom(foregroundColor: blue.withValues(alpha: 1)),
            child: Text(tr('dof_btn'), style: const TextStyle(color: Color(0xFF9DC4FF), fontWeight: FontWeight.w800)),
          ),
      ]),
    );
  }

  Widget _pill(IconData i, String t) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: const Color(0xFF1E3A63), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(i, size: 15, color: Colors.white),
          const SizedBox(width: 5),
          Text(t, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ]),
      );
}
