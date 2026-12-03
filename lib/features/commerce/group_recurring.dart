import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/cart.dart';
import '../../core/config.dart';
import '../../core/contact.dart' show shareText, houmtiSiteUrl;
import '../../core/glass.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../pro/pro_errors.dart';
import '../search/pro_profile_screen.dart';
import 'commerce_orders.dart' show CommerceCheckoutScreen, CommerceOrderDetailScreen;

String _money(num v) => '${v.toStringAsFixed(3)} ${tr('tnd')}';

String _two(int n) => n.toString().padLeft(2, '0');

String _dayShort(int d) => tr('ro_d$d');

String _daysLabel(List<int> days) {
  final s = [...days]..sort();
  if (s.length == 7) return tr('ro_every_day');
  if (s.join(',') == '1,2,3,4,5') return tr('ro_weekdays');
  return s.map(_dayShort).join(' · ');
}

String _when(dynamic iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '—';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final diff = day.difference(today).inDays;
  final h = '${_two(d.hour)}:${_two(d.minute)}';
  if (diff == 0) return '${tr('today')} $h';
  if (diff == 1) return '${tr('ro_tomorrow')} $h';
  return '${_dayShort(d.weekday)} ${_two(d.day)}/${_two(d.month)} $h';
}

// ════════════════════════════════════════════════════════════════════
// A · Commandes régulières
// ════════════════════════════════════════════════════════════════════

/// Choix des jours + heure. Renvoie null si annulé.
Future<({List<int> days, TimeOfDay time})?> _pickSchedule(BuildContext context,
    {List<int>? days, TimeOfDay? time}) {
  final sel = <int>{...(days ?? const [1, 2, 3, 4, 5])};
  var t = time ?? const TimeOfDay(hour: 9, minute: 0);
  return showModalBottomSheet<({List<int> days, TimeOfDay time})>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('ro_btn'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text(tr('ro_hint'), style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 18),
            Text(tr('ro_days'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(_dayShort(d)),
                  selected: sel.contains(d),
                  showCheckmark: false,
                  selectedColor: AppColors.accent,
                  labelStyle: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: sel.contains(d) ? AppColors.onAccent : AppColors.text),
                  onSelected: (v) => set(() => v ? sel.add(d) : sel.remove(d)),
                ),
            ]),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              ActionChip(
                  label: Text(tr('ro_weekdays')),
                  onPressed: () => set(() => sel
                    ..clear()
                    ..addAll([1, 2, 3, 4, 5]))),
              ActionChip(
                  label: Text(tr('ro_every_day')),
                  onPressed: () => set(() => sel
                    ..clear()
                    ..addAll([1, 2, 3, 4, 5, 6, 7]))),
            ]),
            const SizedBox(height: 16),
            Text(tr('ro_time'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              icon: const Icon(Icons.schedule_rounded),
              label: Text('${_two(t.hour)}:${_two(t.minute)}',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              onPressed: () async {
                final p = await showTimePicker(context: ctx, initialTime: t);
                if (p != null) set(() => t = p);
              },
            ),
            const SizedBox(height: 20),
            AppButton(
              label: tr('ro_save'),
              icon: Icons.check_rounded,
              onPressed: sel.isEmpty ? null : () => Navigator.pop(ctx, (days: sel.toList()..sort(), time: t)),
            ),
          ]),
        ),
      ),
    ),
  );
}

String _pgTime(TimeOfDay t) => '${_two(t.hour)}:${_two(t.minute)}:00';

/// Depuis le détail d'une commande : la transformer en commande régulière.
Future<void> makeOrderRecurring(BuildContext context, String orderId) async {
  final s = await _pickSchedule(context);
  if (s == null || !context.mounted) return;
  try {
    await supabase.rpc('recurring_order_from_order',
        params: {'p_order': orderId, 'p_weekdays': s.days, 'p_time': _pgTime(s.time)});
    if (!context.mounted) return;
    showMsg(context, tr('ro_created'));
    Navigator.push(context, MaterialPageRoute(builder: (_) => const RecurringOrdersScreen()));
  } catch (e) {
    if (context.mounted) showMsg(context, proErrMsg(e), error: true);
  }
}

class RecurringOrdersScreen extends StatefulWidget {
  const RecurringOrdersScreen({super.key});
  @override
  State<RecurringOrdersScreen> createState() => _RecurringOrdersScreenState();
}

