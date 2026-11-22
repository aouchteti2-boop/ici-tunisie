import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../catalog/catalog_repo.dart';
import '../geo/geo_picker.dart';
import '../geo/geo_repo.dart';
import '../subscription/subscription_screens.dart';
import '../commerce/commerce_bookings.dart'
    show CommerceBookingsScreen, BookingSettingsScreen;
import '../commerce/commerce_products.dart'
    show CommerceProductsScreen, CommerceInvoiceScreen;
import '../commerce/commerce_orders.dart'
    show
        CommerceOrdersScreen,
        CommerceDeliverySettingsScreen,
        CommerceInsightsScreen;
import '../map/position_picker.dart' show PositionPickerScreen;
import 'pro_activity.dart' show AvailabilityScreen;
import 'pro_extras.dart'
    show
        publicPhotoUrl,
        PortfolioScreen,
        pickAndUploadProPhoto,
        removeProPhotoQuietly;
import 'pro_errors.dart' show proErrMsg;

Color proStatusColor(String s) {
  switch (s) {
    case 'approved':
      return AppColors.green;
    case 'pending':
    case 'correction_requested':
      return AppColors.warning;
    case 'rejected':
    case 'suspended':
      return AppColors.error;
    default:
      return AppColors.textSecondary;
  }
}

/// Récupère le dossier du professionnel, ou le crée (brouillon) la première fois.
Future<DbRow> ensureProRow() async {
  final uid = supabase.auth.currentUser!.id;
  final existing = await supabase
      .from('professional_profiles')
      .select()
      .eq('user_id', uid)
      .maybeSingle();
  if (existing != null) return existing;
  final p = await supabase.from('profiles').select().eq('id', uid).single();
  final name = '${p['first_name'] ?? ''} ${p['last_name'] ?? ''}'.trim();
  return await supabase
      .from('professional_profiles')
      .insert({
        'user_id': uid,
        'manager_name': name.isEmpty ? null : name,
        'phone': p['phone'],
        'email': supabase.auth.currentUser!.email,
      })
      .select()
      .single();
}

// P09 / P11 — Accueil professionnel : photo, demandes à traiter en premier, dossier en bas
class ProHomeTab extends StatefulWidget {
  final Widget greeting;
  final VoidCallback? onOpenRequests;
  final VoidCallback? onOpenPromos;
  const ProHomeTab(
      {super.key,
      required this.greeting,
      this.onOpenRequests,
      this.onOpenPromos});
  @override
  State<ProHomeTab> createState() => _ProHomeTabState();
}

