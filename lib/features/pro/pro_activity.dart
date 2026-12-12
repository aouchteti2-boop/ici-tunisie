import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/acting_shop.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../catalog/catalog_repo.dart';
import '../reviews/review_screens.dart';
import '../subscription/payments_screens.dart';
import '../subscription/subscription_screens.dart';
import 'price.dart';
import 'pro_errors.dart';
import 'pro_extras.dart';
import 'pro_screens.dart';
import '../../core/art.dart';
import '../../core/glass.dart';

// Onglet « Mon activité » : disponible seulement après l'approbation du dossier
class ActivityTab extends StatefulWidget {
  const ActivityTab({super.key});
  @override
  State<ActivityTab> createState() => _ActivityTabState();
}

class _ActivityTabState extends State<ActivityTab> {
  bool? _approved;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final pro = await ensureProRow();
      if (mounted) setState(() { _approved = pro['status'] == 'approved'; _failed = false; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))));
    }
    final ok = _approved;
    if (ok == null) return const Center(child: CircularProgressIndicator());
    if (!ok) return EmptyState(icon: Icons.lock_outline, message: tr('activity_after_approval'));
    return ListView(padding: const EdgeInsets.all(16), children: [
      _tile(Icons.handyman_outlined, tr('services'), const ServicesScreen()),
      const SizedBox(height: 8),
      _tile(Icons.calendar_month_outlined, tr('calendar'), const AvailabilityScreen()),
      const SizedBox(height: 8),
      _tile(Icons.photo_library_outlined, tr('portfolio'), const PortfolioScreen()),
      const SizedBox(height: 8),
      _tile(Icons.map_outlined, tr('areas_section'), const ZonesScreen()),
      const SizedBox(height: 8),
      _tile(Icons.badge_outlined, tr('public_profile'), const PublicProfileScreen()),
      const SizedBox(height: 8),
      _tile(Icons.star_outline, tr('reviews'), const ProReviewsScreen()),
      const SizedBox(height: 8),
      _tile(Icons.workspace_premium_outlined, tr('subscription'), const SubscriptionScreen()),
      const SizedBox(height: 8),
      _tile(Icons.payments_outlined, tr('revenue'), const PaymentsScreen(asPro: true)),
    ]);
  }

  Widget _tile(IconData icon, String title, Widget page) => Card(
        elevation: 0,
        color: AppColors.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: AppColors.border)),
        child: ListTile(
          leading: ArtIcon(icon),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => Navigator.push(context, LenaRoute(builder: (_) => page)),
        ),
      );
}

// P17 / P18 — Mes services et tarifs
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});
  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  final String _uid = myUid;
  List<DbRow>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase
          .from('services')
          .select('*, categories(name_fr, name_ar)')
          .eq('user_id', _uid)
          .order('created_at', ascending: false);
      if (mounted) setState(() { _items = List<DbRow>.from(data); _failed = false; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _edit([DbRow? s]) async {
    final saved = await Navigator.push<bool>(context, LenaRoute(builder: (_) => ServiceFormScreen(service: s)));
    if (saved == true) _load();
  }

  Future<void> _toggle(DbRow s, bool on) async {
    try {
      await supabase.from('services').update({'is_active': on}).eq('id', s['id']);
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('services'))),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.add_rounded), label: Text(tr('add_service'))),
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? EmptyState(icon: Icons.handyman_outlined, message: tr('no_services'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final s = items[i];
                        final active = s['is_active'] == true;
                        final cat = nameOf(Map<String, dynamic>.from(s['categories'] as Map));
                        return Card(
                          elevation: 0,
                          color: AppColors.card,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: AppColors.border)),
                          child: ListTile(
                            title: Row(children: [
                              Flexible(child: Text(s['title'] as String, style: const TextStyle(fontWeight: FontWeight.w600))),
                              if (!active) ...[const SizedBox(width: 8), StatusBadge(label: tr('inactive'), color: AppColors.textSecondary)],
                            ]),
                            subtitle: Text('$cat · ${formatPrice(s['price_type'] as String, s['price'] as num?)}'),
                            onTap: () => _edit(s),
                            trailing: Switch(value: active, onChanged: (v) => _toggle(s, v)),
                          ),
                        );
                      },
                    ),
    );
  }
}

