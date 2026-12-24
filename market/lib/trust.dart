// Étape 2 : fiabilité et recours, retours, ventes flash, litiges, avis, contrat PDF, abonnements, comparaison par lien.
import 'questions.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'auth.dart';
import 'client.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import 'core.dart';
import 'launch.dart';
import 'grow.dart';
import 'i18n.dart';
import 'orders.dart';
import 'batch.dart';
import 'justice.dart';
import 'bridge.dart' show shareInvite;
import 'site_editor.dart' show MerchantSiteCard;
import 'actions_log.dart' show MerchantActionsScreen;
import 'team.dart' show MerchantTeamScreen;
import 'automations.dart' show MerchantAutomationsScreen;
import 'developer.dart' show MerchantDeveloperScreen;
import 'lena_ai.dart' show MerchantAiScreen;
part 'trust_links.dart';
part 'trust_admin.dart';

String leftTime(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  if (d == null) return '';
  final x = d.difference(DateTime.now());
  if (x.isNegative) return '0 min';
  return x.inHours >= 1 ? '${x.inHours} h ${x.inMinutes % 60} min' : '${x.inMinutes} min';
}

Widget stars(num? r, {double size = 16}) => Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 1; i <= 5; i++)
        Icon(i <= (r ?? 0).round() ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: const Color(0xFFF5A524)),
    ]);

// ================================================================ Autour d'une commande
class OrderExtras extends StatefulWidget {
  final Map<String, dynamic> order;
  final VoidCallback onChanged;
  const OrderExtras({super.key, required this.order, required this.onChanged});
  @override
  State<OrderExtras> createState() => _OrderExtrasState();
}

