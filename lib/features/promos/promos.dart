import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import '../plus/saves.dart' show SaveButton;
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_picker.dart' show LocationChip;
import '../geo/location_controller.dart';
import '../map/user_location.dart';
import '../pro/pro_errors.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl, pickAndUploadProPhoto, removeProPhotoQuietly;
import '../search/pro_profile_screen.dart';
import '../../core/art.dart';
import '../../core/glass.dart';

/// Promotions (publicités) des commerces et des pros, visibles par les clients après validation de l'admin.
class PromoRepo {
  /// Promos de la zone choisie (gouvernorat + délégation) ; sans zone : autour de [at].
  static Future<List<DbRow>> near(
      {LatLng? at, int? governorateId, int? delegationId, String? owner, double maxKm = 15}) async {
    final data = await supabase.rpc('promotions_near', params: {
      'p_lat': at?.latitude,
      'p_lng': at?.longitude,
      'p_max_km': maxKm,
      'p_governorate': governorateId,
      'p_delegation': governorateId == null ? null : delegationId,
      'p_owner': owner,
      'p_limit': 30,
    });
    return List<DbRow>.from((data as List?) ?? const []);
  }

  static Future<List<DbRow>> mine() async {
    final data = await supabase.rpc('my_promotions');
    return List<DbRow>.from((data as List?) ?? const []);
  }

  static Future<void> save({String? id, required String title, String? body, String? image, required DateTime ends}) async {
    await supabase.rpc('save_promotion', params: {
      'p_id': id,
      'p_title': title,
      'p_body': body,
      'p_image': image,
      'p_ends': '${ends.year.toString().padLeft(4, '0')}-${ends.month.toString().padLeft(2, '0')}-${ends.day.toString().padLeft(2, '0')}',
    });
  }

  static Future<void> delete(String id) => supabase.rpc('delete_promotion', params: {'p_id': id});
}

String _date(dynamic iso) {
  final d = DateTime.tryParse('$iso');
  if (d == null) return '';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
}

/// Point de référence pour les distances : le centre de la zone choisie par le client,
/// sinon la position du téléphone (sans rien demander).
Future<LatLng?> zoneOrGps() async => await LocationController.i.center() ?? await quietLocation();

/// Position du téléphone sans rien demander (seulement si déjà autorisée).
Future<LatLng?> quietLocation() async {
  try {
    final perm = await Geolocator.checkPermission();
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    if (perm != LocationPermission.always && perm != LocationPermission.whileInUse) return null;
    final last = await Geolocator.getLastKnownPosition();
    final pos = last ??
        await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium, timeLimit: Duration(seconds: 8)));
    return LatLng(pos.latitude, pos.longitude);
  } catch (_) {
    return null;
  }
}