class _ProHomeTabState extends State<ProHomeTab> {
  DbRow? _pro;
  int _left = 0;
  int _newRequests = 0;
  int _toAnswer = 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final pro = await ensureProRow();
      final missing = (await supabase.rpc('my_pro_missing_items')) as List;
      var pending = 0, accepted = 0;
      try {
        final rows = await supabase
            .from('request_assignments')
            .select('status')
            .eq('professional_id', supabase.auth.currentUser!.id)
            .inFilter('status', ['pending', 'accepted']);
        for (final r in rows) {
          if (r['status'] == 'pending') pending++;
          if (r['status'] == 'accepted') accepted++;
        }
      } catch (_) {}
      if (mounted)
        setState(() {
          _pro = pro;
          _left = missing.length;
          _newRequests = pending;
          _toAnswer = accepted;
          _failed = false;
        });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open() async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => const DossierScreen()));
    _load();
  }

  bool _coverBusy = false;

  /// Photo de couverture : la photo du local (commerce) ou du travail (pro), en grand en haut.
  Future<void> _changeCover() async {
    final path = await pickAndUploadProPhoto(context, 'cover');
    if (path == null || !mounted) return;
    final old = _pro?['cover_path'] as String?;
    setState(() => _coverBusy = true);
    try {
      await supabase.from('professional_profiles').update(
          {'cover_path': path}).eq('user_id', supabase.auth.currentUser!.id);
      await removeProPhotoQuietly(old);
      await _load();
    } catch (e) {
      await removeProPhotoQuietly(path);
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _coverBusy = false);
    }
  }

  Widget _hero(DbRow pro, String s) {
    final cover = pro['cover_path'] as String?;
    final photo = pro['photo_path'] as String?;
    final name = ((pro['business_name'] as String?) ?? '').trim();
    final commerce = pro['account_kind'] == 'commerce';
    return ClipRRect(
      borderRadius: BorderRadius.circular(26),
      child: SizedBox(
        height: 230,
        child: Stack(fit: StackFit.expand, children: [
          if (cover != null)
            Image.network(publicPhotoUrl(cover),
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) =>
                    const ColoredBox(color: AppColors.dark))
          else
            Container(
              decoration: const BoxDecoration(
                  gradient: LinearGradient(
                      colors: [AppColors.primary, AppColors.dark],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight)),
              alignment: const Alignment(0, -0.35),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(commerce ? '🏪' : '🛠️',
                    style: const TextStyle(fontSize: 46)),
                const SizedBox(height: 6),
                Text(tr('cover_hint'),
                    style: const TextStyle(
                        color: Colors.white70, fontWeight: FontWeight.w600)),
              ]),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0x00000000),
                    Color(0x00000000),
                    Color(0xB3000000)
                  ]),
            ),
          ),
          PositionedDirectional(
            top: 12,
            end: 12,
            child: Pressable(
              child: Material(
                color: Colors.white,
                elevation: 3,
                shape: const StadiumBorder(),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: _coverBusy ? null : _changeCover,
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      _coverBusy
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.photo_camera_rounded,
                              size: 18, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(cover == null ? tr('cover_add') : tr('cover_change'),
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 12.5)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          PositionedDirectional(
            start: 16,
            end: 16,
            bottom: 16,
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: const BoxDecoration(
                    color: Colors.white, shape: BoxShape.circle),
                child: CircleAvatar(
                  radius: 30,
                  backgroundColor: AppColors.soft,
                  backgroundImage: photo == null
                      ? null
                      : NetworkImage(publicPhotoUrl(photo)),
                  child: photo == null
                      ? const Icon(Icons.person_rounded,
                          size: 32, color: AppColors.primary)
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name.isEmpty ? tr('role_pro') : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w900,
                              color: Colors.white)),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(20)),
                        child: Text(tr('status_$s'),
                            style: TextStyle(
                                color: proStatusColor(s),
                                fontWeight: FontWeight.w800,
                                fontSize: 12)),
                      ),
                    ]),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _tile(
          {required String emoji,
          required String value,
          required String label,
          required bool hot,
          VoidCallback? onTap}) =>
      Expanded(
        child: Pressable(
          child: Material(
            color: hot ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: onTap == null
                  ? null
                  : () {
                      tapFeedback();
                      onTap();
                    },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(emoji, style: const TextStyle(fontSize: 26)),
                      const SizedBox(height: 8),
                      if (value.isNotEmpty) ...[
                        Text(value,
                            style: TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.w900,
                                color: hot ? Colors.white : AppColors.text,
                                height: 1)),
                        const SizedBox(height: 4),
                      ],
                      Text(label,
                          style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color:
                                  hot ? Colors.white : AppColors.textSecondary,
                              fontSize: 13)),
                    ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(tr('error_generic')),
        const SizedBox(height: 12),
        FilledButton(onPressed: _load, child: Text(tr('retry'))),
      ]));
    }
    final pro = _pro;
    if (pro == null) return const Center(child: CircularProgressIndicator());
    final s = pro['status'] as String;
    final editable = s == 'draft' || s == 'correction_requested';
    final note = (pro['review_note'] as String?) ?? '';
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            // En-tête : la photo du local / du pro en grand, son nom et son statut
            FadeSlideIn(child: _hero(pro, s)),
            const SizedBox(height: 20),
            if (s == 'approved' && pro['account_kind'] == 'commerce') ...[
              // Commerçant : pas de devis, il soigne sa fiche (horaires, photos, position)
              Text(tr('commerce_tip'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 10),
              Row(children: [
                _tile(
                    emoji: '🕘',
                    value: '',
                    label: tr('my_hours'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const AvailabilityScreen()))),
                const SizedBox(width: 10),
                _tile(
                    emoji: '📸',
                    value: '',
                    label: tr('my_photos'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const PortfolioScreen()))),
                const SizedBox(width: 10),
                _tile(
                    emoji: '📍',
                    value: '',
                    label: tr('my_position'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const PositionPickerScreen()))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _tile(
                    emoji: '📅',
                    value: '',
                    label: tr('cb_my_shop'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const CommerceBookingsScreen(
                                asCommerce: true)))),
                const SizedBox(width: 10),
                _tile(
                    emoji: '⚙️',
                    value: '',
                    label: tr('cb_settings'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const BookingSettingsScreen()))),
                const SizedBox(width: 10),
                _tile(
                    emoji: '📣',
                    value: '',
                    label: tr('my_promos'),
                    hot: false,
                    onTap: widget.onOpenPromos),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _tile(
                    emoji: '🛍️',
                    value: '',
                    label: tr('products_title'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const CommerceProductsScreen()))),
                const SizedBox(width: 10),
                _tile(
                    emoji: '🧾',
                    value: '',
                    label: tr('sales_invoices'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const CommerceInvoiceScreen()))),
                const SizedBox(width: 10),
                _tile(
                    emoji: '🛒',
                    value: '',
                    label: tr('merchant_orders'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                const CommerceOrdersScreen(merchant: true)))),
              ]),
              const SizedBox(height: 10),
              Row(children: [
                _tile(
                    emoji: '🚚',
                    value: '',
                    label: tr('delivery_settings'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                const CommerceDeliverySettingsScreen()))),
                const SizedBox(width: 10),
                _tile(
                    emoji: '📊',
                    value: '',
                    label: tr('commerce_insights'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const CommerceInsightsScreen()))),
                const SizedBox(width: 10),
                _tile(
                    emoji: '📜',
                    value: '',
                    label: tr('merchant_policies'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const CommercePoliciesScreen()))),
              ]),
              const SizedBox(height: 12),
              const SubscriptionBanner(),
              const SizedBox(height: 8),
            ] else if (s == 'approved') ...[
              Row(children: [
                _tile(
                    emoji: '📥',
                    value: '$_newRequests',
                    label: tr('new_requests'),
                    hot: _newRequests > 0,
                    onTap: widget.onOpenRequests),
                const SizedBox(width: 12),
                _tile(
                    emoji: '✅',
                    value: '$_toAnswer',
                    label: tr('accepted_requests'),
                    hot: false,
                    onTap: widget.onOpenRequests),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                _tile(
                    emoji: '📣',
                    value: '',
                    label: tr('my_promos'),
                    hot: false,
                    onTap: widget.onOpenPromos),
                const SizedBox(width: 12),
                _tile(
                    emoji: '📸',
                    value: '',
                    label: tr('my_photos'),
                    hot: false,
                    onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const PortfolioScreen()))),
              ]),
              const SizedBox(height: 12),
              if (_newRequests > 0)
                GestureDetector(
                  onTap: widget.onOpenRequests,
                  child: NextStepBox(text: tr('hint_p_new')),
                ),
              const SubscriptionBanner(),
              const SizedBox(height: 8),
            ],
            // Le dossier : en bas, plus discret (sauf s'il reste des choses à faire)
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                    color: editable ? AppColors.primary : AppColors.border,
                    width: editable ? 1.6 : 1),
              ),
              padding: const EdgeInsets.all(16),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Text('🗂️', style: TextStyle(fontSize: 22)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(tr('pro_dossier'),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 16))),
                      StatusBadge(
                          label: tr('status_$s'), color: proStatusColor(s)),
                    ]),
                    const SizedBox(height: 8),
                    Text(tr('status_msg_$s'),
                        style: const TextStyle(color: AppColors.textSecondary)),
                    if (note.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(tr('review_note'),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(note),
                    ],
                    if (editable && _left > 0) ...[
                      const SizedBox(height: 10),
                      Text('${tr('items_left')} $_left',
                          style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w700)),
                    ],
                    const SizedBox(height: 14),
                    AppButton(
                        label: editable ? tr('complete_file') : tr('open_file'),
                        secondary: !editable,
                        onPressed: _open),
                  ]),
            ),
          ]),
    );
  }
}