class _OrderExtrasState extends State<OrderExtras> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async => asMap(await sb.rpc('mk_order_extras', params: {'p_order': widget.order['id']}));
  void _done() {
    setState(() => _f = _load());
    widget.onChanged();
  }

  String get _id => '${widget.order['id']}';
  String get _viewer => '${widget.order['viewer']}';
  String get _status => '${widget.order['status']}';

  Future<void> _returnRequest(Map<String, dynamic> x) async {
    final canDefect = x['can_return'] == true, canWithdraw = x['can_withdraw'] == true;
    String? kind = canDefect && !canWithdraw ? 'defect' : (!canDefect && canWithdraw ? 'withdrawal' : null);
    if (kind == null) {
      kind = await showModalBottomSheet<String>(
        context: context,
        showDragHandle: true,
        builder: (b) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: const Icon(Icons.report_problem_outlined, color: cRed),
              title: Text(t('ret_defect'), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(t('ret_defect_sub')),
              onTap: () => Navigator.pop(b, 'defect'),
            ),
            ListTile(
              leading: const Icon(Icons.undo_rounded, color: cNavy),
              title: Text(t('ret_withdraw'), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(tf('ret_withdraw_sub', {'d': when(x['withdraw_until'])})),
              onTap: () => Navigator.pop(b, 'withdrawal'),
            ),
            const SizedBox(height: 8),
          ]),
        ),
      );
    }
    if (kind == null || !mounted) return;
    final r = await askText(context, t(kind == 'withdrawal' ? 'ret_withdraw' : 'return_request'),
        label: t(kind == 'withdrawal' ? 'ret_withdraw_reason' : 'return_reason'), required: kind != 'withdrawal');
    if (r == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_return_request', params: {'p_id': _id, 'p_reason': r, 'p_kind': kind}), done: t('saved'))) _done();
  }

  Future<void> _returnDecide(bool accept) async {
    final note = await askText(context, accept ? t('return_accept') : t('return_refuse'), label: accept ? t('note_opt') : t('reason'), required: !accept);
    if (note == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_merchant_return_decide', params: {'p_id': _id, 'p_accept': accept, 'p_note': note}), done: t('saved'))) _done();
  }

  Future<void> _review(Map<String, dynamic>? r) async {
    var rating = (r?['rating'] as num?)?.toInt() ?? 5;
    final c = TextEditingController(text: '${r?['comment'] ?? ''}');
    final photos = [for (final x in (r?['photos'] as List? ?? const [])) '$x'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => StatefulBuilder(
        builder: (b, set) => AlertDialog(
          title: Text(t('review_give')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 1; i <= 5; i++)
                IconButton(tooltip: t('tt_rate'), 
                  onPressed: () => set(() => rating = i),
                  icon: Icon(i <= rating ? Icons.star_rounded : Icons.star_outline_rounded, color: const Color(0xFFF5A524), size: 34),
                ),
            ]),
            TextField(controller: c, maxLines: 3, decoration: InputDecoration(labelText: t('review_comment'))),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final ph in photos)
                Stack(children: [
                  NetImage(ph, width: 60, height: 60, radius: 10),
                  PositionedDirectional(top: 0, end: 0, child: InkWell(onTap: () => set(() => photos.remove(ph)), child: const Icon(Icons.cancel, color: cRed, size: 18))),
                ]),
              if (photos.length < 4)
                InkWell(
                  onTap: () async {
                    final p = await pickAndUpload(b);
                    if (p != null) set(() => photos.add(p));
                  },
                  child: Container(width: 60, height: 60, decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), border: Border.all(color: cBlue)),
                      child: const Icon(Icons.add_a_photo_outlined, color: cBlue)),
                ),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('save'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () async {
      await sb.rpc('mk_review_save', params: {'p_order': _id, 'p_rating': rating, 'p_comment': c.text.trim()});
      if (photos.isNotEmpty || (r?['photos'] as List? ?? const []).isNotEmpty) await sb.rpc('mk_review_photos', params: {'p_order': _id, 'p_photos': photos});
    }, done: t('saved'))) _done();
  }

  Future<void> _reply(Map<String, dynamic> r) async {
    final x = await askText(context, t('review_reply'), initial: '${r['reply'] ?? ''}');
    if (x == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_review_reply', params: {'p_order': _id, 'p_reply': x}), done: t('saved'))) _done();
  }

  Future<void> _openDispute() async {
    final ok = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => _DisputeSheet(orderId: _id));
    if (ok == true) _done();
  }

  Future<void> _respond(Map<String, dynamic> d) async {
    final x = await askText(context, t('dispute_respond'));
    if (x == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_dispute_respond', params: {'p_id': d['id'], 'p_text': x}), done: t('saved'))) _done();
  }

  Future<void> _flashFromReturn() async {
    final items = asList(widget.order['items']);
    if (items.isEmpty) return;
    final ok = await showFlashEditor(context, productId: '${items.first['product_id']}', name: '${items.first['name']}',
        price: items.first['unit_price'] as num?, qty: (items.first['qty'] as num?)?.toInt() ?? 1, sourceOrder: _id);
    if (ok) _done();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final x = s.data ?? {};
          if (x.isEmpty) return const SizedBox.shrink();
          final review = x['review'] == null ? null : asMap(x['review']);
          final disputes = asList(x['disputes']);
          final refusal = x['refusal'] == null ? null : asMap(x['refusal']);
          final out = <Widget>[RescueBox(order: widget.order, onChanged: widget.onChanged)];

          // Commerçant : demande de retour à traiter
          if (_viewer == 'merchant' && _status == 'return_requested') {
            out.add(Box(color: const Color(0xFFF3EEFF), children: [
              Text(t('return_pending'), style: const TextStyle(fontWeight: FontWeight.w900)),
              Text(reasonText(widget.order['reason'])),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => _returnDecide(false), child: Text(t('return_refuse')))),
                const SizedBox(width: 8),
                Expanded(child: FilledButton(onPressed: () => _returnDecide(true), child: Text(t('return_accept')))),
              ]),
            ]));
          }
          // Commerçant : colis retourné → vente flash
          if (_viewer == 'merchant' && _status == 'returned' && widget.order['restocked_at'] == null) {
            out.add(Box(color: const Color(0xFFF3EEFF), children: [
              Text(t('returned_what'), style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      if (await run(context, () => sb.rpc('mk_merchant_restock', params: {'p_id': _id}), done: t('restocked'))) _done();
                    },
                    icon: const Icon(Icons.inventory_rounded),
                    label: Text(t('restock')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(child: FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: cOrange), onPressed: _flashFromReturn,
                    icon: const Icon(Icons.bolt_rounded), label: Text(t('flash_from_return')))),
              ]),
            ]));
          }
          // Client : refus compté sur cette commande
          if (refusal != null && _viewer == 'client') {
            out.add(Box(color: const Color(0xFFFFF3EC), children: [
              Row(children: [
                const Icon(Icons.report_gmailerrorred_rounded, color: cOrange),
                const SizedBox(width: 8),
                Expanded(child: Text('${t('reliability')} : ${t('r_${refusal['status']}')}', style: const TextStyle(fontWeight: FontWeight.w800))),
              ]),
              if (refusal['status'] == 'counted' && refusal['appeal_at'] == null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReliabilityScreen())).then((_) => _done()),
                    child: Text(t('appeal')),
                  ),
                ),
            ]));
          }
          // Client : retour, avis
          if (x['can_return'] == true || x['can_withdraw'] == true) {
            out.add(OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              onPressed: () => _returnRequest(x),
              icon: const Icon(Icons.assignment_return_outlined),
              label: Text(t('return_request')),
            ));
            out.add(Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 10),
              child: Text(
                  [
                    if (x['can_return'] == true) tf('return_hint', {'d': x['return_days']}),
                    if (x['can_withdraw'] == true) tf('ret_withdraw_hint', {'d': when(x['withdraw_until'])}),
                  ].join('\n'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: cMuted, fontSize: 12)),
            ));
          }
          if (review != null || x['can_review'] == true) {
            out.add(Box(children: [
              Row(children: [
                Text(review == null ? t('review_give') : t('review_yours'), style: const TextStyle(fontWeight: FontWeight.w900)),
                const Spacer(),
                if (review != null) stars(review['rating'] as num?),
              ]),
              if ('${review?['comment'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${review!['comment']}')),
              if ((review?['photos'] as List? ?? const []).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, children: [for (final ph in review!['photos'] as List) NetImage('$ph', width: 56, height: 56, radius: 10)]),
                ),
              if ('${review?['reply'] ?? ''}'.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(12)),
                  child: Text('${t('merchant_reply')} : ${review!['reply']}'),
                ),
              if (_viewer == 'client' && x['can_review'] == true)
                Align(alignment: AlignmentDirectional.centerEnd, child: TextButton(onPressed: () => _review(review), child: Text(review == null ? t('review_give') : t('edit')))),
              if (_viewer == 'merchant' && review != null)
                Align(alignment: AlignmentDirectional.centerEnd, child: TextButton(onPressed: () => _reply(review), child: Text(t('review_reply')))),
            ]));
          }
          // Litiges
          for (final d in disputes) {
            final mine = d['role'] == _viewer;
            out.add(Box(color: d['status'] == 'open' ? const Color(0xFFFEF2F2) : null, children: [
              Row(children: [
                const Icon(Icons.gavel_rounded, color: cRed, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text('${d['reason']}', style: const TextStyle(fontWeight: FontWeight.w900))),
                Pill(t('d_${d['status']}')),
              ]),
              const SizedBox(height: 6),
              Text('${d['details'] ?? ''}'),
              Text('${t(d['role'] == 'client' ? 'customer' : 'merchant')} · ${when(d['created_at'])}', style: const TextStyle(color: cMuted, fontSize: 12)),
              for (final e in (d['evidence'] as List? ?? const []))
                TextButton.icon(
                  onPressed: () async {
                    try {
                      await openUrl(await sb.storage.from('mk-private').createSignedUrl('$e', 600));
                    } catch (err) {
                      if (context.mounted) toast(context, errText(err), error: true);
                    }
                  },
                  icon: const Icon(Icons.image_outlined),
                  label: const Text('📎'),
                ),
              if ('${d['response'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('${t(mine ? 'dispute_response' : 'dispute_my_response')} : ${d['response']}'),
              ],
              if ('${d['resolution'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text('${t('dispute_resolution')} : ${d['resolution']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              ],
              if (d['status'] == 'open' && !mine && '${d['response'] ?? ''}'.isEmpty && (_viewer == 'client' || _viewer == 'merchant'))
                Align(alignment: AlignmentDirectional.centerEnd, child: TextButton(onPressed: () => _respond(d), child: Text(t('dispute_respond')))),
            ]));
          }
          if (disputes.isNotEmpty) out.add(DisputeFlow(orderId: _id, onChanged: widget.onChanged));
          if (x['can_dispute'] == true) {
            out.add(TextButton.icon(
              onPressed: _openDispute,
              icon: const Icon(Icons.gavel_rounded, color: cRed),
              label: Text(t('dispute_open'), style: const TextStyle(color: cRed)),
            ));
          }
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
        },
      );
}

