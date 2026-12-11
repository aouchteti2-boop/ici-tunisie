import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import '../../core/category_visual.dart';
import '../../core/acting_shop.dart';
import '../../core/config.dart';
import '../../core/motion.dart';
import '../../core/history.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_repo.dart';
import '../bookings/booking_screens.dart';
import '../bookings/schedule_screen.dart';
import '../chat/chat_screens.dart';
import '../pro/price.dart';
import 'requests_common.dart';
import '../../core/art.dart';
import '../../core/glass.dart';

// C33 — Mes demandes
class RequestsTab extends StatefulWidget {
  const RequestsTab({super.key});
  @override
  State<RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<RequestsTab> {
  List<DbRow>? _items;
  Map<String, int> _offerCount = {};
  bool _failed = false;
  String _filter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await RequestsRepo.expire();
      final data = await supabase
          .from('requests')
          .select('*, categories(name_fr, name_ar, slug, icon, image_path)')
          .eq('client_id', myUid)
          .order('created_at', ascending: false);
      final offers = await supabase.from('offers').select('request_id, status');
      final counts = <String, int>{};
      for (final o in offers) {
        if (o['status'] == 'sent' || o['status'] == 'accepted') {
          counts[o['request_id'] as String] = (counts[o['request_id']] ?? 0) + 1;
        }
      }
      final hidden = await ClientHistory.hidden('request');
      if (mounted) {
        setState(() {
          _items = List<DbRow>.from(data).where((r) => !hidden.contains(r['id'])).toList();
          _offerCount = counts;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  bool _match(String status) {
    switch (_filter) {
      case 'active':
        return status == 'submitted' || status == 'offers_received';
      case 'done':
        return status == 'accepted';
      case 'closed':
        return status == 'cancelled' || status == 'expired' || status == 'declined';
      default:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))));
    final all = _items;
    if (all == null) return const Center(child: CircularProgressIndicator());
    final list = all.where((r) => _match(r['status'] as String)).toList();
    return Column(children: [
      SizedBox(
        height: 52,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), children: [
          for (final f in ['all', 'active', 'done', 'closed'])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ChoiceChip(label: Text(tr('f_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
            ),
        ]),
      ),
      Expanded(
        child: RefreshIndicator(
          onRefresh: _load,
          child: list.isEmpty
              ? ListView(children: [SizedBox(height: 320, child: EmptyState(icon: Icons.request_quote_outlined, message: tr('no_requests')))])
              : ListView.separated(
                  padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
                  itemCount: list.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (_, index) {
                    if (index == 0) {
                      if (!list.any((r) => _rqFinished(r['status'] as String?))) return const SizedBox.shrink();
                      return ClearHistoryBar(onClear: () async {
                        if (await ClientHistory.clear(context, 'request')) _load();
                      });
                    }
                    final i = index - 1;
                    final r = list[i];
                    final n = _offerCount[r['id']] ?? 0;
                    final status = r['status'] as String;
                    final cat = Map<String, dynamic>.from(r['categories'] as Map);
                    final step = clientStep(status);
                    final hint = switch (status) {
                      'offers_received' => '${tr('hint_c_offers')} ($n)',
                      'accepted' => tr('hint_c_accepted'),
                      'submitted' || 'matching' => tr('hint_c_waiting'),
                      _ => tr('hint_closed'),
                    };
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
                              await Navigator.push(context, LenaRoute(builder: (_) => RequestDetailScreen(requestId: r['id'] as String)));
                              _load();
                            },
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: AppColors.border),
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
                                      Text('${r['number']} · ${fmtDate(r['created_at'] as String?)}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                                    ]),
                                  ),
                                  statusChip('rs', status),
                                  if (_rqFinished(status))
                                    HistoryDeleteButton(onPressed: () async {
                                      if (await ClientHistory.hide(context, 'request', r['id'] as String)) _load();
                                    }),
                                ]),
                                const SizedBox(height: 14),
                                RequestProgress(steps: [tr('step_sent'), tr('step_quotes'), tr('step_accepted')], current: step),
                                const SizedBox(height: 12),
                                NextStepHint(text: hint, action: status == 'offers_received' || status == 'accepted'),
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

bool _rqFinished(String? s) => s == 'accepted' || s == 'declined' || s == 'cancelled' || s == 'expired';

// C25 / C29 — Détail d'une demande : destinataires et devis reçus
class RequestDetailScreen extends StatefulWidget {
  final String requestId;
  const RequestDetailScreen({super.key, required this.requestId});
  @override
  State<RequestDetailScreen> createState() => _RequestDetailScreenState();
}

class _RequestDetailScreenState extends State<RequestDetailScreen> {
  DbRow? _req;
  DbRow? _private;
  DbRow? _booking;
  List<DbRow> _assign = [];
  List<DbRow> _offers = [];
  List<DbRow> _files = [];
  Map<String, String> _names = {};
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
      final priv = await supabase.from('request_private').select().eq('request_id', widget.requestId).maybeSingle();
      final assign = await supabase.from('request_assignments').select().eq('request_id', widget.requestId);
      final offers = await supabase.from('offers').select('*, offer_items(label, amount, sort_order)').eq('request_id', widget.requestId).order('total_price');
      final files = await supabase.from('request_attachments').select().eq('request_id', widget.requestId);
      final booking = await supabase.from('bookings').select('id, status').eq('request_id', widget.requestId).neq('status', 'cancelled').maybeSingle();
      final names = await proNames([
        for (final a in assign) a['professional_id'] as String,
      ]);
      final place = await GeoRepo.placeLabel(req['governorate_id'] as int?, req['delegation_id'] as int?);
      if (!mounted) return;
      setState(() {
        _req = req;
        _private = priv;
        _booking = booking;
        _assign = List<DbRow>.from(assign);
        _offers = List<DbRow>.from(offers);
        _files = List<DbRow>.from(files);
        _names = names;
        _place = place;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  String _name(String id) => (_names[id] ?? '').isEmpty ? tr('professional') : _names[id]!;

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(tr('cancel_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('no'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('yes'), style: const TextStyle(color: AppColors.error))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await RequestsRepo.cancelRequest(widget.requestId);
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openOffer(DbRow o) async {
    final changed = await Navigator.push<bool>(
      context,
      LenaRoute(builder: (_) => OfferDetailScreen(offer: o, proName: _name(o['professional_id'] as String), requestActive: _isActive)),
    );
    if (changed == true) _load();
  }

  bool get _isActive => _req != null && (_req!['status'] == 'submitted' || _req!['status'] == 'offers_received');

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(_req == null ? tr('my_requests') : _req!['number'] as String));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    final r = _req;
    if (r == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final sent = _offers.where((o) => o['status'] == 'sent' || o['status'] == 'accepted').toList();
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
          Row(children: [
            Expanded(child: Text(nameOf(Map<String, dynamic>.from(r['categories'] as Map)), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark))),
            statusChip('rs', r['status'] as String),
          ]),
          const SizedBox(height: 16),
          RequestProgress(steps: [tr('step_sent'), tr('step_quotes'), tr('step_accepted')], current: clientStep(r['status'] as String)),
          const SizedBox(height: 12),
          NextStepHint(
            text: switch (r['status'] as String) {
              'offers_received' => '${tr('hint_c_offers')} (${sent.length})',
              'accepted' => tr('hint_c_accepted'),
              'submitted' || 'matching' => tr('hint_c_waiting'),
              _ => tr('hint_closed'),
            },
            action: r['status'] == 'offers_received' || r['status'] == 'accepted',
          ),
          const SizedBox(height: 16),
          if (((r['service_type'] as String?) ?? '').isNotEmpty) kv(tr('service_type_opt'), r['service_type'] as String),
          kv(tr('need_description'), r['description'] as String),
          kv(tr('urgency'), tr('urg_${r['urgency']}')),
          if (r['budget'] is num) kv(tr('budget_req'), '${(r['budget'] as num).toStringAsFixed(3)} ${tr('tnd')}'),
          kv(tr('intervention_address'), '${_private?['street'] ?? ''}${_place.isEmpty ? '' : ', $_place'}'),
          if (r['preferred_date'] != null) kv(tr('preferred_date'), '${fmtDate(r['preferred_date'] as String)}${r['preferred_slot'] == null ? '' : ' · ${tr('slot_${r['preferred_slot']}')}'}'),
          if (_files.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final f in _files) SignedImage(path: f['storage_path'] as String)]),
          ],
          sectionTitle(context, tr('sent_to')),
          for (final a in _assign)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const ArtIcon(Icons.person_outline),
              title: Text(_name(a['professional_id'] as String)),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                if (const ['pending', 'offered', 'accepted'].contains(a['status']))
                  IconButton(
                    tooltip: tr('write_message'),
                    icon: Icon(Icons.chat_bubble_outline_rounded, color: AppColors.primary),
                    onPressed: () => openChat(context, widget.requestId, a['professional_id'] as String, _name(a['professional_id'] as String)),
                  ),
                statusChip('as', a['status'] as String),
              ]),
            ),
          sectionTitle(context, tr('quotes')),
          if (sent.isEmpty) Text(tr('no_quotes_yet'), style: TextStyle(color: AppColors.textSecondary)),
          for (final o in sent)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: cardBox(),
              child: ListTile(
                title: Text(_name(o['professional_id'] as String), style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${o['delay_days'] == null ? '' : '${tr('delay')} : ${o['delay_days']} ${tr('days')}'}'),
                trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('${fmtNum(o['total_price'] as num)} ${tr('tnd')}', style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700)),
                  statusChip('os', o['status'] as String),
                ]),
                onTap: () => _openOffer(o),
              ),
            ),
          if (r['status'] == 'accepted') ...[
            const SizedBox(height: 8),
            if (_booking == null)
              AppButton(
                label: tr('schedule_visit'),
                onPressed: () async {
                  final accepted = _offers.firstWhere((o) => o['status'] == 'accepted');
                  final proId = accepted['professional_id'] as String;
                  await Navigator.push(context, LenaRoute(builder: (_) => ScheduleScreen(requestId: widget.requestId, proId: proId, proName: _name(proId))));
                  _load();
                },
              )
            else
              AppButton(
                label: tr('view_booking'),
                onPressed: () async {
                  await Navigator.push(context, LenaRoute(builder: (_) => BookingDetailScreen(bookingId: _booking!['id'] as String)));
                  _load();
                },
              ),
          ],
          if (_isActive && sent.where((o) => o['status'] == 'sent').length >= 2)
            AppButton(
              label: tr('compare_quotes'),
              secondary: true,
              onPressed: () async {
                final changed = await Navigator.push<bool>(
                  context,
                  LenaRoute(builder: (_) => CompareOffersScreen(offers: sent.where((o) => o['status'] == 'sent').toList(), names: _names)),
                );
                if (changed == true) _load();
              },
            ),
          if (_isActive) ...[
            const SizedBox(height: 16),
            AppButton(label: tr('cancel_request'), secondary: true, loading: _busy, onPressed: _cancel),
          ],
        ]),
      ),
    );
  }
}