class ServiceFormScreen extends StatefulWidget {
  final DbRow? service;
  const ServiceFormScreen({super.key, this.service});
  @override
  State<ServiceFormScreen> createState() => _ServiceFormScreenState();
}

class _ServiceFormScreenState extends State<ServiceFormScreen> {
  final String _uid = myUid;
  late final _title = TextEditingController(text: widget.service?['title'] ?? '');
  late final _desc = TextEditingController(text: widget.service?['description'] ?? '');
  late final _price = TextEditingController(text: widget.service?['price'] == null ? '' : fmtNum(widget.service!['price'] as num));
  late final _travel = TextEditingController(text: widget.service?['travel_fee'] == null ? '' : fmtNum(widget.service!['travel_fee'] as num));
  late final _cond = TextEditingController(text: widget.service?['conditions'] ?? '');
  List<DbRow> _cats = [];
  List<DbRow> _subs = [];
  late String? _cat = widget.service?['category_id'] as String?;
  late String? _sub = widget.service?['subcategory_id'] as String?;
  late String _type = (widget.service?['price_type'] as String?) ?? 'fixed';
  late bool _active = widget.service?['is_active'] != false;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    for (final c in [_title, _desc, _price, _travel, _cond]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _init() async {
    try {
      final sel = await supabase.from('professional_categories').select('category_id').eq('user_id', _uid);
      final ids = {for (final r in sel) r['category_id'] as String};
      final all = await CatalogRepo.categories();
      final cats = all.where((c) => ids.contains(c['id'])).toList();
      final subs = _cat == null ? <DbRow>[] : await CatalogRepo.subcategories(_cat!);
      if (mounted) setState(() { _cats = cats; _subs = subs; _loading = false; });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickCat(String? c) async {
    setState(() { _cat = c; _sub = null; _subs = []; });
    if (c == null) return;
    try {
      final subs = await CatalogRepo.subcategories(c);
      if (mounted) setState(() => _subs = subs);
    } catch (_) {}
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.length < 2 || _cat == null) {
      showMsg(context, tr('required'), error: true);
      return;
    }
    double? price;
    if (_type != 'quote') {
      price = parsePrice(_price.text);
      if (price == null) {
        showMsg(context, tr('invalid_price'), error: true);
        return;
      }
    }
    double? travel;
    if (_travel.text.trim().isNotEmpty) {
      travel = double.tryParse(_travel.text.trim().replaceAll(',', '.'));
      if (travel == null || travel < 0) {
        showMsg(context, tr('invalid_price'), error: true);
        return;
      }
    }
    String? n(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final data = {
      'category_id': _cat,
      'subcategory_id': _sub,
      'title': title,
      'description': n(_desc),
      'price_type': _type,
      'price': price,
      'travel_fee': travel,
      'conditions': n(_cond),
      'is_active': _active,
    };
    setState(() => _saving = true);
    try {
      final id = widget.service?['id'];
      if (id == null) {
        await supabase.from('services').insert({...data, 'user_id': _uid});
      } else {
        await supabase.from('services').update(data).eq('id', id);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(widget.service == null ? tr('add_service') : tr('edit_service')));
    if (_loading) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    if (_cats.isEmpty) return Scaffold(appBar: bar, body: EmptyState(icon: Icons.category_outlined, message: tr('need_category')));
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(24), children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: DropdownButtonFormField<String>(
              initialValue: _cat,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('service_category')),
              items: [for (final c in _cats) DropdownMenuItem(value: c['id'] as String, child: Text(nameOf(c)))],
              onChanged: _pickCat,
            ),
          ),
          if (_subs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: DropdownButtonFormField<String>(
                key: ValueKey('sub-$_cat'),
                initialValue: _sub,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('service_subcategory')),
                items: [for (final s in _subs) DropdownMenuItem(value: s['id'] as String, child: Text(nameOf(s)))],
                onChanged: (v) => setState(() => _sub = v),
              ),
            ),
          AppField(controller: _title, label: tr('service_title')),
          AppField(controller: _desc, label: tr('description'), maxLines: 3),
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: DropdownButtonFormField<String>(
              initialValue: _type,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('price_type')),
              items: [
                DropdownMenuItem(value: 'fixed', child: Text(tr('price_fixed'))),
                DropdownMenuItem(value: 'from', child: Text(tr('price_from'))),
                DropdownMenuItem(value: 'hourly', child: Text(tr('price_hourly'))),
                DropdownMenuItem(value: 'quote', child: Text(tr('price_quote'))),
              ],
              onChanged: (v) => setState(() => _type = v ?? 'fixed'),
            ),
          ),
          if (_type != 'quote') AppField(controller: _price, label: tr('price_tnd'), keyboard: const TextInputType.numberWithOptions(decimal: true)),
          AppField(controller: _travel, label: tr('travel_fee'), keyboard: const TextInputType.numberWithOptions(decimal: true)),
          AppField(controller: _cond, label: tr('conditions'), maxLines: 3),
          SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr('service_active')), value: _active, onChanged: (v) => setState(() => _active = v)),
          const SizedBox(height: 8),
          AppButton(label: tr('save'), loading: _saving, onPressed: _save),
        ]),
      ),
    );
  }
}