class _DisputeSheet extends StatefulWidget {
  final String orderId;
  const _DisputeSheet({required this.orderId});
  @override
  State<_DisputeSheet> createState() => _DisputeSheetState();
}

class _DisputeSheetState extends State<_DisputeSheet> {
  final _reason = TextEditingController(), _details = TextEditingController();
  final List<String> _ev = [];
  bool _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_dispute_open', params: {
          'p_order': widget.orderId, 'p_reason': _reason.text.trim(), 'p_details': _details.text.trim(), 'p_evidence': _ev,
        }), done: t('saved'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('dispute_open'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 12),
          TextField(controller: _reason, decoration: InputDecoration(labelText: t('dispute_reason'))),
          const SizedBox(height: 10),
          TextField(controller: _details, maxLines: 4, decoration: InputDecoration(labelText: t('dispute_details'))),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _ev.length >= 4
                ? null
                : () async {
                    final p = await pickAndUpload(context, bucket: 'mk-private');
                    if (p != null) setState(() => _ev.add(p));
                  },
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text('${t('dispute_evidence')}${_ev.isEmpty ? '' : ' (${_ev.length})'}'),
          ),
          const SizedBox(height: 12),
          MainButton(t('dispute_open'), busy: _busy, color: cRed, onPressed: _go, icon: Icons.gavel_rounded),
        ]),
      );
}