class _RecurringOrdersScreenState extends State<RecurringOrdersScreen> {
  List<Map<String, dynamic>>? _rows;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase.rpc('my_recurring_orders');
      if (mounted) {
        setState(() {
          _rows = List<Map<String, dynamic>>.from(data as List);
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _update(Map<String, dynamic> r,
      {bool? active, bool? skip, List<int>? days, TimeOfDay? time}) async {
    try {
      await supabase.rpc('recurring_order_update', params: {
        'p_id': r['id'],
        'p_active': active,
        'p_skip_next': skip,
        'p_weekdays': days,
        'p_time': time == null ? null : _pgTime(time),
      });
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('ro_delete_q')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('delete'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc('recurring_order_delete', params: {'p_id': r['id']});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  Widget _card(Map<String, dynamic> r) {
    final active = r['active'] == true;
    final skip = r['skip_next'] == true;
    final days = [for (final d in (r['weekdays'] as List? ?? const [])) (d as num).toInt()];
    final tp = '${r['time_of_day'] ?? '09:00'}'.split(':');
    final time = TimeOfDay(hour: int.tryParse(tp[0]) ?? 9, minute: int.tryParse(tp.length > 1 ? tp[1] : '0') ?? 0);
    final items = (r['items'] as List? ?? const []);
    final nItems = items.fold<int>(0, (s, e) => s + ((e as Map)['quantity'] as num? ?? 0).toInt());
    final err = r['last_error'] as String?;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(13)),
            child: Icon(Icons.event_repeat_rounded, color: AppColors.onAccent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${r['shop'] ?? r['title'] ?? ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              Text('${_daysLabel(days)} · ${_two(time.hour)}:${_two(time.minute)}',
                  style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
            ]),
          ),
          Switch.adaptive(value: active, onChanged: (v) => _update(r, active: v)),
        ]),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 6, children: [
          _pill(Icons.shopping_bag_outlined, tr('go_items_n').replaceAll('{n}', '$nItems')),
          _pill(r['fulfillment'] == 'delivery' ? Icons.delivery_dining_outlined : Icons.storefront_outlined,
              tr(r['fulfillment'] == 'delivery' ? 'delivery' : 'pickup')),
          if (active)
            _pill(Icons.update_rounded,
                skip ? tr('ro_skipped') : '${tr('ro_next')} : ${_when(r['next_run_at'])}',
                red: skip)
          else
            _pill(Icons.pause_circle_outline_rounded, tr('ro_paused')),
        ]),
        if (err != null && err.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text('${tr('ro_last_error')} : $err',
              style: const TextStyle(color: AppColors.error, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
        const SizedBox(height: 8),
        Wrap(spacing: 4, children: [
          if (active)
            TextButton.icon(
              onPressed: () => _update(r, skip: !skip),
              icon: Icon(skip ? Icons.undo_rounded : Icons.skip_next_rounded, size: 18),
              label: Text(skip ? tr('ro_unskip') : tr('ro_skip')),
            ),
          TextButton.icon(
            onPressed: () async {
              final s = await _pickSchedule(context, days: days, time: time);
              if (s != null) _update(r, days: s.days, time: s.time);
            },
            icon: const Icon(Icons.edit_calendar_rounded, size: 18),
            label: Text(tr('ro_edit')),
          ),
          if (r['last_order_id'] != null)
            TextButton.icon(
              onPressed: () => _openOrder(r['last_order_id'] as String),
              icon: const Icon(Icons.receipt_long_outlined, size: 18),
              label: Text(tr('ro_last_order')),
            ),
          TextButton.icon(
            onPressed: () => _delete(r),
            icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
            label: Text(tr('delete'), style: const TextStyle(color: AppColors.error)),
          ),
        ]),
      ]),
    );
  }

  Future<void> _openOrder(String id) async {
    try {
      final data = await supabase.rpc('my_commerce_orders', params: {'p_as': 'client'});
      final o = List<Map<String, dynamic>>.from(data as List).where((e) => e['id'] == id).firstOrNull;
      if (o == null || !mounted) return;
      Navigator.push(context,
          MaterialPageRoute(builder: (_) => CommerceOrderDetailScreen(order: o, merchant: false)));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('ro_title'))),
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : rows == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    children: rows.isEmpty
                        ? [
                            const SizedBox(height: 60),
                            Icon(Icons.event_repeat_rounded, size: 64, color: AppColors.textSecondary),
                            const SizedBox(height: 12),
                            Text(tr('ro_empty'),
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.textSecondary)),
                          ]
                        : [for (final r in rows) _card(r)],
                  ),
                ),
    );
  }
}