/// Carte d'une promotion (côté client).
class PromoCard extends StatelessWidget {
  final DbRow promo;
  final bool compact;
  const PromoCard({super.key, required this.promo, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final img = (promo['image_path'] as String?) ?? (promo['cover_path'] as String?) ?? (promo['photo_path'] as String?);
    final commerce = promo['account_kind'] == 'commerce';
    final dist = promo['distance_km'] as num?;
    final h = compact ? 110.0 : 170.0;
    return Pressable(
      scale: 0.98,
      child: Material(
        color: AppColors.card,
        elevation: 3,
        shadowColor: Colors.black26,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            tapFeedback();
            Navigator.push(context, LenaRoute(builder: (_) => ProProfileScreen(proId: promo['owner_id'] as String)));
          },
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Stack(children: [
              SizedBox(
                height: h,
                width: double.infinity,
                child: img == null
                    ? Container(
                        decoration: BoxDecoration(color: AppColors.primary),
                        alignment: Alignment.center,
                        child: const Text('🔥', style: TextStyle(fontSize: 46)),
                      )
                    : Image.network(publicPhotoUrl(img), fit: BoxFit.cover,
                        errorBuilder: (context, error, stack) => Container(color: AppColors.soft, alignment: Alignment.center, child: const Text('🔥', style: TextStyle(fontSize: 40)))),
              ),
              PositionedDirectional(
                start: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(20)),
                  child: Text('🔥 ${tr('promo_word')}', style: TextStyle(color: AppColors.onPrimary, fontWeight: FontWeight.w900, fontSize: 11.5)),
                ),
              ),
              PositionedDirectional(
                end: 10,
                top: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
                  child: Text('${tr('promo_until')} ${_date(promo['ends_at'])}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11.5)),
                ),
              ),
              if (promo['id'] is String)
                PositionedDirectional(
                  end: 10,
                  bottom: 10,
                  child: SaveButton(kind: 'promotion', refId: promo['id'] as String, onImage: true),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text((promo['title'] as String?) ?? '', maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, height: 1.2)),
                if (!compact && ((promo['body'] as String?) ?? '').isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(promo['body'] as String, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.textSecondary)),
                ],
                const SizedBox(height: 6),
                Row(children: [
                  Text(commerce ? '🏪' : '🛠️', style: const TextStyle(fontSize: 14)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text((promo['business_name'] as String?) ?? '', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
                  if (dist != null) Text('${dist.toStringAsFixed(dist < 10 ? 1 : 0)} ${tr('km')}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Bandeau « Promos de ma 7ouma » sur l'accueil du client.
class HomePromosStrip extends StatefulWidget {
  final VoidCallback onSeeAll;
  const HomePromosStrip({super.key, required this.onSeeAll});
  @override
  State<HomePromosStrip> createState() => _HomePromosStripState();
}

class _HomePromosStripState extends State<HomePromosStrip> {
  List<DbRow>? _items;

  @override
  void initState() {
    super.initState();
    _load();
    LocationController.i.addListener(_load);
  }

  @override
  void dispose() {
    LocationController.i.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final at = await zoneOrGps();
      final loc = LocationController.i;
      final list = await PromoRepo.near(at: at, governorateId: loc.governorateId, delegationId: loc.delegationId);
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(child: Text('🔥 ${tr('promos_houma')}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
        TextButton(onPressed: widget.onSeeAll, child: Text('${tr('see_all')} ›')),
      ]),
      const SizedBox(height: 6),
      SizedBox(
        height: 214,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => SizedBox(width: 250, child: PromoCard(promo: items[i], compact: true)),
        ),
      ),
      const SizedBox(height: 22),
    ]);
  }
}

/// Onglet « Promos » du client : les promotions de sa 7ouma.
class PromosTab extends StatefulWidget {
  const PromosTab({super.key});
  @override
  State<PromosTab> createState() => _PromosTabState();
}

class _PromosTabState extends State<PromosTab> {
  List<DbRow>? _items;
  LatLng? _at;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load(first: true);
    LocationController.i.addListener(_zoneChanged);
  }

  @override
  void dispose() {
    LocationController.i.removeListener(_zoneChanged);
    super.dispose();
  }

  // Le client a changé de zone : on montre les promos de la nouvelle zone
  void _zoneChanged() {
    if (!mounted) return;
    setState(() => _items = null);
    _load(first: true);
  }

  Future<void> _load({bool first = false}) async {
    setState(() => _failed = false);
    try {
      final loc = LocationController.i;
      if (first) _at = loc.governorateId != null ? await loc.center() : await quietLocation();
      final list = await PromoRepo.near(
          at: _at, governorateId: loc.governorateId, delegationId: loc.delegationId, maxKm: 15);
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _locate() async {
    final p = await getUserLocation(context);
    if (p == null || !mounted) return;
    setState(() { _at = p; _items = null; });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: (const EdgeInsets.fromLTRB(20, 4, 20, 28)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
        Text(tr('promos_houma'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(_at == null ? tr('promos_sub_zone') : tr('promos_sub_near'), style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 6),
        // La zone choisie : la changer ici change toutes les promos
        const LocationChip(),
        const SizedBox(height: 12),
        if (_at == null && LocationController.i.governorateId == null) ...[
          AppButton(label: tr('my_houma'), icon: Icons.my_location_rounded, secondary: true, onPressed: _locate),
          const SizedBox(height: 16),
        ],
        if (_failed)
          Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
        else if (items == null)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Column(children: [
              const Text('🏷️', style: TextStyle(fontSize: 52)),
              const SizedBox(height: 10),
              Text(tr('promos_empty'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
            ]),
          )
        else
          for (final (i, p) in items.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: FadeSlideIn(delayMs: (i * 60).clamp(0, 400), child: PromoCard(promo: p)),
            ),
      ]),
    );
  }
}

/// Promotions d'un pro ou commerce, sur sa fiche publique.
class OwnerPromos extends StatefulWidget {
  final String ownerId;
  const OwnerPromos({super.key, required this.ownerId});
  @override
  State<OwnerPromos> createState() => _OwnerPromosState();
}

class _OwnerPromosState extends State<OwnerPromos> {
  List<DbRow> _items = const [];

  @override
  void initState() {
    super.initState();
    PromoRepo.near(owner: widget.ownerId).then((v) {
      if (mounted) setState(() => _items = v);
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('🔥 ${tr('promos_word')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        for (final p in _items) Padding(padding: const EdgeInsets.only(bottom: 10), child: PromoCard(promo: p, compact: true)),
      ]),
    );
  }
}

Color _statusColor(String s) => switch (s) {
      'approved' => AppColors.green,
      'pending' => AppColors.warning,
      'rejected' || 'hidden' => AppColors.error,
      _ => AppColors.textSecondary,
    };

/// Onglet « Mes promos » du pro / commerce.
class MyPromosTab extends StatefulWidget {
  const MyPromosTab({super.key});
  @override
  State<MyPromosTab> createState() => _MyPromosTabState();
}

class _MyPromosTabState extends State<MyPromosTab> {
  List<DbRow>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final list = await PromoRepo.mine();
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _edit([DbRow? p]) async {
    final saved = await Navigator.push<bool>(context, LenaRoute(builder: (_) => PromoEditScreen(promo: p)));
    if (saved == true) _load();
  }

  Future<void> _delete(DbRow p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('promo_delete_q')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('delete'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await PromoRepo.delete(p['id'] as String);
      await removeProPhotoQuietly(p['image_path'] as String?);
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: (const EdgeInsets.fromLTRB(20, 4, 20, 28)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
        Text(tr('my_promos'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(tr('my_promos_sub'), style: TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 14),
        AppButton(label: tr('promo_new'), icon: Icons.add_rounded, onPressed: () => _edit()),
        const SizedBox(height: 18),
        if (_failed)
          Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
        else if (items == null)
          const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 30),
            child: Column(children: [
              const Text('📣', style: TextStyle(fontSize: 52)),
              const SizedBox(height: 10),
              Text(tr('my_promos_empty'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
            ]),
          )
        else
          for (final p in items)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(18), border: Border.all(color: AppColors.border)),
              clipBehavior: Clip.antiAlias,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (p['image_path'] != null)
                  SizedBox(
                    height: 130,
                    width: double.infinity,
                    child: Image.network(publicPhotoUrl(p['image_path'] as String), fit: BoxFit.cover,
                        errorBuilder: (context, error, stack) => ColoredBox(color: AppColors.soft)),
                  ),
                Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text((p['title'] as String?) ?? '', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                      StatusBadge(label: tr('promo_st_${p['status']}'), color: _statusColor(p['status'] as String)),
                    ]),
                    const SizedBox(height: 4),
                    Text('${tr('promo_until')} ${_date(p['ends_at'])}', style: TextStyle(color: AppColors.textSecondary)),
                    if (((p['review_note'] as String?) ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('${tr('review_note')} ${p['review_note']}', style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w600)),
                    ],
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(onPressed: () => _edit(p), icon: const Icon(Icons.edit_rounded, size: 18), label: Text(tr('edit'))),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(onPressed: () => _delete(p), icon: const Icon(Icons.delete_outline_rounded, size: 18), label: Text(tr('delete'))),
                      ),
                    ]),
                  ]),
                ),
              ]),
            ),
      ]),
    );
  }
}