// ================================================================ Fiabilité et recours (client)
class ReliabilityScreen extends StatefulWidget {
  const ReliabilityScreen({super.key});
  @override
  State<ReliabilityScreen> createState() => _ReliabilityScreenState();
}

class _ReliabilityScreenState extends State<ReliabilityScreen> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async => asMap(await sb.rpc('mk_my_reliability'));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('reliability'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final d = s.data ?? {};
            final counted = (d['counted'] as num? ?? 0).toInt(), limit = (d['limit'] as num? ?? 3).toInt();
            final blocked = counted >= limit;
            return ListView(padding: const EdgeInsets.all(16), children: [
              Box(color: blocked ? const Color(0xFFFEF2F2) : const Color(0xFFEFFAF3), children: [
                Row(children: [
                  Icon(blocked ? Icons.block_rounded : Icons.verified_user_rounded, color: blocked ? cRed : cGreen, size: 30),
                  const SizedBox(width: 10),
                  Expanded(child: Text(blocked ? t('rel_blocked') : t('rel_ok'), style: const TextStyle(fontWeight: FontWeight.w800))),
                ]),
                const SizedBox(height: 10),
                LinearProgressIndicator(value: limit == 0 ? 0 : (counted / limit).clamp(0, 1).toDouble(), color: blocked ? cRed : cOrange, backgroundColor: cLine,
                    minHeight: 8, borderRadius: BorderRadius.circular(9)),
                const SizedBox(height: 6),
                Text('${t('rel_counted')} : $counted / $limit · ${t('m_k_delivered')} : ${d['delivered'] ?? 0}'),
              ]),
              Box(color: cSoft, children: [Text(tf('rel_rule', {'n': limit, 'd': d['window_days']}))]),
              for (final r in asList(d['refusals']))
                Box(children: [
                  Row(children: [
                    Expanded(child: Text('${r['number']} · ${r['merchant']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                    Pill(t('r_${r['status']}'), fg: r['status'] == 'cancelled' ? cGreen : r['status'] == 'appealed' ? cBlue : cOrange),
                  ]),
                  Text('${reasonText(r['reason'])} · ${when(r['at'])}', style: const TextStyle(color: cMuted)),
                  if ('${r['appeal_text'] ?? ''}'.isNotEmpty) Text('« ${r['appeal_text']} »'),
                  if ('${r['decision_note'] ?? ''}'.isNotEmpty) Text('${t('dispute_resolution')} : ${r['decision_note']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (r['status'] == 'counted' && r['appeal_text'] == null)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: FilledButton.tonal(
                        onPressed: () async {
                          final x = await askText(context, t('appeal'), label: t('appeal_hint'));
                          if (x == null || !context.mounted) return;
                          if (await run(context, () => sb.rpc('mk_appeal', params: {'p_id': r['id'], 'p_text': x}), done: t('appeal_sent'))) {
                            setState(() => _f = _load());
                          }
                        },
                        child: Text(t('appeal')),
                      ),
                    ),
                ]),
            ]);
          },
        ),
      );
}