Widget _pill(IconData icon, String text, {bool red = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: red ? AppColors.softRed : AppColors.surface,
        borderRadius: BorderRadius.circular(99),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: red ? AppColors.red : AppColors.textSecondary),
        const SizedBox(width: 5),
        Text(text,
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: red ? AppColors.red : AppColors.text)),
      ]),
    );

// ════════════════════════════════════════════════════════════════════
// B · Commandes de groupe
// ════════════════════════════════════════════════════════════════════

/// Depuis le panier : créer un groupe avec mes articles de cette boutique.
Future<void> startGroupOrder(BuildContext context, String commerceId, String shopName) async {
  final title = TextEditingController();
  var minutes = 60;
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            const Icon(Icons.groups_rounded, size: 28),
            const SizedBox(width: 10),
            Expanded(
                child: Text(tr('go_create_title'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 6),
          Text(tr('go_create_hint'), style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 16),
          TextField(
            controller: title,
            maxLength: 80,
            decoration: InputDecoration(labelText: tr('go_name'), hintText: tr('go_name_hint')),
          ),
          Text(tr('go_duration'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final m in const [30, 60, 120, 240])
              ChoiceChip(
                label: Text(m < 60 ? '$m min' : '${m ~/ 60} h'),
                selected: minutes == m,
                showCheckmark: false,
                selectedColor: AppColors.accent,
                labelStyle: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: minutes == m ? AppColors.onAccent : AppColors.text),
                onSelected: (_) => set(() => minutes = m),
              ),
          ]),
          const SizedBox(height: 20),
          AppButton(label: tr('go_create'), icon: Icons.group_add_rounded, onPressed: () => Navigator.pop(ctx, true)),
        ]),
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  try {
    final code = await supabase.rpc('group_order_create', params: {
      'p_commerce': commerceId,
      'p_title': title.text.trim().isEmpty ? shopName : title.text.trim(),
      'p_minutes': minutes,
      'p_items': Cart.i.orderItemsFor(commerceId),
    });
    if (!context.mounted) return;
    Cart.i.clearCommerce(commerceId);
    Navigator.push(context, MaterialPageRoute(builder: (_) => GroupOrderScreen(code: code as String, invite: true)));
  } catch (e) {
    if (context.mounted) showMsg(context, proErrMsg(e), error: true);
  }
}

/// Saisir un code reçu d'un ami.
Future<void> joinGroupDialog(BuildContext context) async {
  final c = TextEditingController();
  final code = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('go_join')),
      content: TextField(
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.characters,
        maxLength: 6,
        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 6),
        textAlign: TextAlign.center,
        decoration: InputDecoration(hintText: 'ABC123', labelText: tr('go_code')),
        onSubmitted: (v) => Navigator.pop(ctx, v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('go_join_btn'))),
      ],
    ),
  );
  final v = code?.trim().toUpperCase() ?? '';
  if (v.length < 4 || !context.mounted) return;
  Navigator.push(context, MaterialPageRoute(builder: (_) => GroupOrderScreen(code: v)));
}

class GroupOrderScreen extends StatefulWidget {
  final String code;

  /// Juste créé : proposer tout de suite d'inviter.
  final bool invite;
  const GroupOrderScreen({super.key, required this.code, this.invite = false});
  @override
  State<GroupOrderScreen> createState() => _GroupOrderScreenState();
}

class _GroupOrderScreenState extends State<GroupOrderScreen> {
  Map<String, dynamic>? _g;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Timer? _tick;
  Timer? _poll;

  String get _code => widget.code.toUpperCase();

