import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import '../../core/category_visual.dart';
import '../../core/acting_shop.dart';
import '../../core/config.dart';
import '../../core/motion.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/history.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../chat/chat_screens.dart';
import '../geo/geo_repo.dart';
import '../pro/price.dart';
import 'requests_common.dart';
import '../../core/glass.dart';

// P12 — Demandes reçues
class ProRequestsTab extends StatefulWidget {
  const ProRequestsTab({super.key});
  @override
  State<ProRequestsTab> createState() => _ProRequestsTabState();
}

class _ProRequestsTabState extends State<ProRequestsTab> {
  List<DbRow>? _items;
  bool _failed = false;
  String _filter = 'new';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await RequestsRepo.expire();
      final data = await supabase
          .from('request_assignments')
          .select('*, requests(*, categories(name_fr, name_ar, slug, icon, image_path))')
          .eq('professional_id', myUid)
          .order('created_at', ascending: false);
      // Sans les demandes effacées de mon historique
      final hidden = await ClientHistory.hidden('assignment');
      if (mounted) {
        setState(() {
          _items = List<DbRow>.from(data).where((a) => !hidden.contains(a['id'])).toList();
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  /// Terminée de mon côté : refusée, fermée, ou demande annulée / expirée / terminée
  bool _assignmentFinished(DbRow a) {
    final r = a['requests'];
    final rs = r is Map ? r['status'] : null;
    return a['status'] == 'declined' || a['status'] == 'closed' || rs == 'cancelled' || rs == 'expired' || rs == 'completed';
  }

  bool _match(String s) {
    switch (_filter) {
      case 'new':
        return s == 'pending';
      case 'offered':
        return s == 'offered';
      case 'accepted':
        return s == 'accepted';
      default:
        return s == 'declined' || s == 'closed';
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))));
    final all = _items;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final list = all.where((a) => _match(a['status'] as String)).toList();
    return Column(children: [
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
          for (final f in ['new', 'offered', 'accepted', 'other'])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(label: Text(tr('pf_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
            ),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: list.isEmpty
              ? ListView(children: [SizedBox(height: 320, child: EmptyState(icon: Icons.inbox_outlined, message: tr('no_received')))])
              : ListView.separated(
                  padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
                  itemCount: list.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, index) {
                    // En haut de « Terminées » : tout effacer
                    if (index == 0) {
                      if (_filter != 'other') return const SizedBox.shrink();
                      return ClearHistoryBar(onClear: () async {
                        if (await ClientHistory.clear(context, 'assignment')) _load();
                      });
                    }
                    final i = index - 1;
                    final a = list[i];
                    final r = Map<String, dynamic>.from(a['requests'] as Map);
                    final status = a['status'] as String;
                    final cat = Map<String, dynamic>.from(r['categories'] as Map);
                    final hint = switch (status) {
                      'pending' => tr('hint_p_new'),
                      'offered' => tr('hint_p_offered'),
                      'accepted' => tr('hint_p_accepted'),
                      _ => tr('hint_closed'),
                    };
                    final desc = (r['description'] as String?) ?? '';
                    return FadeSlideIn(
                      delayMs: (i * 40).clamp(0, 300),
                      child: Pressable(
                        scale: 0.98,
                        child: Material(
                          color: AppColors.card,
                          borderRadius: BorderRadius.circular(18),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () async {
                              tapFeedback();
                              await Navigator.push(context, LenaRoute(builder: (_) => ProRequestDetailScreen(requestId: r['id'] as String)));
                              _load();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: status == 'pending' ? AppColors.primary : AppColors.border, width: status == 'pending' ? 1.6 : 1),
                                boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 10, offset: Offset(0, 3))],
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Row(children: [
                                  CategoryVisual(category: cat, size: 52, radius: 14),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      Text(nameOf(cat), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                                      const SizedBox(height: 2),
                                      FutureBuilder<String>(
                                        future: GeoRepo.placeLabel(r['governorate_id'] as int?, r['delegation_id'] as int?),
                                        builder: (_, s) => Text('📍 ${s.data ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                                      ),
                                    ]),
                                  ),
                                  statusChip('as', status),
                                  if (_assignmentFinished(a))
                                    HistoryDeleteButton(onPressed: () async {
                                      if (await ClientHistory.hide(context, 'assignment', a['id'] as String)) _load();
                                    }),
                                ]),
                                if (desc.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Text(desc, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.3)),
                                ],
                                const SizedBox(height: 8),
                                Wrap(spacing: 8, runSpacing: 6, children: [
                                  _Tag(text: tr('urg_${r['urgency']}'), strong: r['urgency'] == 'urgent'),
                                  _Tag(text: '${r['number']}'),
                                  _Tag(text: fmtDate(r['created_at'] as String?)),
                                ]),
                                const SizedBox(height: 12),
                                RequestProgress(steps: [tr('step_received'), tr('step_quoted'), tr('step_won')], current: proStep(status)),
                                const SizedBox(height: 12),
                                NextStepHint(text: hint, action: status == 'pending' || status == 'accepted'),
                              ]),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    ]);
  }
}

// P13 — Détail d'une demande reçue
class ProRequestDetailScreen extends StatefulWidget {
  final String requestId;
  const ProRequestDetailScreen({super.key, required this.requestId});
  @override
  State<ProRequestDetailScreen> createState() => _ProRequestDetailScreenState();
}

class _ProRequestDetailScreenState extends State<ProRequestDetailScreen> {
  final String _uid = myUid;
  DbRow? _req;
  DbRow? _assign;
  DbRow? _private;
  DbRow? _offer;
  List<DbRow> _files = [];
  String _place = '';
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final req = await supabase.from('requests').select('*, categories(name_fr, name_ar)').eq('id', widget.requestId).single();
      final assign = await supabase.from('request_assignments').select().eq('request_id', widget.requestId).eq('professional_id', _uid).single();
      final priv = await supabase.from('request_private').select().eq('request_id', widget.requestId).maybeSingle();
      final offer = await supabase.from('offers').select('*, offer_items(label, amount, sort_order)').eq('request_id', widget.requestId).eq('professional_id', _uid).maybeSingle();
      final files = await supabase.from('request_attachments').select().eq('request_id', widget.requestId);
      final place = await GeoRepo.placeLabel(req['governorate_id'] as int?, req['delegation_id'] as int?);
      if (!mounted) return;
      setState(() {
        _req = req;
        _assign = assign;
        _private = priv;
        _offer = offer;
        _files = List<DbRow>.from(files);
        _place = place;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _decline() async {
    final reason = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('decline_request')),
        content: TextField(controller: reason, decoration: InputDecoration(labelText: tr('decline_reason'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('decline_quote'), style: const TextStyle(color: AppColors.error))),
        ],
      ),
    );
    final text = reason.text.trim();
    reason.dispose();
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await RequestsRepo.declineRequest(widget.requestId, text.isEmpty ? null : text);
      if (mounted) {
        showMsg(context, tr('request_declined_msg'));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendQuote() async {
    final sent = await Navigator.push<bool>(context, LenaRoute(builder: (_) => OfferFormScreen(requestId: widget.requestId)));
    if (sent == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(_req == null ? tr('requests_received') : _req!['number'] as String));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    final r = _req;
    final a = _assign;
    if (r == null || a == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final status = a['status'] as String;
    final o = _offer;
    final items = o == null ? <Map<String, dynamic>>[] : (List<Map<String, dynamic>>.from(o['offer_items'] as List)..sort((x, y) => (x['sort_order'] as int).compareTo(y['sort_order'] as int)));
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
          Row(children: [
            Expanded(child: Text(nameOf(Map<String, dynamic>.from(r['categories'] as Map)), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark))),
            statusChip('as', status),
          ]),
          const SizedBox(height: 16),
          RequestProgress(steps: [tr('step_received'), tr('step_quoted'), tr('step_won')], current: proStep(status)),
          const SizedBox(height: 12),
          NextStepHint(
            text: switch (status) {
              'pending' => tr('hint_p_new'),
              'offered' => tr('hint_p_offered'),
              'accepted' => tr('hint_p_accepted'),
              _ => tr('hint_closed'),
            },
            action: status == 'pending' || status == 'accepted',
          ),
          const SizedBox(height: 16),
          if (((r['service_type'] as String?) ?? '').isNotEmpty) kv(tr('service_type_opt'), r['service_type'] as String),
          kv(tr('need_description'), r['description'] as String),
          kv(tr('urgency'), tr('urg_${r['urgency']}')),
          if (r['budget'] is num) kv(tr('budget_req'), '${(r['budget'] as num).toStringAsFixed(3)} ${tr('tnd')}'),
          kv(tr('location'), _place),
          if (r['preferred_date'] != null) kv(tr('preferred_date'), '${fmtDate(r['preferred_date'] as String)}${r['preferred_slot'] == null ? '' : ' · ${tr('slot_${r['preferred_slot']}')}'}'),
          if (_files.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: [for (final f in _files) SignedImage(path: f['storage_path'] as String)]),
          sectionTitle(context, tr('client_address')),
          if (_private != null)
            Text('${_private!['street']}${_private!['complement'] == null ? '' : '\n${_private!['complement']}'}${_private!['instructions'] == null ? '' : '\n${_private!['instructions']}'}')
          else
            Text(tr('address_after_accept'), style: TextStyle(color: AppColors.textSecondary)),
          if (o != null) ...[
            sectionTitle(context, tr('my_quote')),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: cardBox(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('${fmtNum(o['total_price'] as num)} ${tr('tnd')}', style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800, fontSize: 20))),
                  statusChip('os', o['status'] as String),
                ]),
                const SizedBox(height: 8),
                for (final it in items) Text('• ${it['label']}${it['amount'] == null ? '' : ' : ${fmtNum(it['amount'] as num)} ${tr('tnd')}'}'),
                const SizedBox(height: 8),
                if (o['delay_days'] != null) Text('${tr('delay')} : ${o['delay_days']} ${tr('days')}'),
                Text('${tr('valid_until')} ${fmtDate(o['valid_until'] as String?)}', style: TextStyle(color: AppColors.textSecondary)),
              ]),
            ),
          ],
          if (const ['pending', 'offered', 'accepted'].contains(status)) ...[
            const SizedBox(height: 20),
            AppButton(label: tr('write_to_client'), secondary: true, onPressed: () => openChat(context, widget.requestId, _uid, tr('client'))),
          ],
          if (status == 'pending') ...[
            const SizedBox(height: 20),
            AppButton(label: tr('send_quote'), loading: _busy, onPressed: _sendQuote),
            const SizedBox(height: 10),
            AppButton(label: tr('decline_request'), secondary: true, onPressed: _busy ? null : _decline),
          ],
        ]),
      ),
    );
  }
}