// ================================================================ Ventes flash
Future<bool> showFlashEditor(BuildContext context, {required String productId, required String name, num? price, int qty = 1, String? sourceOrder}) async {
  final p = TextEditingController(text: price == null ? '' : '${(price * .7).round()}');
  final q = TextEditingController(text: '$qty');
  final h = TextEditingController(text: '24');
  final ok = await showDialog<bool>(
    context: context,
    builder: (b) => AlertDialog(
      title: Text('⚡ $name'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        if (price != null) Text('${t('m_price')} : ${money(price)}', style: const TextStyle(color: cMuted)),
        TextField(controller: p, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('flash_price'))),
        TextField(controller: q, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('flash_qty'))),
        TextField(controller: h, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('flash_hours'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('confirm'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return run(context, () => sb.rpc('mk_flash_save', params: {
        'p_product': productId, 'p_price': num.tryParse(p.text.replaceAll(',', '.')), 'p_qty': int.tryParse(q.text) ?? 1,
        'p_hours': int.tryParse(h.text) ?? 24, 'p_source_order': sourceOrder,
      }), done: t('flash_new'));
}

class FlashStrip extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const FlashStrip(this.items, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [cOrange, Color(0xFFFF8A3D)]),
          borderRadius: BorderRadius.circular(22),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.bolt_rounded, color: Colors.white),
            const SizedBox(width: 6),
            Text(t('flash'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
          ]),
          const SizedBox(height: 10),
          SizedBox(
            height: 196,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final p in items)
                InkWell(
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: '${p['id']}'))),
                  child: Container(
                    width: 140,
                    margin: const EdgeInsetsDirectional.only(end: 10),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: NetImage(p['image'] as String?, width: double.infinity)),
                      const SizedBox(height: 6),
                      Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Row(children: [
                        Text(money(asMap(p['flash'])['price']), style: const TextStyle(color: cOrange, fontWeight: FontWeight.w900)),
                        const SizedBox(width: 4),
                        Flexible(child: Text(money(p['price']), overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: cMuted, fontSize: 11, decoration: TextDecoration.lineThrough))),
                      ]),
                      Text(tf('flash_ends', {'t': leftTime(asMap(p['flash'])['ends_at'])}), style: const TextStyle(color: cMuted, fontSize: 11)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      );
}

// ================================================================ Avis d'une boutique
class StoreReviews extends StatelessWidget {
  final String merchantId;
  final num? rating;
  final int count;
  const StoreReviews({super.key, required this.merchantId, this.rating, this.count = 0});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_store_reviews:${{'p_merchant': merchantId}}',
        load: () => sb.rpc('mk_store_reviews', params: {'p_merchant': merchantId}).then(asList),        builder: (_, s) {
          final l = s.data ?? [];
          return Box(children: [
            Row(children: [
              Text(t('reviews'), style: const TextStyle(fontWeight: FontWeight.w900)),
              const Spacer(),
              if (count > 0) ...[stars(rating), const SizedBox(width: 6), Text('${rating ?? ''} ($count)')],
            ]),
            if (l.isEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('no_reviews'), style: const TextStyle(color: cMuted))),
            for (final r in l.take(10)) ...[
              const Divider(),
              Row(children: [
                Text('${r['name']}'.isEmpty ? '—' : '${r['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(width: 8),
                stars(r['rating'] as num?, size: 14),
                const Spacer(),
                Text(when(r['at']).split(' ').first, style: const TextStyle(color: cMuted, fontSize: 11)),
              ]),
              if ('${r['comment'] ?? ''}'.isNotEmpty) Text('${r['comment']}'),
              if ((r['photos'] as List? ?? const []).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Wrap(spacing: 6, children: [
                    for (final ph in r['photos'] as List)
                      GestureDetector(onTap: () => openUrl(publicUrl('$ph')), child: NetImage('$ph', width: 64, height: 64, radius: 10)),
                  ]),
                ),
              if (r['verified'] == true)
                Row(children: [
                  const Icon(Icons.verified_rounded, size: 14, color: cGreen),
                  const SizedBox(width: 4),
                  Text(t('rv_verified'), style: const TextStyle(color: cGreen, fontSize: 11.5, fontWeight: FontWeight.w700)),
                ]),
              if ('${r['reply'] ?? ''}'.isNotEmpty) Text('↳ ${r['reply']}', style: const TextStyle(color: cBlue)),
            ],
          ]);
        },
      );
}