  @override
  void initState() {
    super.initState();
    _load(first: true);
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool first = false}) async {
    try {
      var g = await supabase.rpc('group_order_get', params: {'p_code': _code});
      if (g == null) {
        if (mounted) setState(() => _error = tr('go_not_found'));
        return;
      }
      var m = Map<String, dynamic>.from(g as Map);
      // Lien ou code reçu : rejoindre automatiquement si encore ouvert.
      if (first && m['is_member'] != true && m['status'] == 'open') {
        g = await supabase.rpc('group_order_join', params: {'p_code': _code});
        m = Map<String, dynamic>.from(g as Map);
      }
      if (mounted) setState(() => _g = m);
      if (first && widget.invite && mounted) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _share());
      }
    } catch (e) {
      if (mounted && first) setState(() => _error = proErrMsg(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(Future<dynamic> Function() f) async {
    setState(() => _busy = true);
    try {
      final r = await f();
      if (r is Map && mounted) setState(() => _g = Map<String, dynamic>.from(r));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _share() {
    final g = _g;
    if (g == null) return;
    shareText(
        context,
        tr('go_share_text')
            .replaceAll('{shop}', '${g['shop'] ?? ''}')
            .replaceAll('{code}', _code)
            .replaceAll('{link}', '$houmtiSiteUrl/?group=$_code'));
  }

  Future<void> _addMyCart() async {
    final cid = _g!['commerce_id'] as String;
    final mine = (_g!['members'] as List).cast<Map>().where((m) => m['mine'] == true).firstOrNull;
    final cartItems = Cart.i.orderItemsFor(cid);
    if (cartItems.isEmpty) {
      showMsg(context, tr('go_cart_empty'), error: true);
      return;
    }
    // On ajoute au contenu déjà présent (mêmes produits → quantités cumulées).
    final merged = <String, Map<String, dynamic>>{};
    for (final l in [...(mine?['lines'] as List? ?? const []), ...cartItems]) {
      final k = '${l['product_id']}|${l['variant_id'] ?? ''}';
      final q = ((l['quantity'] as num?) ?? 0).toInt();
      final cur = merged[k];
      merged[k] = {
        'product_id': l['product_id'],
        'variant_id': l['variant_id'],
        'quantity': (cur == null ? 0 : cur['quantity'] as int) + q,
      };
    }
    await _run(() => supabase.rpc('group_order_set_items', params: {'p_code': _code, 'p_items': merged.values.toList()}));
    Cart.i.clearCommerce(cid);
    if (mounted) showMsg(context, tr('go_added'));
  }

  Future<void> _changeQty(Map line, int delta) async {
    final mine = (_g!['members'] as List).cast<Map>().firstWhere((m) => m['mine'] == true);
    final items = [
      for (final l in (mine['lines'] as List).cast<Map>())
        {
          'product_id': l['product_id'],
          'variant_id': l['variant_id'],
          'quantity': (l['quantity'] as num).toInt() +
              (l['product_id'] == line['product_id'] && l['variant_id'] == line['variant_id'] ? delta : 0),
        }
    ].where((e) => (e['quantity'] as int) > 0).toList();
    await _run(() => supabase.rpc('group_order_set_items', params: {'p_code': _code, 'p_items': items}));
  }

  Future<bool> _confirm(String q) async =>
      await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(q),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('no'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('yes'))),
          ],
        ),
      ) ==
      true;

  Future<void> _place() async {
    setState(() => _busy = true);
    try {
      final items = await supabase.rpc('group_order_combined', params: {'p_code': _code});
      final list = List<Map<String, dynamic>>.from(items as List);
      if (list.isEmpty) {
        if (mounted) showMsg(context, tr('cart_empty'), error: true);
        return;
      }
      if (!mounted) return;
      await Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => CommerceCheckoutScreen(
                    commerceId: _g!['commerce_id'] as String,
                    initialItems: list,
                    groupCode: _code,
                  )));
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _left(String status) {
    if (status == 'placed') return tr('go_placed');
    if (status == 'cancelled') return tr('go_cancelled');
    final end = DateTime.tryParse('${_g!['closes_at']}')?.toLocal();
    if (end == null) return '';
    final m = end.difference(DateTime.now()).inMinutes;
    if (m <= 0 || status == 'closed') return tr('go_closed');
    final txt = m >= 60 ? '${m ~/ 60} h ${_two(m % 60)}' : '$m min';
    return '${tr('go_closes')} $txt';
  }

  @override
  Widget build(BuildContext context) {
    final g = _g;
    return Scaffold(
      appBar: GlassAppBar(
        title: Text(tr('go_title')),
        actions: [
          if (g != null && g['status'] == 'open')
            IconButton(tooltip: tr('go_share'), onPressed: _share, icon: const Icon(Icons.ios_share_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : g == null
              ? Center(
                  child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(_error ?? tr('go_not_found'),
                      textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                ))
              : RefreshIndicator(onRefresh: _load, child: _body(g)),
    );
  }

  Widget _body(Map<String, dynamic> g) {
    final status = '${g['status']}';
    final open = status == 'open';
    final host = g['is_host'] == true;
    final members = (g['members'] as List).cast<Map>();
    final mine = members.where((m) => m['mine'] == true).firstOrNull;
    final total = (g['total'] as num? ?? 0);
    final payers = (g['payers'] as num? ?? 0).toInt();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        // ── En-tête : boutique, code, temps restant
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: AppColors.accent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Icon(Icons.groups_rounded, color: AppColors.onAccent),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${g['title'] ?? g['shop'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w900, fontSize: 18)),
              ),
            ]),
            const SizedBox(height: 4),
            InkWell(
              onTap: () => Navigator.push(
                  context, MaterialPageRoute(builder: (_) => ProProfileScreen(proId: g['commerce_id'] as String))),
              child: Text('🏪 ${g['shop'] ?? ''}',
                  style: TextStyle(color: AppColors.onAccent.withValues(alpha: .75), fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('go_code'),
                      style: TextStyle(color: AppColors.onAccent.withValues(alpha: .6), fontSize: 12)),
                  SelectableText(_code,
                      style: TextStyle(
                          color: AppColors.onAccent, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 4)),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: open ? AppColors.red : AppColors.onAccent.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(open ? Icons.timer_outlined : Icons.lock_outline_rounded, size: 15, color: Colors.white),
                  const SizedBox(width: 5),
                  Text(_left(status),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                ]),
              ),
            ]),
            if (open) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.onAccent, foregroundColor: AppColors.accent),
                  onPressed: _share,
                  icon: const Icon(Icons.person_add_alt_1_rounded),
                  label: Text(tr('go_share'), style: const TextStyle(fontWeight: FontWeight.w900)),
                ),
              ),
            ],
          ]),
        ),
        if (status == 'placed' && g['order_number'] != null) ...[
          const SizedBox(height: 12),
          _infoBox(Icons.check_circle_rounded,
              '${tr('go_placed')} · ${g['order_number']}', AppColors.green),
        ],
        const SizedBox(height: 18),
        // ── Ma part
        if (mine != null && open) ...[
          Row(children: [
            Text(tr('go_my_part'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const Spacer(),
            Text(_money(mine['subtotal'] as num? ?? 0), style: const TextStyle(fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 8),
          for (final l in (mine['lines'] as List).cast<Map>())
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(
                  child: Text('${l['title'] ?? ''}${l['variant_name'] != null ? ' · ${l['variant_name']}' : ''}',
                      maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
                IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _busy ? null : () => _changeQty(l, -1),
                    icon: const Icon(Icons.remove_circle_outline_rounded)),
                Text('${l['quantity']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                IconButton(
                    visualDensity: VisualDensity.compact,
                    onPressed: _busy ? null : () => _changeQty(l, 1),
                    icon: const Icon(Icons.add_circle_outline_rounded)),
              ]),
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            ListenableBuilder(
              listenable: Cart.i,
              builder: (context, _) {
                final n = Cart.i.orderItemsFor(g['commerce_id'] as String).length;
                return FilledButton.tonalIcon(
                  onPressed: _busy ? null : _addMyCart,
                  icon: const Icon(Icons.add_shopping_cart_rounded),
                  label: Text(n > 0 ? '${tr('go_add_cart')} ($n)' : tr('go_add_cart')),
                );
              },
            ),
            OutlinedButton.icon(
              onPressed: () => Navigator.push(context,
                  MaterialPageRoute(builder: (_) => ProProfileScreen(proId: g['commerce_id'] as String))),
              icon: const Icon(Icons.storefront_outlined),
              label: Text(tr('go_open_shop')),
            ),
          ]),
          const SizedBox(height: 6),
          Text(tr('go_how'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 18),
        ],
        // ── Participants
        Text('${tr('go_members')} (${members.length})',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        const SizedBox(height: 8),
        for (final m in members)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: m['mine'] == true ? AppColors.text : AppColors.border),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                CircleAvatar(
                  radius: 15,
                  backgroundColor: AppColors.accent,
                  child: Text(
                      '${m['name'] ?? '?'}'.trim().isEmpty ? '?' : '${m['name']}'.trim()[0].toUpperCase(),
                      style: TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w900, fontSize: 13)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                      '${m['name'] ?? ''}${m['mine'] == true ? ' (${tr('go_me')})' : ''}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                if (m['host'] == true) _pill(Icons.star_rounded, tr('go_host')),
                const SizedBox(width: 8),
                Text(_money(m['subtotal'] as num? ?? 0), style: const TextStyle(fontWeight: FontWeight.w900)),
              ]),
              if ((m['lines'] as List).isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6, left: 40),
                  child: Text(tr('go_nothing_yet'),
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                )
              else
                for (final l in (m['lines'] as List).cast<Map>())
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 40),
                    child: Text(
                        '${l['quantity']} × ${l['title'] ?? ''}${l['variant_name'] != null ? ' · ${l['variant_name']}' : ''}',
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                  ),
            ]),
          ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(children: [
            Row(children: [
              Text(tr('go_total'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const Spacer(),
              Text(_money(total), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            ]),
            if (payers > 1) ...[
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(tr('go_share_fee').replaceAll('{n}', '$payers'),
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 18),
        // ── Actions
        if (open && host) ...[
          AppButton(
            label: tr('go_place'),
            icon: Icons.shopping_bag_rounded,
            loading: _busy,
            onPressed: total > 0 ? _place : null,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    if (!await _confirm(tr('go_cancel_q'))) return;
                    await _run(() => supabase.rpc('group_order_cancel', params: {'p_code': _code}));
                    _load();
                  },
            child: Text(tr('go_cancel'), style: const TextStyle(color: AppColors.error)),
          ),
        ] else if (open && mine != null) ...[
          _infoBox(Icons.info_outline_rounded, tr('go_wait_host'), AppColors.textSecondary),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    if (!await _confirm(tr('go_leave_q'))) return;
                    await _run(() => supabase.rpc('group_order_leave', params: {'p_code': _code}));
                    if (mounted) Navigator.pop(context);
                  },
            child: Text(tr('go_leave'), style: const TextStyle(color: AppColors.error)),
          ),
        ],
      ],
    );
  }

  Widget _infoBox(IconData icon, String text, Color color) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
}