class CommercePoliciesScreen extends StatefulWidget {
  const CommercePoliciesScreen({super.key});

  @override
  State<CommercePoliciesScreen> createState() =>
      _CommercePoliciesScreenState();
}

class _CommercePoliciesScreenState extends State<CommercePoliciesScreen> {
  final _returns = TextEditingController();
  final _delivery = TextEditingController();
  final _cancellation = TextEditingController();
  bool _loading = true;
  bool _busy = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _returns.dispose();
    _delivery.dispose();
    _cancellation.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final row = await supabase
          .from('commerce_shop_policies')
          .select()
          .eq('commerce_id', supabase.auth.currentUser!.id)
          .maybeSingle();
      if (!mounted) return;
      _returns.text = (row?['returns_policy'] as String?) ?? '';
      _delivery.text = (row?['delivery_policy'] as String?) ?? '';
      _cancellation.text = (row?['cancellation_policy'] as String?) ?? '';
      setState(() {
        _loading = false;
        _failed = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
      showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('save_commerce_shop_policies', params: {
        'p_returns': _returns.text.trim(),
        'p_delivery': _delivery.text.trim(),
        'p_cancellation': _cancellation.text.trim(),
      });
      if (mounted) showMsg(context, tr('saved'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _policyField(TextEditingController controller, String label) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          decoration: InputDecoration(
            labelText: label,
            alignLabelWithHint: true,
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('merchant_policies'))),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _failed
                ? Center(
                    child: FilledButton(
                        onPressed: () {
                          setState(() {
                            _loading = true;
                            _failed = false;
                          });
                          _load();
                        },
                        child: Text(tr('retry')))
                  )
                : ListView(
                    padding: const EdgeInsets.all(20),
                    children: [
                      Text(tr('merchant_policies_hint'),
                          style: const TextStyle(
                              color: AppColors.textSecondary)),
                      const SizedBox(height: 16),
                      _policyField(_returns, tr('returns_policy')),
                      _policyField(_delivery, tr('delivery_policy')),
                      _policyField(
                          _cancellation, tr('cancellation_policy')),
                      AppButton(
                          label: tr('save'),
                          loading: _busy,
                          onPressed: _save),
                    ],
                  ),
      );
}

/// Petit encadré rouge « à faire maintenant ».
class NextStepBox extends StatelessWidget {
  final String text;
  const NextStepBox({super.key, required this.text});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
            color: AppColors.soft, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Icon(Icons.touch_app_rounded, color: AppColors.primary),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: const TextStyle(
                      color: AppColors.primary, fontWeight: FontWeight.w800))),
          const Icon(Icons.chevron_right_rounded, color: AppColors.primary),
        ]),
      );
}