// C26 — Comparaison des devis (côte à côte)
class CompareOffersScreen extends StatelessWidget {
  final List<DbRow> offers;
  final Map<String, String> names;
  const CompareOffersScreen({super.key, required this.offers, required this.names});

  @override
  Widget build(BuildContext context) {
    final best = offers.map((o) => (o['total_price'] as num).toDouble()).reduce((a, b) => a < b ? a : b);
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('compare_quotes'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          scrollDirection: Axis.horizontal,
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final o in offers)
              Container(
                width: 200,
                margin: const EdgeInsetsDirectional.only(end: 12),
                padding: const EdgeInsets.all(14),
                decoration: cardBox(),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text((names[o['professional_id']] ?? '').isEmpty ? tr('professional') : names[o['professional_id']]!, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 8),
                  Text('${fmtNum(o['total_price'] as num)} ${tr('tnd')}', style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800, fontSize: 18)),
                  if ((o['total_price'] as num).toDouble() == best) Padding(padding: const EdgeInsets.only(top: 4), child: StatusBadge(label: tr('best_price'))),
                  const SizedBox(height: 12),
                  kv(tr('delay'), o['delay_days'] == null ? '-' : '${o['delay_days']} ${tr('days')}'),
                  kv(tr('valid_until'), fmtDate(o['valid_until'] as String?)),
                  Text(tr('included'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  const SizedBox(height: 4),
                  for (final it in (List<Map<String, dynamic>>.from(o['offer_items'] as List)..sort((a, b) => (a['sort_order'] as int).compareTo(b['sort_order'] as int))))
                    Padding(padding: const EdgeInsets.only(bottom: 2), child: Text('• ${it['label']}', style: const TextStyle(fontSize: 13))),
                  const SizedBox(height: 12),
                  AppButton(
                    label: tr('quote_detail'),
                    secondary: true,
                    onPressed: () async {
                      final changed = await Navigator.push<bool>(
                        context,
                        LenaRoute(builder: (_) => OfferDetailScreen(offer: o, proName: (names[o['professional_id']] ?? '').isEmpty ? tr('professional') : names[o['professional_id']]!, requestActive: true)),
                      );
                      if (changed == true && context.mounted) Navigator.pop(context, true);
                    },
                  ),
                ]),
              ),
          ]),
        ),
      ),
    );
  }
}