// ================================================================ Contrat en PDF
Future<void> agreementPdf(BuildContext context, Map<String, dynamic> g) async {
  try {
    final base = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final ar = await PdfGoogleFonts.notoSansArabicRegular();
    final sn = asMap(g['snapshot']), cu = asMap(sn['customer']), me = asMap(sn['merchant']), te = asMap(sn['terms']);
    final theme = pw.ThemeData.withFont(base: base, bold: bold, fontFallback: [ar]);
    pw.Widget kv(String k, String v) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 4),
          child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.SizedBox(width: 150, child: pw.Text(k, style: const pw.TextStyle(color: PdfColors.grey700))),
            pw.Expanded(child: pw.Text(v)),
          ]),
        );
    final doc = pw.Document(theme: theme);
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      build: (_) => [
        pw.Row(children: [
          pw.Container(
            width: 34, height: 34, alignment: pw.Alignment.center,
            decoration: pw.BoxDecoration(color: PdfColor.fromInt(0xFF1565D8), borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Text('L', style: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 18)),
          ),
          pw.SizedBox(width: 10),
          pw.Text('LENA — ${t('agreement')}', style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        ]),
        pw.SizedBox(height: 6),
        pw.Text('${g['number']} · ${t('order')} ${sn['order_number']} · ${tf('agreement_version', {'v': g['version']})} · ${when(g['created_at'])}'),
        pw.Divider(),
        kv(t('merchant'), '${me['name']}${me['verified'] == true ? ' (${t('verified')})' : ''}\n${me['phone'] ?? ''} — ${me['address'] ?? ''} ${me['governorate'] ?? ''}'),
        kv(t('customer'), '${cu['name']}\n${cu['phone'] ?? ''}\n${cu['address'] ?? ''}, ${cu['city'] ?? ''} — ${cu['governorate'] ?? ''}'),
        pw.Divider(),
        pw.TableHelper.fromTextArray(
          headers: [t('qty'), t('m_product_name'), t('m_price'), t('total')],
          data: [
            for (final it in asList(sn['items']))
              ['${it['qty']}', '${it['name']}${it['variant'] != null ? ' (${it['variant']})' : ''}', money(it['unit_price']), money(it['total'])],
          ],
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          cellAlignment: pw.Alignment.centerLeft,
        ),
        pw.SizedBox(height: 6),
        kv(t('delivery_fee'), money(sn['delivery_fee'])),
        kv(t('total'), '${money(sn['total'])} — ${t('cod')}'),
        pw.Divider(),
        kv(t('delivery_cond'), '${te['delivery'] ?? ''}'),
        kv(t('returns_cond'), '${te['returns'] ?? ''}'),
        kv(t('warranty'), '${te['warranty'] ?? ''}'),
        if (sn['return'] != null) kv(t('return_request'), jsonEncode(sn['return'])),
        if (sn['dispute'] != null) kv(t('disputes'), '${asMap(sn['dispute'])['reason']} — ${asMap(sn['dispute'])['resolution']}'),
        if ('${g['change_note'] ?? ''}'.isNotEmpty) kv(t('agreement_changes'), '${g['change_note']}'),
        pw.Divider(),
        kv(t('agreement_client_ok'), when(g['client_accepted_at'])),
        kv(t('agreement_merchant_ok'), g['merchant_accepted_at'] == null ? t('agreement_waiting') : when(g['merchant_accepted_at'])),
        pw.SizedBox(height: 16),
        pw.Text(t('agreement_legal'), style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
      ],
    ));
    final Uint8List bytes = await doc.save();
    await Printing.sharePdf(bytes: bytes, filename: '${g['number']}-v${g['version']}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

// ================================================================ Commerçant : flash + abonnement
class MerchantMore extends StatefulWidget {
  const MerchantMore({super.key});
  @override
  State<MerchantMore> createState() => _MerchantMoreState();
}

class _MerchantMoreState extends State<MerchantMore> {
  late Future<List<Object?>> _f = _load();
  Future<List<Object?>> _load() => Future.wait([sb.rpc('mk_merchant_flash'), sb.rpc('mk_merchant_billing'), sb.rpc('mk_merchant_products')]);
  void _reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) return EmptyState(errText(s.error!));
          final flash = asList(s.data![0]), bill = asMap(s.data![1]), products = asList(s.data![2]);
          final fees = asMap(bill['fees']);
          final reqs = asList(bill['requests']);
          final pending = reqs.any((r) => r['status'] == 'pending');
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              const MerchantSiteCard(),
              Box(padding: const EdgeInsets.symmetric(horizontal: 4), children: [
                ListTile(
                  leading: const Icon(Icons.forum_rounded, color: cOrange),
                  title: Text(t('sq_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(t('sq_entry_sub')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantQuestionsScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.history_rounded, color: cNavy),
                  title: Text(t('al_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(t('al_entry_sub')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantActionsScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.groups_rounded, color: cBlue),
                  title: Text(t('tm_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(t('tm_entry_sub')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantTeamScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.auto_awesome_rounded, color: Color(0xFF6D3BD8)),
                  title: const Text('LENA IA', style: TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(t('ai_entry_sub')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantAiScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.auto_mode_rounded, color: cOrange),
                  title: Text(t('au_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(t('au_entry_sub')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantAutomationsScreen())),
                ),
                ListTile(
                  leading: const Icon(Icons.code_rounded, color: cBlue),
                  title: Text(t('dv_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(t('dv_entry_sub')),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantDeveloperScreen())),
                ),
              ]),
              const SizedBox(height: 12),
              SectionTitle('⚡ ${t('flash')}', action: t('add'), onAction: () async {
                final p = await showModalBottomSheet<Map<String, dynamic>>(
                  context: context,
                  builder: (b) => SafeArea(
                    child: ListView(shrinkWrap: true, children: [
                      for (final p in products.where((x) => x['active'] == true))
                        ListTile(
                          leading: NetImage((p['images'] as List?)?.firstOrNull as String?, width: 44, height: 44),
                          title: Text('${p['name']}'),
                          subtitle: Text('${money(p['price'])} · ${t('m_stock')} ${p['stock']}'),
                          onTap: () => Navigator.pop(b, p),
                        ),
                    ]),
                  ),
                );
                if (p == null || !context.mounted) return;
                if (await showFlashEditor(context, productId: '${p['id']}', name: '${p['name']}', price: p['price'] as num?)) _reload();
              }),
              if (flash.isEmpty) Box(children: [Text(t('empty'), style: const TextStyle(color: cMuted))]),
              for (final f in flash)
                Box(padding: const EdgeInsets.all(8), children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: NetImage(f['image'] as String?, width: 48, height: 48),
                    title: Text('${f['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${money(f['flash_price'])} (${money(f['price'])}) · ${f['sold']}/${f['qty']}'
                        '${f['live'] == true ? ' · ${tf('flash_ends', {'t': leftTime(f['ends_at'])})}' : ''}'
                        '${f['from_return'] == true ? ' · ${t('flash_from_ret_badge')}' : ''}'),
                    trailing: f['live'] == true
                        ? TextButton(
                            onPressed: () async {
                              if (await run(context, () => sb.rpc('mk_flash_cancel', params: {'p_id': f['id']}))) _reload();
                            },
                            child: Text(t('flash_stop')))
                        : Pill(t('flash_over')),
                  ),
                ]),
              const PromoManager(),
              const MerchantBalances(),
              SectionTitle(t('billing')),
              Box(children: [
                Text((fees['commission_free'] as num? ?? 0) == 0 && (fees['commission_subscribed'] as num? ?? 0) == 0
                    ? t('ls_merchant_free')
                    : tf('commission_rule', {'a': fees['commission_free'], 'b': fees['commission_subscribed']})),
                const SizedBox(height: 8),
                Text(bill['subscribed_until'] != null && DateTime.tryParse('${bill['subscribed_until']}')!.isAfter(DateTime.now().subtract(const Duration(days: 1)))
                    ? tf('sub_until', {'d': bill['subscribed_until']})
                    : t('sub_none'),
                    style: const TextStyle(fontWeight: FontWeight.w900)),
              ]),
              KpiGrid([Kpi(money(bill['commission_due']), t('commission_due'), color: cOrange), Kpi(money(bill['commission_paid'] ?? 0), t('cm_paid'), color: cGreen), Kpi(money(bill['commission_30d']), t('commission_30d'))]),
              const SizedBox(height: 12),
              for (final p in asList(fees['plans']))
                Box(padding: const EdgeInsets.all(8), children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(backgroundColor: cSoft, child: Icon(Icons.workspace_premium_rounded, color: cBlue)),
                    title: Text(tHas('plan_${p['id']}') ? t('plan_${p['id']}') : '${p['id']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                    subtitle: Text('${money(p['price'])} · ${p['months']} mois'),
                    trailing: FilledButton(
                      onPressed: pending
                          ? null
                          : () async {
                              if (await run(context, () => sb.rpc('mk_subscription_request', params: {'p_plan': p['id']}), done: t('saved'))) _reload();
                            },
                      child: Text(t('subscribe')),
                    ),
                  ),
                ]),
              Text(t('sub_pay_note'), style: const TextStyle(color: cMuted, fontSize: 12)),
              const SizedBox(height: 8),
              for (final r in reqs)
                Text('${when(r['created_at'])} · ${r['plan']} · ${money(r['price'])} · ${t('req_${r['status']}')}', style: const TextStyle(color: cMuted, fontSize: 12.5)),
            ]),
          );
        },
      );
}

// ================================================================ « Vu ailleurs ? » (même esprit que la carte « Acheter depuis un post » de Lena)
class SeenElsewhereCard extends StatelessWidget {
  const SeenElsewhereCard({super.key});

  Widget _chip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Container(
            color: cNavy,
            child: Stack(children: [
              PositionedDirectional(end: -40, top: -50,
                  child: Container(width: 170, height: 170, decoration: BoxDecoration(shape: BoxShape.circle, color: cSky.withValues(alpha: .35)))),
              PositionedDirectional(end: 14, top: 14,
                  child: Container(width: 18, height: 18, decoration: BoxDecoration(shape: BoxShape.circle, color: cOrange.withValues(alpha: .9)))),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(99)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFFFFB27A)),
                        const SizedBox(width: 4),
                        Text(t('se_badge'), style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 70),
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${t('se_hero_1')}\n'),
                        TextSpan(text: t('se_hero_2'), style: const TextStyle(color: Color(0xFFFF8A57))),
                      ]),
                      style: const TextStyle(color: Colors.white, fontSize: 24, height: 1.12, fontWeight: FontWeight.w900, letterSpacing: -.6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(t('se_sub'), style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 13.5, height: 1.35)),
                  const SizedBox(height: 12),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    _chip(Icons.camera_alt_rounded, 'Instagram'),
                    _chip(Icons.facebook_rounded, 'Facebook'),
                    _chip(Icons.music_note_rounded, 'TikTok'),
                    _chip(Icons.language_rounded, t('se_sites')),
                  ]),
                  const SizedBox(height: 14),
                  const _PasteBar(),
                ]),
              ),
            ]),
          ),
        ),
      );
}