// P03 à P10 — Dossier : activité, catégories, zones, documents, soumission
class DossierScreen extends StatefulWidget {
  const DossierScreen({super.key});
  @override
  State<DossierScreen> createState() => _DossierScreenState();
}

class _DossierScreenState extends State<DossierScreen> {
  final String _uid = supabase.auth.currentUser!.id;
  final _biz = TextEditingController();
  final _manager = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _desc = TextEditingController();
  final _addr = TextEditingController();
  DbRow? _pro;
  List<DbRow> _cats = [];
  List<DbRow> _areas = [];
  List<DbRow> _docs = [];
  List<DbRow> _types = [];
  List<DbRow> _reqs = [];
  Set<String> _selCats = {};
  String _type = 'independent';
  String _kind = 'service';
  int? _gov;
  int? _del;
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;

  bool get _editable =>
      _pro != null &&
      (_pro!['status'] == 'draft' || _pro!['status'] == 'correction_requested');

  @override
  void initState() {
    super.initState();
    _load(first: true);
  }

  @override
  void dispose() {
    for (final c in [_biz, _manager, _phone, _email, _desc, _addr]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    try {
      final pro = first
          ? await ensureProRow()
          : await supabase
              .from('professional_profiles')
              .select()
              .eq('user_id', _uid)
              .single();
      final cats = await CatalogRepo.categories();
      final sel = await supabase
          .from('professional_categories')
          .select('category_id')
          .eq('user_id', _uid);
      final areas = await supabase
          .from('professional_areas')
          .select(
              '*, governorates(name_fr, name_ar), delegations(name_fr, name_ar)')
          .eq('user_id', _uid);
      final docs = await supabase
          .from('professional_documents')
          .select()
          .eq('user_id', _uid);
      final types =
          await supabase.from('document_types').select().order('sort_order');
      final reqs =
          await supabase.from('category_document_requirements').select();
      if (!mounted) return;
      setState(() {
        _pro = pro;
        _cats = cats;
        _selCats = {for (final r in sel) r['category_id'] as String};
        _areas = List<DbRow>.from(areas);
        _docs = List<DbRow>.from(docs);
        _types = List<DbRow>.from(types);
        _reqs = List<DbRow>.from(reqs);
        if (first) {
          _type = pro['activity_type'] as String;
          _kind = (pro['account_kind'] as String?) ?? 'service';
          _biz.text = pro['business_name'] ?? '';
          _manager.text = pro['manager_name'] ?? '';
          _phone.text = pro['phone'] ?? '';
          _email.text = pro['email'] ?? '';
          _desc.text = pro['description'] ?? '';
          _addr.text = pro['address_text'] ?? '';
          _gov = pro['governorate_id'] as int?;
          _del = pro['delegation_id'] as int?;
        }
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted)
        setState(() {
          _failed = true;
          _loading = false;
        });
    }
  }

  Set<String> get _requiredCodes {
    final s = <String>{
      for (final t in _types)
        if (t['required_by_default'] == true) t['code'] as String
    };
    for (final r in _reqs) {
      if (_selCats.contains(r['category_id']))
        s.add(r['document_code'] as String);
    }
    return s;
  }

  DbRow? _docFor(String code) {
    for (final d in _docs) {
      if (d['type_code'] == code) return d;
    }
    return null;
  }

  void _err() {
    if (mounted) showMsg(context, tr('error_generic'), error: true);
  }

  Future<bool> _saveFields() async {
    final raw = _phone.text.trim();
    final phone = raw.isEmpty ? null : normalizeTnPhone(raw);
    if (raw.isNotEmpty && phone == null) {
      showMsg(context, tr('invalid_phone'), error: true);
      return false;
    }
    String? n(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    try {
      await supabase.from('professional_profiles').update({
        'activity_type': _type,
        'account_kind': _kind,
        'business_name': n(_biz),
        'manager_name': n(_manager),
        'phone': phone,
        'email': n(_email),
        'description': n(_desc),
        'governorate_id': _gov,
        'delegation_id': _del,
        'address_text': n(_addr),
      }).eq('user_id', _uid);
      return true;
    } catch (_) {
      _err();
      return false;
    }
  }

  Future<void> _saveDraft() async {
    setState(() => _busy = true);
    final ok = await _saveFields();
    if (ok && mounted) showMsg(context, tr('saved'));
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _toggleCat(String id, bool on) async {
    try {
      if (on) {
        await supabase
            .from('professional_categories')
            .insert({'user_id': _uid, 'category_id': id});
      } else {
        await supabase
            .from('professional_categories')
            .delete()
            .eq('user_id', _uid)
            .eq('category_id', id);
      }
      await _load();
    } catch (_) {
      _err();
    }
  }

  Future<void> _addArea() async {
    int? g;
    int? d;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
            24, 8, 24, 24 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GeoPicker(
                  requireDelegation: false,
                  onChanged: (gg, dd) {
                    g = gg;
                    d = dd;
                  }),
              AppButton(
                  label: tr('confirm'),
                  onPressed: () => Navigator.pop(ctx, true)),
            ]),
      ),
    );
    if (ok != true || g == null) return;
    try {
      await supabase
          .from('professional_areas')
          .insert({'user_id': _uid, 'governorate_id': g, 'delegation_id': d});
      await _load();
    } catch (_) {
      _err();
    }
  }