// C27 — Détail d'un devis : accepter ou refuser
class OfferDetailScreen extends StatefulWidget {
  final DbRow offer;
  final String proName;
  final bool requestActive;
  const OfferDetailScreen({super.key, required this.offer, required this.proName, required this.requestActive});
  @override
  State<OfferDetailScreen> createState() => _OfferDetailScreenState();
}

class _OfferDetailScreenState extends State<OfferDetailScreen> {
  bool _busy = false;

  Future<void> _accept() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(tr('accept_confirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('accept_quote'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await RequestsRepo.acceptOffer(widget.offer['id'] as String);
      if (mounted) {
        showMsg(context, tr('quote_accepted_msg'));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _decline() async {
    setState(() => _busy = true);
    try {
      await RequestsRepo.declineOffer(widget.offer['id'] as String);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.offer;
    final items = List<Map<String, dynamic>>.from(o['offer_items'] as List)..sort((a, b) => (a['sort_order'] as int).compareTo(b['sort_order'] as int));
    final canAct = widget.requestActive && o['status'] == 'sent';
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('quote_detail'))),
      body: SafeArea(
        child: ListView(padding: (const EdgeInsets.all(20)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
          Row(children: [
            Expanded(child: Text(widget.proName, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark))),
            statusChip('os', o['status'] as String),
          ]),
          const SizedBox(height: 16),
          Text(tr('total_price'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          Text('${fmtNum(o['total_price'] as num)} ${tr('tnd')}', style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800, fontSize: 28)),
          sectionTitle(context, tr('included')),
          for (final it in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(children: [
                Expanded(child: Text(it['label'] as String)),
                if (it['amount'] != null) Text('${fmtNum(it['amount'] as num)} ${tr('tnd')}', style: TextStyle(color: AppColors.textSecondary)),
              ]),
            ),
          const Divider(),
          if (o['delay_days'] != null) kv(tr('delay'), '${o['delay_days']} ${tr('days')}'),
          kv(tr('valid_until'), fmtDate(o['valid_until'] as String?)),
          if (((o['message'] as String?) ?? '').isNotEmpty) kv(tr('message_opt'), o['message'] as String),
          if (((o['conditions'] as String?) ?? '').isNotEmpty) kv(tr('conditions'), o['conditions'] as String),
          if (canAct) ...[
            const SizedBox(height: 20),
            AppButton(label: tr('accept_quote'), loading: _busy, onPressed: _accept),
            const SizedBox(height: 10),
            AppButton(label: tr('decline_quote'), secondary: true, onPressed: _busy ? null : _decline),
          ],
        ]),
      ),
    );
  }
}