/// Créer / modifier une promotion. Elle sera visible après validation par l'équipe Houmti.
class PromoEditScreen extends StatefulWidget {
  final DbRow? promo;
  const PromoEditScreen({super.key, this.promo});
  @override
  State<PromoEditScreen> createState() => _PromoEditScreenState();
}

class _PromoEditScreenState extends State<PromoEditScreen> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: (widget.promo?['title'] as String?) ?? '');
  late final _body = TextEditingController(text: (widget.promo?['body'] as String?) ?? '');
  late String? _image = widget.promo?['image_path'] as String?;
  late DateTime _ends = DateTime.tryParse('${widget.promo?['ends_at']}') ?? DateTime.now().add(const Duration(days: 14));
  bool _busy = false;
  final List<String> _uploaded = [];

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final path = await pickAndUploadProPhoto(context, 'promo');
    if (path == null) return;
    _uploaded.add(path);
    setState(() => _image = path);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _ends.isBefore(now) ? now : _ends,
      firstDate: now,
      lastDate: now.add(const Duration(days: 60)),
    );
    if (d != null) setState(() => _ends = d);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await PromoRepo.save(
        id: widget.promo?['id'] as String?,
        title: _title.text.trim(),
        body: _body.text.trim().isEmpty ? null : _body.text.trim(),
        image: _image,
        ends: _ends,
      );
      // Photos choisies puis remplacées : on les efface
      for (final u in _uploaded) {
        if (u != _image) await removeProPhotoQuietly(u);
      }
      final old = widget.promo?['image_path'] as String?;
      if (old != null && old != _image) await removeProPhotoQuietly(old);
      if (!mounted) return;
      showMsg(context, tr('promo_sent'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(widget.promo == null ? tr('promo_new') : tr('promo_edit'))),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
              Pressable(
                scale: 0.98,
                child: GestureDetector(
                  onTap: _busy ? null : _pickImage,
                  child: Container(
                    height: 180,
                    decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
                    clipBehavior: Clip.antiAlias,
                    child: _image == null
                        ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.add_photo_alternate_outlined, size: 44, color: AppColors.primary),
                            const SizedBox(height: 8),
                            Text(tr('promo_photo'), style: const TextStyle(fontWeight: FontWeight.w700)),
                          ])
                        : Stack(fit: StackFit.expand, children: [
                            Image.network(publicPhotoUrl(_image!), fit: BoxFit.cover),
                            PositionedDirectional(
                              end: 10,
                              bottom: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(20)),
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.photo_camera_rounded, size: 16),
                                  const SizedBox(width: 6),
                                  Text(tr('change_photo'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
                                ]),
                              ),
                            ),
                          ]),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              TextFormField(
                controller: _title,
                maxLength: 80,
                decoration: InputDecoration(labelText: tr('promo_field_title'), hintText: tr('promo_title_hint')),
                validator: (v) => (v ?? '').trim().length < 3 ? tr('required') : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _body,
                maxLength: 500,
                maxLines: 4,
                decoration: InputDecoration(labelText: tr('promo_body')),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const ArtIcon(Icons.event_rounded),
                title: Text(tr('promo_ends')),
                subtitle: Text('${_ends.day.toString().padLeft(2, '0')}/${_ends.month.toString().padLeft(2, '0')}/${_ends.year}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _pickDate,
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
                child: Text(tr('promo_review_note'), style: const TextStyle(fontSize: 13)),
              ),
              const SizedBox(height: 18),
              AppButton(label: tr('promo_send'), icon: Icons.send_rounded, loading: _busy, onPressed: _save),
            ]),
          ),
        ),
      );
}