/// Zone de lien directement dans la carte : on colle ici, sans fenêtre en plus
class _PasteBar extends StatefulWidget {
  const _PasteBar();
  @override
  State<_PasteBar> createState() => _PasteBarState();
}

class _PasteBarState extends State<_PasteBar> {
  final _c = TextEditingController();
  final _focus = FocusNode();

  void _open(String link) {
    _c.clear();
    FocusScope.of(context).unfocus();
    Navigator.push(context, MaterialPageRoute(builder: (_) => CompareScreen(link: link)));
  }

  String? _linkIn(String s) => RegExp(r'https?://\S+').firstMatch(s)?.group(0);

  Future<void> _paste() async {
    final typed = _linkIn(_c.text);
    if (typed != null) return _open(typed);
    try {
      final d = await Clipboard.getData(Clipboard.kTextPlain);
      final l = _linkIn(d?.text ?? '');
      if (l != null && mounted) return _open(l);
    } catch (e, st) { logError(e, 'trust', st); }
    if (mounted) {
      _focus.requestFocus();
      toast(context, t('se_no_link'), error: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
        padding: const EdgeInsetsDirectional.fromSTEB(14, 6, 6, 6),
        child: Row(children: [
          const Icon(Icons.link_rounded, color: cBlue),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: _c,
              focusNode: _focus,
              keyboardType: TextInputType.url,
              textInputAction: TextInputAction.go,
              style: const TextStyle(color: cNavy, fontSize: 14),
              onChanged: (v) {
                final l = _linkIn(v);
                if (l != null) _open(l);
              },
              onSubmitted: (v) {
                final l = _linkIn(v);
                if (l != null) _open(l);
              },
              decoration: InputDecoration(
                hintText: t('se_paste_ph'),
                hintStyle: const TextStyle(color: Color(0xFF6B6B70), fontSize: 14),
                border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none,
                filled: false, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: cOrange, minimumSize: const Size(0, 46),
                padding: const EdgeInsets.symmetric(horizontal: 14), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            onPressed: _paste,
            icon: const Icon(Icons.content_paste_rounded, size: 18),
            label: Text(t('se_paste_btn'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      );
}