// P16 — Disponibilités : horaires de la semaine + dates bloquées
class AvailabilityScreen extends StatefulWidget {
  const AvailabilityScreen({super.key});
  @override
  State<AvailabilityScreen> createState() => _AvailabilityScreenState();
}

class _AvailabilityScreenState extends State<AvailabilityScreen> {
  final String _uid = myUid;
  List<DbRow> _rules = [];
  List<DbRow> _blocks = [];
  bool _loading = true;
  bool _failed = false;

  static const _daysFr = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
  static const _daysAr = ['الاثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة', 'السبت', 'الأحد'];

  String _day(int weekday) => (L10n.i.locale.languageCode == 'ar' ? _daysAr : _daysFr)[weekday - 1];
  String _two(int v) => v.toString().padLeft(2, '0');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final today = DateTime.now();
      final rules = await supabase.from('availability_rules').select().eq('user_id', _uid).order('weekday').order('start_time');
      final blocks = await supabase
          .from('availability_blocks')
          .select()
          .eq('user_id', _uid)
          .gte('block_date', '${today.year}-${_two(today.month)}-${_two(today.day)}')
          .order('block_date');
      if (mounted) setState(() { _rules = List<DbRow>.from(rules); _blocks = List<DbRow>.from(blocks); _loading = false; _failed = false; });
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; });
    }
  }

  Future<TimeOfDay?> _pickTime(String help, TimeOfDay initial) => showTimePicker(
        context: context,
        initialTime: initial,
        helpText: help,
        builder: (ctx, child) => MediaQuery(data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true), child: child!),
      );

  Future<void> _addRange(int weekday) async {
    final start = await _pickTime(tr('start_time'), const TimeOfDay(hour: 9, minute: 0));
    if (start == null || !mounted) return;
    final end = await _pickTime(tr('end_time'), const TimeOfDay(hour: 17, minute: 0));
    if (end == null || !mounted) return;
    if (end.hour * 60 + end.minute <= start.hour * 60 + start.minute) {
      showMsg(context, tr('end_before_start'), error: true);
      return;
    }
    try {
      await supabase.from('availability_rules').insert({
        'user_id': _uid,
        'weekday': weekday,
        'start_time': '${_two(start.hour)}:${_two(start.minute)}:00',
        'end_time': '${_two(end.hour)}:${_two(end.minute)}:00',
      });
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  /// Remplir la semaine en un geste (remplace les horaires actuels, après confirmation)
  Future<void> _preset(List<int> days, TimeOfDay? from, TimeOfDay? to) async {
    var start = from, end = to;
    if (start == null || end == null) {
      start = await _pickTime(tr('start_time'), const TimeOfDay(hour: 8, minute: 0));
      if (start == null || !mounted) return;
      end = await _pickTime(tr('end_time'), const TimeOfDay(hour: 20, minute: 0));
      if (end == null || !mounted) return;
      if (end.hour * 60 + end.minute <= start.hour * 60 + start.minute) {
        showMsg(context, tr('end_before_start'), error: true);
        return;
      }
    }
    if (_rules.isNotEmpty) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          content: Text(tr('hp_replace_q')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('confirm'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await supabase.from('availability_rules').delete().eq('user_id', _uid);
      await supabase.from('availability_rules').insert([
        for (final w in days)
          {
            'user_id': _uid,
            'weekday': w,
            'start_time': '${_two(start.hour)}:${_two(start.minute)}:00',
            'end_time': '${_two(end.hour)}:${_two(end.minute)}:00',
          }
      ]);
      await _load();
      if (mounted) showMsg(context, tr('saved'));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _removeRange(String id) async {
    try {
      await supabase.from('availability_rules').delete().eq('id', id);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _addBlock() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: now, firstDate: now, lastDate: now.add(const Duration(days: 365)));
    if (d == null) return;
    try {
      await supabase.from('availability_blocks').insert({'user_id': _uid, 'block_date': '${d.year}-${_two(d.month)}-${_two(d.day)}'});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _removeBlock(String id) async {
    try {
      await supabase.from('availability_blocks').delete().eq('id', id);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  String _hm(String t) => t.length >= 5 ? t.substring(0, 5) : t;

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(tr('calendar')));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    if (_loading) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          // Remplir en un geste
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFF1565D8).withValues(alpha: 0.07), borderRadius: BorderRadius.circular(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr('hp_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 2),
              Text(tr('hp_sub'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ActionChip(
                    label: Text(tr('hp_every_day')),
                    onPressed: () => _preset(const [1, 2, 3, 4, 5, 6, 7],
                        const TimeOfDay(hour: 8, minute: 0), const TimeOfDay(hour: 20, minute: 0))),
                ActionChip(
                    label: Text(tr('hp_mon_sat')),
                    onPressed: () => _preset(const [1, 2, 3, 4, 5, 6],
                        const TimeOfDay(hour: 8, minute: 0), const TimeOfDay(hour: 18, minute: 0))),
                ActionChip(
                    label: Text(tr('hp_mon_fri')),
                    onPressed: () => _preset(const [1, 2, 3, 4, 5],
                        const TimeOfDay(hour: 9, minute: 0), const TimeOfDay(hour: 17, minute: 0))),
                ActionChip(
                    avatar: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text(tr('hp_custom')),
                    onPressed: () => _preset(const [1, 2, 3, 4, 5, 6, 7], null, null)),
              ]),
            ]),
          ),
          Text(tr('weekly_hours'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
          const SizedBox(height: 8),
          for (var w = 1; w <= 7; w++)
            Card(
              elevation: 0,
              color: AppColors.card,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: AppColors.border)),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 84, child: Text(_day(w), style: const TextStyle(fontWeight: FontWeight.w600))),
                  Expanded(
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final r in _rules.where((r) => r['weekday'] == w))
                        InputChip(
                          label: Text('${_hm(r['start_time'] as String)} - ${_hm(r['end_time'] as String)}'),
                          onDeleted: () => _removeRange(r['id'] as String),
                        ),
                      if (!_rules.any((r) => r['weekday'] == w)) Text(tr('closed'), style: TextStyle(color: AppColors.textSecondary)),
                    ]),
                  ),
                  IconButton(tooltip: tr('add_hours'), icon: Icon(Icons.add_circle_outline_rounded, color: AppColors.primary), onPressed: () => _addRange(w)),
                ]),
              ),
            ),
          const SizedBox(height: 20),
          Text(tr('blocked_days'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
          const SizedBox(height: 8),
          if (_blocks.isEmpty) Text(tr('no_blocked_days'), style: TextStyle(color: AppColors.textSecondary)),
          for (final b in _blocks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const ArtIcon(Icons.event_busy_outlined),
              title: Text(b['block_date'] as String),
              trailing: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => _removeBlock(b['id'] as String)),
            ),
          TextButton.icon(onPressed: _addBlock, icon: const Icon(Icons.add_rounded), label: Text(tr('block_day'))),
        ]),
      ),
    );
  }
}
