import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/art.dart';
import '../../core/config.dart';
import '../../core/contact.dart';
import '../../core/glass.dart';
import '../../core/image_shrink.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_picker.dart';
import '../geo/location_controller.dart';
import '../pro/price.dart' show fmtNum;

// =====================================================================================
// Livreurs : annuaire (client / commerçant), demande de course, suivi, et l'espace livreur.
// Toute la logique est côté serveur (migration 065) ; ici on affiche et on appelle les fonctions.
// =====================================================================================

String _money(Object? v) => v == null ? '—' : '${fmtNum(v as num)} ${tr('tnd')}';

String _errText(Object e) => e is PostgrestException ? e.message : tr('error_generic');

const vehicles = ['moto', 'voiture', 'velo', 'pied', 'camionnette'];

IconData vehicleIcon(String? v) => switch (v) {
      'voiture' => Icons.directions_car_outlined,
      'velo' => Icons.pedal_bike_outlined,
      'pied' => Icons.directions_walk_outlined,
      'camionnette' => Icons.local_shipping_outlined,
      _ => Icons.two_wheeler_outlined,
    };

String vehicleLabel(String? v) => tr('veh_${v ?? 'moto'}');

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
              context, MaterialPageRoute(builder: (_) => DriverPublicScreen(driverId: d['user_id'] as String))),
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
      MaterialPageRoute(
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
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyDeliveriesScreen())),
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
                                MaterialPageRoute(builder: (_) => DeliveryRequestScreen(driver: d))),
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
class DeliveryRequestScreen extends StatefulWidget {
  final DbRow? driver;
  final String? orderId;
  final String? pickup;
  final String? dropoff;
  final String? details;
  const DeliveryRequestScreen({super.key, this.driver, this.orderId, this.pickup, this.dropoff, this.details});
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
  bool _busy = false;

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
      });
      if (!mounted) return;
      showMsg(context, widget.driver == null ? tr('dj_sent_all') : tr('dj_sent'));
      Navigator.pop(context, true);
      Navigator.push(context, MaterialPageRoute(builder: (_) => DeliveryDetailScreen(jobId: id as String)));
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.driver;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('dj_new'))),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
          if (d != null)
            Row(children: [
              DriverAvatar(d, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Text('${tr('dj_to_driver')} ${d['name'] ?? ''}',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ])
          else
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
              child: Row(children: [
                const Icon(Icons.campaign_outlined),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('dj_to_all'))),
              ]),
            ),
          const SizedBox(height: 18),
          TextFormField(
            controller: _pickup,
            decoration: InputDecoration(
                labelText: tr('dj_pickup'), prefixIcon: const Icon(Icons.trip_origin_rounded, size: 20)),
            validator: (v) => (v ?? '').trim().length < 3 ? tr('required') : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _dropoff,
            decoration: InputDecoration(
                labelText: tr('dj_dropoff'), prefixIcon: const Icon(Icons.location_on_outlined, size: 20)),
            validator: (v) => (v ?? '').trim().length < 3 ? tr('required') : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _details,
            maxLines: 3,
            maxLength: 600,
            decoration: InputDecoration(labelText: tr('dj_details'), hintText: tr('dj_details_hint')),
          ),
          TextFormField(
            controller: _price,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
                labelText: tr('dj_price'), suffixText: tr('tnd'), prefixIcon: const Icon(Icons.payments_outlined, size: 20)),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
                labelText: tr('dj_phone'), hintText: tr('dj_phone_hint'), prefixIcon: const Icon(Icons.call_outlined, size: 20)),
          ),
          const SizedBox(height: 22),
          AppButton(label: tr('dj_send'), loading: _busy, onPressed: _send, icon: Icons.send_outlined),
          const SizedBox(height: 10),
          Text(tr('dj_cash_note'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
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
              context, MaterialPageRoute(builder: (_) => DeliveryDetailScreen(jobId: j['id'] as String)));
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
            if (trailing != null) ...[const SizedBox(height: 12), trailing!],
          ]),
        ),
      ),
    );
  }
}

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

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('delivery_get', params: {'p_job': widget.jobId});
      if (mounted) setState(() { _j = r == null ? null : Map<String, dynamic>.from(r as Map); _loaded = true; });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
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
    final asDriver = j['mine_as_driver'] == true || (j['mine_as_requester'] != true);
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
        actions.addAll([
          AppButton(
              label: s == 'accepted' ? tr('dj_mark_picked') : tr('dj_mark_delivered'),
              icon: s == 'accepted' ? Icons.inventory_2_outlined : Icons.done_all_rounded,
              loading: _busy,
              onPressed: () => _run(() => supabase.rpc('delivery_advance',
                  params: {'p_job': widget.jobId, 'p_status': s == 'accepted' ? 'picked_up' : 'delivered'}))),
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
      }
    } else {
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
                MaterialPageRoute(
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
                    Text((j['shop_name'] as String?) ?? (j['requester_name'] as String?) ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w900)),
                    Text(phone ?? tr('dj_phone_after_accept'), style: TextStyle(color: AppColors.textSecondary)),
                  ]),
                ),
                if (phone != null) ...[
                  IconButton.filledTonal(onPressed: () => callPhone(context, phone), icon: const Icon(Icons.call_outlined)),
                  IconButton.filledTonal(onPressed: () => openWhatsApp(context, phone), icon: const Icon(Icons.chat_outlined)),
                ],
              ]),
            ),
          const SizedBox(height: 20),
          ...actions,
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
  DbRow? _me;
  DbRow? _stats;
  List<DbRow>? _jobs;
  List<DbRow> _active = [];
  Timer? _timer;
  bool _switching = false;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final me = await supabase.rpc('my_driver_profile');
      final m = me == null ? null : Map<String, dynamic>.from(me as Map);
      List<DbRow> jobs = [];
      DbRow? st;
      List<DbRow> active = [];
      if (m?['status'] == 'approved') {
        final r = await supabase.rpc('driver_open_jobs');
        jobs = [for (final x in r as List) Map<String, dynamic>.from(x as Map)];
        st = Map<String, dynamic>.from(await supabase.rpc('driver_stats') as Map);
        active = (await _myDeliveries())
            .where((j) => j['mine_as_driver'] == true && (j['status'] == 'accepted' || j['status'] == 'picked_up'))
            .toList();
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
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => const DriverSetupScreen()));
                    _load();
                  },
                  child: Text(tr('drv_setup_open')),
                ),
              ]),
            ),
          ),
        if (status == 'approved' && setupDone) ...[
          // Grand interrupteur en ligne / hors ligne
          FadeSlideIn(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: online ? brandGradient : null,
                color: online ? null : AppColors.surface,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(children: [
                Icon(online ? Icons.wifi_tethering_rounded : Icons.wifi_tethering_off_rounded,
                    color: online ? Colors.white : AppColors.text, size: 30),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(online ? tr('drv_you_online') : tr('drv_you_offline'),
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: 17, color: online ? Colors.white : AppColors.text)),
                    Text(online ? tr('drv_you_online_sub') : tr('drv_you_offline_sub'),
                        style: TextStyle(fontSize: 12.5, color: online ? Colors.white70 : AppColors.textSecondary)),
                  ]),
                ),
                _switching
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
                    : Switch(value: online, onChanged: _toggle),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          Row(children: [
            _stat(tr('today'), _stats?['today_count'], _stats?['today_amount']),
            const SizedBox(width: 8),
            _stat(tr('drv_week'), _stats?['week_count'], _stats?['week_amount']),
            const SizedBox(width: 8),
            _stat(tr('drv_month'), _stats?['month_count'], _stats?['month_amount']),
          ]),
          if (_active.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(tr('drv_in_progress'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 10),
            for (final j in _active) _JobCard(j: j, onChanged: _load),
          ],
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text(tr('drv_open_jobs'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ]),
          const SizedBox(height: 6),
          if (_jobs!.isEmpty)
            EmptyState(icon: Icons.inbox_outlined, message: online ? tr('drv_no_jobs') : tr('drv_go_online'))
          else
            for (final j in _jobs!)
              _JobCard(
                j: j,
                onChanged: _load,
                trailing: Row(children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () async {
                        try {
                          await supabase.rpc('delivery_respond', params: {'p_job': j['id'], 'p_accept': false});
                        } catch (_) {}
                        _load();
                      },
                      child: Text(tr('dj_decline')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      onPressed: () async {
                        try {
                          await supabase.rpc('delivery_respond', params: {'p_job': j['id'], 'p_accept': true});
                          if (!context.mounted) return;
                          showMsg(context, tr('dj_accepted_ok'));
                          Navigator.push(context,
                              MaterialPageRoute(builder: (_) => DeliveryDetailScreen(jobId: j['id'] as String)));
                        } catch (e) {
                          if (context.mounted) showMsg(context, _errText(e), error: true);
                        }
                        _load();
                      },
                      child: Text(tr('dj_accept')),
                    ),
                  ),
                ]),
              ),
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
      child: l.isEmpty
          ? ListView(children: [EmptyState(icon: Icons.receipt_long_outlined, message: tr('dj_none'))])
          : ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 32 + bottom), children: [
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
      final res = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'], withData: true);
      if (res == null || res.files.isEmpty || !mounted) return;
      final f = res.files.first;
      final bytes = f.bytes;
      final ext = (f.extension ?? '').toLowerCase();
      if (bytes == null || !['jpg', 'jpeg', 'png', 'pdf'].contains(ext)) {
        showMsg(context, tr('file_type'), error: true);
        return;
      }
      setState(() => _busy = true);
      final mime = ext == 'pdf' ? 'application/pdf' : (ext == 'png' ? 'image/png' : 'image/jpeg');
      final light = await shrinkForUpload(bytes, mime);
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('drv_setup_open'))),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : Form(
                key: _form,
                child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 40), children: [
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
                  const SizedBox(height: 20),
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
                  const SizedBox(height: 8),
                  Text(tr('drv_docs'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(tr('drv_docs_sub'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  _docRow('cin', tr('drv_doc_cin')),
                  _docRow('license', tr('drv_doc_license')),
                  const SizedBox(height: 16),
                  AppButton(label: tr('save'), loading: _busy, onPressed: _save),
                ]),
              ),
      );
}