/// Liste de mes groupes (30 derniers jours) + rejoindre avec un code.
class MyGroupOrdersScreen extends StatefulWidget {
  const MyGroupOrdersScreen({super.key});
  @override
  State<MyGroupOrdersScreen> createState() => _MyGroupOrdersScreenState();
}

class _MyGroupOrdersScreenState extends State<MyGroupOrdersScreen> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await supabase.rpc('my_group_orders');
      if (mounted) setState(() => _rows = List<Map<String, dynamic>>.from(data as List));
    } catch (_) {
      if (mounted) setState(() => _rows = []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('go_my_groups'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onAccent,
        onPressed: () async {
          await joinGroupDialog(context);
          _load();
        },
        icon: const Icon(Icons.vpn_key_rounded),
        label: Text(tr('go_join'), style: const TextStyle(fontWeight: FontWeight.w900)),
      ),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                children: rows.isEmpty
                    ? [
                        const SizedBox(height: 60),
                        Icon(Icons.groups_outlined, size: 64, color: AppColors.textSecondary),
                        const SizedBox(height: 12),
                        Text(tr('go_none'),
                            textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
                      ]
                    : [
                        for (final g in rows)
                          Card(
                            child: ListTile(
                              leading: Icon(
                                  g['status'] == 'placed'
                                      ? Icons.check_circle_rounded
                                      : g['status'] == 'open'
                                          ? Icons.groups_rounded
                                          : Icons.lock_outline_rounded,
                                  color: g['status'] == 'open' ? AppColors.red : AppColors.textSecondary),
                              title: Text('${g['title'] ?? g['shop'] ?? ''}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                  '${g['code']} · ${(g['members'] as List).length} ${tr('go_people')} · ${tr('go_status_${g['status']}')}'),
                              trailing: Text(_money(g['total'] as num? ?? 0),
                                  style: const TextStyle(fontWeight: FontWeight.w800)),
                              onTap: () async {
                                await Navigator.push(context,
                                    MaterialPageRoute(builder: (_) => GroupOrderScreen(code: '${g['code']}')));
                                _load();
                              },
                            ),
                          ),
                      ],
              ),
            ),
    );
  }
}

/// En haut de « Mes commandes » (client) : accès aux commandes régulières et de groupe.
class OrdersShortcutsRow extends StatelessWidget {
  const OrdersShortcutsRow({super.key});

  Widget _chip(BuildContext context, IconData icon, String label, Widget Function() page) => Expanded(
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => page())),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(children: [
                Icon(icon, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Row(children: [
          _chip(context, Icons.event_repeat_rounded, tr('ro_short'), () => const RecurringOrdersScreen()),
          const SizedBox(width: 10),
          _chip(context, Icons.groups_rounded, tr('go_short'), () => const MyGroupOrdersScreen()),
        ]),
      );
}