  Future<void> _removeArea(String id) async {
    try {
      await supabase.from('professional_areas').delete().eq('id', id);
      await _load();
    } catch (_) {
      _err();
    }
  }

  Future<void> _upload(String code) async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['jpg', 'jpeg', 'png', 'pdf'],
        allowMultiple: false,
        withData: true,
      );
      if (!mounted) return;
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      final nameExtension = f.name.contains('.') ? f.name.split('.').last : '';
      final ext = (f.extension ?? nameExtension).toLowerCase();
      if (bytes == null || !['jpg', 'jpeg', 'png', 'pdf'].contains(ext)) {
        showMsg(context, tr('file_type'), error: true);
        return;
      }
      if (bytes.length > 10 * 1024 * 1024) {
        showMsg(context, tr('file_too_big'), error: true);
        return;
      }
      final mime = ext == 'pdf'
          ? 'application/pdf'
          : (ext == 'png' ? 'image/png' : 'image/jpeg');
      final path = '$_uid/$code/${DateTime.now().millisecondsSinceEpoch}.$ext';
      final old = _docFor(code);
      setState(() => _busy = true);
      await supabase.storage.from('pro-documents').uploadBinary(path, bytes,
          fileOptions: FileOptions(contentType: mime));
      await supabase.from('professional_documents').upsert({
        'user_id': _uid,
        'type_code': code,
        'storage_path': path,
        'file_name': f.name,
        'mime_type': mime,
        'size_bytes': bytes.length,
      }, onConflict: 'user_id,type_code');
      if (old != null) {
        try {
          await supabase.storage
              .from('pro-documents')
              .remove([old['storage_path'] as String]);
        } catch (_) {}
      }
      await _load();
    } catch (_) {
      _err();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _missingLabel(String code) {
    if (code.startsWith('doc:')) {
      final c = code.substring(4);
      for (final t in _types) {
        if (t['code'] == c) return nameOf(t);
      }
      return c;
    }
    const keys = {
      'business_name': 'business_name',
      'manager_name': 'manager_name',
      'phone': 'phone',
      'email': 'email',
      'description': 'description',
      'address': 'base_address',
      'categories': 'categories_section',
      'areas': 'areas_section',
    };
    return tr(keys[code] ?? code);
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      if (!await _saveFields()) return;
      final missing = List<String>.from(
          (await supabase.rpc('my_pro_missing_items')) as List);
      if (missing.isNotEmpty) {
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('missing_title')),
            content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final m in missing) Text('• ${_missingLabel(m)}'),
                ]),
            actions: [
              TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('confirm')))
            ],
          ),
        );
        return;
      }
      if (!mounted) return;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(tr('submit_confirm')),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(tr('cancel'))),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('submit_file'))),
          ],
        ),
      );
      if (ok != true) return;
      await supabase
          .from('professional_profiles')
          .update({'status': 'pending'}).eq('user_id', _uid);
      if (mounted) {
        showMsg(context, tr('submitted'));
        Navigator.pop(context);
      }
    } catch (_) {
      _err();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Carte de choix : prestataire de services ou commerçant.
  Widget _kindCard(String kind, String emoji, String title, String sub) {
    final sel = _kind == kind;
    return Pressable(
      child: Material(
        color: sel ? AppColors.soft : Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: !_editable || sel
              ? null
              : () async {
                  tapFeedback();
                  // Les catégories de l'autre type ne correspondent plus : on les retire
                  for (final c in _cats) {
                    if (_selCats.contains(c['id']) &&
                        (c['kind'] ?? 'service') != kind) {
                      try {
                        await supabase
                            .from('professional_categories')
                            .delete()
                            .eq('user_id', _uid)
                            .eq('category_id', c['id'] as String);
                      } catch (_) {}
                    }
                  }
                  setState(() => _kind = kind);
                  await _saveFields();
                  await _load();
                },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                  color: sel ? AppColors.primary : AppColors.border,
                  width: sel ? 2 : 1),
            ),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text(emoji, style: const TextStyle(fontSize: 26)),
                const Spacer(),
                if (sel)
                  const Icon(Icons.check_circle_rounded,
                      color: AppColors.primary),
              ]),
              const SizedBox(height: 8),
              Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15)),
              const SizedBox(height: 2),
              Text(sub,
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(top: 24, bottom: 8),
        child: Text(title,
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
      );

  Widget _docTile(DbRow t) {
    final code = t['code'] as String;
    final doc = _docFor(code);
    final required = _requiredCodes.contains(code);
    final status = doc?['status'] as String?;
    final note = (doc?['review_note'] as String?) ?? '';
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFFE2E2E2))),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Text(nameOf(t),
                    style: const TextStyle(fontWeight: FontWeight.w600))),
            StatusBadge(
                label: required ? tr('doc_required') : tr('doc_optional'),
                color: required ? AppColors.primary : AppColors.textSecondary),
          ]),
          if (doc != null) ...[
            const SizedBox(height: 6),
            Text(doc['file_name'] ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 6),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: StatusBadge(
                label: status == 'accepted'
                    ? tr('doc_accepted')
                    : (status == 'rejected'
                        ? tr('doc_rejected')
                        : tr('doc_sent')),
                color: status == 'accepted'
                    ? AppColors.green
                    : (status == 'rejected'
                        ? AppColors.error
                        : AppColors.warning),
              ),
            ),
            if (note.isNotEmpty)
              Text(note,
                  style: const TextStyle(color: AppColors.error, fontSize: 12)),
          ],
          if (_editable) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _upload(code),
              icon: const Icon(Icons.upload_file),
              label: Text(doc == null ? tr('upload') : tr('replace')),
            ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bar = AppBar(title: Text(tr('pro_dossier')));
    if (_failed) {
      return Scaffold(
          appBar: bar,
          body: Center(
              child: FilledButton(
                  onPressed: () => _load(first: _pro == null),
                  child: Text(tr('retry')))));
    }
    if (_loading)
      return Scaffold(
          appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final s = _pro!['status'] as String;
    final note = (_pro!['review_note'] as String?) ?? '';
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Row(children: [
            StatusBadge(label: tr('status_$s'), color: proStatusColor(s)),
            if (_busy) ...[
              const SizedBox(width: 12),
              const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
            ],
          ]),
          const SizedBox(height: 8),
          Text(tr('status_msg_$s')),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(tr('review_note'),
                style: const TextStyle(fontWeight: FontWeight.w600)),
            Text(note),
          ],
          _section(tr('kind_section')),
          Row(children: [
            Expanded(
                child: _kindCard('service', '🛠️', tr('i_am_service'),
                    tr('kind_service_sub'))),
            const SizedBox(width: 10),
            Expanded(
                child: _kindCard('commerce', '🏪', tr('i_am_commerce'),
                    tr('kind_commerce_sub'))),
          ]),
          _section(tr('activity_section')),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                  value: 'independent', label: Text(tr('independent'))),
              ButtonSegment(value: 'company', label: Text(tr('company'))),
            ],
            selected: {_type},
            onSelectionChanged:
                _editable ? (v) => setState(() => _type = v.first) : null,
          ),
          const SizedBox(height: 14),
          AppField(
              controller: _biz, label: tr('business_name'), enabled: _editable),
          AppField(
              controller: _manager,
              label: tr('manager_name'),
              enabled: _editable),
          AppField(
              controller: _phone,
              label: tr('phone'),
              keyboard: TextInputType.phone,
              enabled: _editable),
          AppField(
              controller: _email,
              label: tr('email'),
              keyboard: TextInputType.emailAddress,
              enabled: _editable),
          AppField(
              controller: _desc,
              label: tr('description'),
              maxLines: 4,
              enabled: _editable),
          _section(tr('base_address')),
          IgnorePointer(
            ignoring: !_editable,
            child: GeoPicker(
                governorateId: _gov,
                delegationId: _del,
                requireDelegation: false,
                onChanged: (g, d) {
                  _gov = g;
                  _del = d;
                }),
          ),
          AppField(
              controller: _addr, label: tr('address_text'), enabled: _editable),
          _section(tr('categories_section')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final c
                in _cats.where((c) => (c['kind'] ?? 'service') == _kind))
              FilterChip(
                label: Text(nameOf(c)),
                selected: _selCats.contains(c['id']),
                onSelected:
                    _editable ? (v) => _toggleCat(c['id'] as String, v) : null,
              ),
          ]),
          _section(tr('areas_section')),
          for (final a in _areas)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.place_outlined),
              title: Text(a['delegations'] == null
                  ? '${nameOf(Map<String, dynamic>.from(a['governorates'] as Map))} (${tr('whole_governorate')})'
                  : '${nameOf(Map<String, dynamic>.from(a['delegations'] as Map))}, ${nameOf(Map<String, dynamic>.from(a['governorates'] as Map))}'),
              trailing: _editable
                  ? IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => _removeArea(a['id'] as String))
                  : null,
            ),
          if (_editable)
            TextButton.icon(
                onPressed: _addArea,
                icon: const Icon(Icons.add_location_alt_outlined),
                label: Text(tr('add_area'))),
          _section(tr('documents_section')),
          Text(tr('file_type'),
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 8),
          for (final t in _types) ...[_docTile(t), const SizedBox(height: 8)],
          if (_editable) ...[
            const SizedBox(height: 16),
            AppButton(
                label: tr('save_draft'),
                secondary: true,
                loading: _busy,
                onPressed: _saveDraft),
            const SizedBox(height: 12),
            AppButton(
                label: tr('submit_file'), loading: _busy, onPressed: _submit),
          ],
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}