// P14 — Création d'un devis
class OfferFormScreen extends StatefulWidget {
  final String requestId;
  const OfferFormScreen({super.key, required this.requestId});
  @override
  State<OfferFormScreen> createState() => _OfferFormScreenState();
}

class _OfferFormScreenState extends State<OfferFormScreen> {
  final List<TextEditingController> _labels = [TextEditingController()];
  final List<TextEditingController> _amounts = [TextEditingController()];
  final _delay = TextEditingController();
  final _valid = TextEditingController(text: '7');
  final _message = TextEditingController();
  final _conditions = TextEditingController();
  bool _busy = false;
  // Simple par défaut : un prix, quand, un mot. « Détailler » ouvre les lignes du devis.
  bool _detailed = false;
  int? _when;

  @override
  void dispose() {
    for (final c in [..._labels, ..._amounts, _delay, _valid, _message, _conditions]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _total {
    var t = 0.0;
    for (final c in _amounts) {
      t += parsePrice(c.text) ?? 0;
    }
    return t;
  }

  void _addLine() {
    if (_labels.length >= 10) return;
    setState(() { _labels.add(TextEditingController()); _amounts.add(TextEditingController()); });
  }

  void _removeLine(int i) {
    if (_labels.length <= 1) return;
    setState(() { _labels.removeAt(i).dispose(); _amounts.removeAt(i).dispose(); });
  }

  Future<void> _submit() async {
    if (!_detailed && _labels[0].text.trim().isEmpty) _labels[0].text = tr('quote_simple_label');
    final items = <Map<String, dynamic>>[];
    for (var i = 0; i < _labels.length; i++) {
      final label = _labels[i].text.trim();
      final amountText = _amounts[i].text.trim();
      if (label.isEmpty && amountText.isEmpty) continue;
      final amount = amountText.isEmpty ? null : parsePrice(amountText);
      if (label.isEmpty || (amountText.isNotEmpty && amount == null)) {
        showMsg(context, tr('invalid_lines'), error: true);
        return;
      }
      items.add({'label': label, 'amount': amount});
    }
    if (items.isEmpty || _total <= 0) {
      showMsg(context, tr('invalid_lines'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await RequestsRepo.submitOffer(
        requestId: widget.requestId,
        items: items,
        delayDays: _when ?? int.tryParse(_delay.text.trim()),
        validDays: int.tryParse(_valid.text.trim()),
        message: _message.text.trim().isEmpty ? null : _message.text.trim(),
        conditions: _conditions.text.trim().isEmpty ? null : _conditions.text.trim(),
      );
      if (mounted) {
        showMsg(context, tr('quote_sent'));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const blue = Color(0xFF1565D8), orange = Color(0xFFF2551D);
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('send_quote'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: SizedBox(
            height: 54,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: orange,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                textStyle: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('${tr('send_quote')} · ${fmtNum(_total)} ${tr('tnd')}'),
            ),
          ),
        ),
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 12, 20, 24), children: [
        // 1) Le prix
        if (!_detailed) ...[
          Text(tr('quote_price_q'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          const SizedBox(height: 8),
          TextField(
            controller: _amounts[0],
            autofocus: true,
            onChanged: (_) => setState(() {}),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: blue),
            decoration: InputDecoration(hintText: '0', suffixText: tr('tnd')),
          ),
        ] else ...[
          Text(tr('quote_lines'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
          const SizedBox(height: 8),
          for (var i = 0; i < _labels.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(flex: 3, child: TextField(controller: _labels[i], decoration: InputDecoration(labelText: tr('line_label')))),
                const SizedBox(width: 8),
                Expanded(
                    flex: 2,
                    child: TextField(
                        controller: _amounts[i],
                        onChanged: (_) => setState(() {}),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(labelText: tr('line_amount')))),
                IconButton(icon: const Icon(Icons.close_rounded), onPressed: _labels.length > 1 ? () => _removeLine(i) : null),
              ]),
            ),
          TextButton.icon(onPressed: _addLine, icon: const Icon(Icons.add_rounded), label: Text(tr('add_line'))),
        ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => setState(() => _detailed = !_detailed),
            icon: Icon(_detailed ? Icons.remove_circle_outline : Icons.format_list_bulleted_rounded, size: 18),
            label: Text(tr(_detailed ? 'quote_simple' : 'quote_split')),
          ),
        ),
        const SizedBox(height: 10),
        // 2) Quand
        Text(tr('quote_when_q'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (d, k) in const [(0, 'quote_today'), (1, 'quote_tomorrow'), (3, 'quote_3days'), (7, 'quote_week')])
            ChoiceChip(
              showCheckmark: false,
              selected: _when == d,
              selectedColor: blue,
              labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _when == d ? Colors.white : null),
              label: Text(tr(k)),
              onSelected: (v) => setState(() => _when = v ? d : null),
            ),
        ]),
        const SizedBox(height: 16),
        // 3) Un mot au client
        AppField(controller: _message, label: tr('message_opt'), maxLines: 3),
        // Le reste, rangé
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(tr('dj_more'), style: const TextStyle(fontWeight: FontWeight.w800)),
            children: [
              AppField(controller: _delay, label: tr('delay_days'), keyboard: TextInputType.number),
              AppField(controller: _valid, label: tr('valid_days'), keyboard: TextInputType.number),
              AppField(controller: _conditions, label: tr('conditions'), maxLines: 3),
            ],
          ),
        ),
      ]),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final bool strong;
  const _Tag({required this.text, this.strong = false});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: strong ? AppColors.primary : AppColors.surface, borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: strong ? AppColors.onPrimary : AppColors.text)),
      );
}
