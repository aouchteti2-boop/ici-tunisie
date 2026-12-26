// LENA – fonctions de croissance : acheter depuis un post, recommandations, réputation, suivi,
// panier multi-boutiques, stats commerçant, caisse livreur, tableau de bord admin, exports.
import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core.dart';
import 'wallet.dart';
import 'launch.dart';
import 'i18n.dart';
import 'client.dart';
import 'auth.dart';
import 'bridge.dart';
import 'route.dart';
import 'orders.dart' show OrderScreen;
import 'lena_share.dart';

// ================================================================ Outils
/// Recherche tapée sur l'accueil, envoyée à l'onglet Recherche quand on valide
final searchQuery = ValueNotifier<String?>(null);

String waPhone(String phone) {
  final d = phone.replaceAll(RegExp(r'\D'), '');
  return d.length == 8 ? '216$d' : d;
}

Future<void> openWhatsApp(String phone, [String text = '']) =>
    openUrl('https://wa.me/${waPhone(phone)}${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}');

/// Gouvernorat de l'adresse par défaut du client (null si visiteur)
String? myGovernorate() {
  final addrs = asList(AppState.i.me['addresses']);
  final a = addrs.where((a) => a['is_default'] == true).firstOrNull ?? addrs.firstOrNull;
  final g = '${a?['governorate'] ?? ''}';
  return g.isEmpty ? null : g;
}

// ================================================================ 15. Accueil instantané (dernière version gardée sur le téléphone)
class HomeCache {
  static const _k = 'lena_home_cache_v1';
  static Map<String, dynamic>? last;
  static Future<void> load() async {
    try {
      final s = (await SharedPreferences.getInstance()).getString(_k);
      if (s != null) last = asMap(jsonDecode(s));
    } catch (e, st) { logError(e, 'grow', st); }
  }

  static Future<void> save(Map<String, dynamic> d) async {
    last = d;
    try {
      await (await SharedPreferences.getInstance()).setString(_k, jsonEncode(d));
    } catch (e, st) { logError(e, 'grow', st); }
  }
}

// ================================================================ 6. Réputation sur les cartes
class PerfLine extends StatelessWidget {
  final Map<String, dynamic> p;
  const PerfLine(this.p, {super.key});
  @override
  Widget build(BuildContext context) {
    final rating = p['rating'] as num?;
    final count = (p['ratings_count'] as num?)?.toInt() ?? 0;
    final success = p['success'] as num?;
    final delivered = (p['delivered'] as num?)?.toInt() ?? 0;
    final parts = <Widget>[];
    if (rating != null && count > 0) {
      parts.add(Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.star_rounded, size: 14, color: Color(0xFFF59E0B)),
        Text(' ${rating.toStringAsFixed(1)} ($count)', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
      ]));
    }
    if (success != null) {
      parts.add(Text('${success.round()}% ${t('perf_success')}',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: success >= 85 ? cGreen : cOrange)));
    } else if (delivered > 0) {
      parts.add(Text(tf('perf_delivered', {'n': p['delivered_plus'] == true ? '+$delivered' : '$delivered'}), style: const TextStyle(fontSize: 11, color: cMuted)));
    }
    if (parts.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Wrap(spacing: 8, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: parts),
    );
  }
}

// ================================================================ 4. Recommandations
class RelatedProducts extends StatefulWidget {
  final String productId;
  const RelatedProducts({super.key, required this.productId});
  @override
  State<RelatedProducts> createState() => _RelatedProductsState();
}

class _RelatedProductsState extends State<RelatedProducts> {
  late final _f = sb.rpc('mk_related', params: {'p_product': widget.productId}).then(asMap);
  @override
  void initState() {
    super.initState();
    sb.rpc('mk_product_view', params: {'p_product': widget.productId}).catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final d = s.data ?? {};
          final tog = asList(d['together']), sim = asList(d['similar']);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (tog.isNotEmpty) ...[SectionTitle(t('rec_together')), ProductStrip(tog)],
            if (sim.isNotEmpty) ...[SectionTitle(t('rec_similar')), ProductStrip(sim)],
          ]);
        },
      );
}

class PopularIn extends StatelessWidget {
  final String gov;
  const PopularIn({super.key, required this.gov});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_popular_in:${{'p_gov': gov}}',
        load: () => sb.rpc('mk_popular_in', params: {'p_gov': gov}).then(asList),        builder: (_, s) {
          final l = s.data ?? [];
          if (l.isEmpty) return const SizedBox.shrink();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(tf('rec_popular_in', {'gov': gov})),
            ProductStrip(l),
          ]);
        },
      );
}

class ProductStrip extends StatelessWidget {
  final List<Map<String, dynamic>> items;
  const ProductStrip(this.items, {super.key});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 262,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (_, i) => SizedBox(width: 164, child: ProductCard(items[i])),
        ),
      );
}

// ================================================================ 1. Demande « commander ce produit »
class RequestProductCard extends StatefulWidget {
  final String link, title;
  final String? image;
  final num? price;
  final bool strong;
  const RequestProductCard({super.key, required this.link, required this.title, this.image, this.price, this.strong = false});
  @override
  State<RequestProductCard> createState() => _RequestProductCardState();
}

class _RequestProductCardState extends State<RequestProductCard> {
  bool _busy = false, _sent = false;

  Future<void> _send() async {
    if (!await ensureSignedIn(context, reason: t('req_login'))) return;
    if (!mounted) return;
    final note = await askText(context, t('req_note_title'), label: t('req_note_hint'), required: false);
    if (note == null || !mounted) return;
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_request_product', params: {
          'p_link': widget.link, 'p_title': widget.title,
          'p_image': (widget.image ?? '').startsWith('http') ? widget.image : null,
          'p_price': widget.price, 'p_note': note,
        }), done: t('req_sent'));
    if (mounted) setState(() { _busy = false; _sent = ok; });
  }

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [Color(0xFF1B3F72), cNavy], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(26),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.strong ? t('req_title_none') : t('req_title_other'),
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 4),
          Text(t('req_sub'), style: const TextStyle(color: Color(0xFFC9D7EC), height: 1.3)),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: cOrange, minimumSize: const Size.fromHeight(48)),
            onPressed: _sent || _busy ? null : _send,
            icon: Icon(_sent ? Icons.check_rounded : Icons.shopping_bag_outlined),
            label: Text(_sent ? t('req_sent_short') : t('req_button')),
          ),
        ]),
      );
}

class MyRequestsScreen extends StatefulWidget {
  const MyRequestsScreen({super.key});
  @override
  State<MyRequestsScreen> createState() => _MyRequestsScreenState();
}

Color reqTone(String s) => switch (s) {
      'confirmed' || 'on_the_way' || 'ordered' => cBlue,
      'delivered' || 'found' => cGreen,
      'closed' || 'cancelled' || 'expired' => cMuted,
      _ => cOrange,
    };

class _MyRequestsScreenState extends State<MyRequestsScreen> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_my_requests').then(asList);
  void _reload() => setState(() => _f = sb.rpc('mk_my_requests').then(asList));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('req_mine'))),
        body: RefreshIndicator(
          onRefresh: () async => _reload(),
          child: FutureBuilder(
            future: _f,
            builder: (_, s) {
              if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              final l = s.data ?? [];
              if (l.isEmpty) return ListView(children: [EmptyState(t('req_none'), icon: Icons.manage_search_rounded)]);
              return ListView(padding: const EdgeInsets.all(16), children: [for (final r in l) _card(r)]);
            },
          ),
        ),
      );

  Widget _card(Map<String, dynamic> r) {
    final status = '${r['status']}';
    final price = r['price'] as num?, fee = r['delivery_fee'] as num?, qty = (r['qty'] as num? ?? 1).toInt();
    final total = (r['final_total'] as num?) ?? (price == null ? null : price * qty + (fee ?? 0));
    return Box(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if ('${r['image'] ?? ''}'.isNotEmpty) ...[NetImage('${r['image']}', width: 64, height: 64), const SizedBox(width: 10)],
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['title'] ?? r['link'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
            if ('${r['shop'] ?? ''}'.isNotEmpty) Text('${r['shop']}', style: const TextStyle(color: cOrange, fontWeight: FontWeight.w700)),
            Text([if ('${r['options'] ?? ''}'.isNotEmpty) '${r['options']}', '× $qty'].join(' · '), style: const TextStyle(color: cMuted, fontSize: 12.5)),
          ]),
        ),
        Pill(t('req_s_$status'), fg: reqTone(status)),
      ]),
      const SizedBox(height: 8),
      ReqSteps(status),
      if (status == 'open' && r['merchant_id'] == null && '${r['link'] ?? ''}'.isNotEmpty) InviteHint(r),
      if (r['merchant_id'] != null && status == 'open')
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('✅ ${tf('po_waiting_shop', {'shop': '${r['merchant'] ?? ''}', 'left': leftWait(r['expires_at'])})}',
              style: const TextStyle(color: cGreen, fontWeight: FontWeight.w800)),
        ),
      if (status == 'quoted')
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFFFF7ED), borderRadius: BorderRadius.circular(16)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tf('po_quote', {'shop': '${r['merchant'] ?? ''}', 'total': money(((r['quote_total'] as num?) ?? 0) + ((r['delivery_fee'] as num?) ?? 0)),
                'post': price == null ? '—' : money(price * qty)}), style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('⏱ ${leftWait(r['quote_until'])}', style: const TextStyle(color: cOrange, fontSize: 12.5)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () async {
                    if (await run(context, () => sb.rpc('mk_request_answer', params: {'p_id': r['id'], 'p_accept': false}), done: t('saved'))) _reload();
                  },
                  child: Text(t('po_refuse')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton(
                  onPressed: () async {
                    if (await run(context, () => sb.rpc('mk_request_answer', params: {'p_id': r['id'], 'p_accept': true}), done: t('po_ordered'))) _reload();
                  },
                  child: Text(t('po_accept')),
                ),
              ),
            ]),
          ]),
        ),
      if (status == 'expired')
        Padding(padding: const EdgeInsets.only(top: 6), child: Text(t('po_expired'), style: const TextStyle(color: cMuted))),
      if (r['order_id'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${r['order_id']}'))),
            icon: const Icon(Icons.receipt_long_rounded),
            label: Text(t('po_see_order')),
          ),
        ),
                    RequestAgreementTile(asMap(r['agreement'])),
      if (total != null)
        Row(children: [
          Text(r['final_total'] != null ? t('req_total_final') : t('req_total_est'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const Spacer(),
          Text(money(total), style: const TextStyle(fontWeight: FontWeight.w900, color: cNavy, fontSize: 16)),
        ]),
      if ('${r['address'] ?? ''}'.isNotEmpty)
        Text('${r['address']}, ${r['city'] ?? ''} · ${r['governorate'] ?? ''}', style: const TextStyle(color: cMuted, fontSize: 12.5)),
      if ('${r['admin_note'] ?? ''}'.isNotEmpty)
        Container(
          margin: const EdgeInsets.only(top: 8),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(14)),
          child: Text('LENA : ${r['admin_note']}'),
        ),
      Text(when(r['created_at']), style: const TextStyle(color: cMuted, fontSize: 11.5)),
      if (r['product_id'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: FilledButton.icon(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: '${r['product_id']}'))),
            icon: const Icon(Icons.shopping_bag_outlined),
            label: Text(t('req_see_product')),
          ),
        ),
      if (status == 'open' || status == 'confirmed' || status == 'quoted')
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: cRed),
            onPressed: () async {
              if (await run(context, () => sb.rpc('mk_social_cancel', params: {'p_id': r['id']}), done: t('saved'))) _reload();
            },
            child: Text(t('req_cancel')),
          ),
        ),
    ]);
  }
}

/// Étapes : envoyée → confirmée avec le vendeur → en route → livrée
class ReqSteps extends StatelessWidget {
  final String status;
  const ReqSteps(this.status, {super.key});
  static const _steps = ['open', 'confirmed', 'on_the_way', 'delivered'];
  @override
  Widget build(BuildContext context) {
    final cur = _steps.indexOf(status);
    if (cur < 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(children: [
        for (var i = 0; i < _steps.length; i++) ...[
          Container(
            width: 22, height: 22,
            decoration: BoxDecoration(shape: BoxShape.circle, color: i < cur ? cGreen : i == cur ? cOrange : cLine),
            child: Icon(i < cur ? Icons.check_rounded : Icons.circle, size: i < cur ? 14 : 8, color: Colors.white),
          ),
          if (i < _steps.length - 1) Expanded(child: Container(height: 3, color: i < cur ? cGreen : cLine)),
        ],
      ]),
    );
  }
}

class AdminRequests extends StatefulWidget {
  const AdminRequests({super.key});
  @override
  State<AdminRequests> createState() => _AdminRequestsState();
}

class _AdminRequestsState extends State<AdminRequests> {
  String _status = 'open';
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_admin_requests', params: {'p_status': _status}).then(asList);
  void _reload() => setState(() => _f = _load());

  Future<void> _found(Map<String, dynamic> r) async {
    final q = await askText(context, t('req_find_product'), label: t('m_product_name'), initial: '${r['title'] ?? ''}');
    if (q == null || !mounted) return;
    final res = asList(await sb.rpc('mk_search', params: {'p_q': q}));
    if (!mounted) return;
    if (res.isEmpty) return toast(context, t('no_match'), error: true);
    final pick = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      builder: (c) => ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
        for (final p in res.take(20))
          ListTile(
            leading: NetImage(p['image'] as String?, width: 44, height: 44),
            title: Text('${p['name']}'),
            subtitle: Text('${p['merchant']} · ${money(p['price'])}'),
            onTap: () => Navigator.pop(c, p),
          ),
      ]),
    );
    if (pick == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_request_decide', params: {
          'p_id': r['id'], 'p_status': 'found', 'p_product': pick['id'], 'p_note': '${t('req_found_at')} ${pick['merchant']}'}), done: t('saved'))) {
      _reload();
    }
  }

  Future<void> _setStatus(Map<String, dynamic> r, String status) async {
    num? total;
    String? note;
    if (status == 'confirmed') {
      final est = ((r['price'] as num? ?? 0) * (r['qty'] as num? ?? 1)) + (r['delivery_fee'] as num? ?? 0);
      final v = await askText(context, t('req_confirm_title'), label: t('req_total_final'), initial: est > 0 ? '$est' : null);
      if (v == null) return;
      total = num.tryParse(v.replaceAll(',', '.'));
      note = t('req_confirm_note');
    }
    if (!mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_request_status', params: {'p_id': r['id'], 'p_status': status, 'p_total': total, 'p_note': note}),
        done: t('saved'))) {
      _reload();
    }
  }

  Future<void> _closeWithReason(Map<String, dynamic> r) async {
    final note = await askText(context, t('req_close'), label: t('reason'));
    if (note == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_request_status', params: {'p_id': r['id'], 'p_status': 'closed', 'p_total': null, 'p_note': note}),
        done: t('saved'))) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return ListView(padding: const EdgeInsets.all(16), children: [
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final st in const ['open', 'confirmed', 'on_the_way', 'delivered', 'found', 'closed', 'cancelled'])
                ChoiceChip(label: Text(t('req_s_$st')), selected: _status == st, onSelected: (_) => setState(() { _status = st; _f = _load(); })),
            ]),
            const SizedBox(height: 12),
            if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
            if (s.connectionState == ConnectionState.done && l.isEmpty) EmptyState(t('req_none'), icon: Icons.manage_search_rounded),
            for (final r in l)
              Box(children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if ('${r['image'] ?? ''}'.isNotEmpty) ...[NetImage('${r['image']}', width: 60, height: 60), const SizedBox(width: 10)],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r['title'] ?? t('req_no_title')}', style: const TextStyle(fontWeight: FontWeight.w900)),
                      Text('${r['network'] ?? ''} · ${r['shop_name'] ?? '—'}', style: const TextStyle(color: cOrange, fontWeight: FontWeight.w700)),
                      Text([if ('${r['options'] ?? ''}'.isNotEmpty) '${r['options']}', '× ${r['qty'] ?? 1}', if (r['price'] != null) money(r['price'])].join(' · ')),
                    ]),
                  ),
                ]),
                const SizedBox(height: 6),
                Text('${r['customer_name'] ?? r['client'] ?? ''} · ${r['phone'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${r['address'] ?? ''}, ${r['city'] ?? ''} · ${r['governorate'] ?? ''}', style: const TextStyle(color: cMuted, fontSize: 12.5)),
                if ('${r['note'] ?? ''}'.isNotEmpty) Text('« ${r['note']} »'),
                if (r['final_total'] != null)
                  Text('${t('req_total_final')} : ${money(r['final_total'])}', style: const TextStyle(fontWeight: FontWeight.w900, color: cGreen)),
                Text(when(r['created_at']), style: const TextStyle(color: cMuted, fontSize: 11.5)),
                Wrap(spacing: 6, children: [
                  if ('${r['link'] ?? ''}'.isNotEmpty)
                    TextButton.icon(onPressed: () => openUrl('${r['link']}'), icon: const Icon(Icons.open_in_new_rounded, size: 18), label: Text(t('req_open_post'))),
                  if ('${r['phone'] ?? ''}'.isNotEmpty)
                    TextButton.icon(onPressed: () => openWhatsApp('${r['phone']}'), icon: const Icon(Icons.chat_rounded, size: 18, color: cGreen), label: const Text('WhatsApp')),
                ]),
                if (r['status'] == 'open')
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    FilledButton.icon(onPressed: () => _setStatus(r, 'confirmed'), icon: const Icon(Icons.handshake_outlined), label: Text(t('req_do_confirm'))),
                    OutlinedButton.icon(onPressed: () => _found(r), icon: const Icon(Icons.storefront_rounded), label: Text(t('req_mark_found'))),
                    TextButton(onPressed: () => _closeWithReason(r), child: Text(t('req_close'))),
                  ])
                else if (r['status'] == 'confirmed')
                  Wrap(spacing: 8, children: [
                    FilledButton.icon(onPressed: () => _setStatus(r, 'on_the_way'), icon: const Icon(Icons.local_shipping_rounded), label: Text(t('req_do_ship'))),
                    TextButton(onPressed: () => _closeWithReason(r), child: Text(t('req_close'))),
                  ])
                else if (r['status'] == 'on_the_way')
                  FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: cGreen), onPressed: () => _setStatus(r, 'delivered'),
                      icon: const Icon(Icons.check_circle_rounded), label: Text(t('req_do_delivered')))
                else if (r['product'] != null)
                  Text('→ ${r['product']}', style: const TextStyle(color: cGreen, fontWeight: FontWeight.w800)),
              ]),
          ]);
        },
      );
}

// ================================================================ 5. Suivi : carte du livreur bien visible
class TrackingCard extends StatelessWidget {
  final Map<String, dynamic> order;
  const TrackingCard(this.order, {super.key});
  @override
  Widget build(BuildContext context) {
    final status = '${order['status']}';
    final d = asMap(order['driver']), c = asMap(order['company']);
    if (!const ['assigned_company', 'assigned_driver', 'picked_up', 'in_transit', 'out_for_delivery'].contains(status)) return const SizedBox.shrink();
    final phone = '${d['phone'] ?? c['phone'] ?? ''}';
    final who = d.isNotEmpty ? '${d['name']}' : '${c['name'] ?? ''}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF1B3F72), cNavy], begin: Alignment.topLeft, end: Alignment.bottomRight),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Row(children: [
        Container(
          width: 48, height: 48,
          decoration: const BoxDecoration(color: cOrange, shape: BoxShape.circle),
          child: Icon(status == 'out_for_delivery' ? Icons.delivery_dining_rounded : Icons.local_shipping_rounded, color: Colors.white),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('track_$status'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
            if (who.isNotEmpty) Text(who, style: const TextStyle(color: Color(0xFFC9D7EC))),
          ]),
        ),
        if (phone.isNotEmpty) ...[
          IconButton.filled(style: IconButton.styleFrom(backgroundColor: Colors.white), onPressed: () => callPhone(phone),
              icon: const Icon(Icons.call_rounded, color: cNavy)),
          const SizedBox(width: 6),
          IconButton.filled(style: IconButton.styleFrom(backgroundColor: cGreen), onPressed: () => openWhatsApp(phone, tf('wa_hello_order', {'n': order['number']})),
              icon: const Icon(Icons.chat_rounded, color: Colors.white)),
        ],
      ]),
    );
  }
}

// ================================================================ 2. Panier : commander toutes les boutiques en une fois
class MultiCheckoutScreen extends StatefulWidget {
  const MultiCheckoutScreen({super.key});
  @override
  State<MultiCheckoutScreen> createState() => _MultiCheckoutScreenState();
}

class _MultiCheckoutScreenState extends State<MultiCheckoutScreen> {
  String? _address;
  bool _accept = false, _busy = false;
  final _seed = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';
  final Map<String, Future<dynamic>> _fees = {};
  Future<dynamic> _fee(String m, String? gov) => _fees.putIfAbsent('$m|$gov', () => sb.rpc('mk_delivery_fee', params: {'p_merchant': m, 'p_governorate': gov}));

  Map<String, List<CartLine>> get _groups {
    final g = <String, List<CartLine>>{};
    for (final l in AppState.i.cart) {
      g.putIfAbsent(l.merchantId, () => []).add(l);
    }
    return g;
  }

  Future<void> _place() async {
    final st = AppState.i;
    if (!st.phoneOk) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const PhoneVerifyScreen()));
      return;
    }
    final addrs = asList(st.me['addresses']);
    final addr = _address ?? addrs.where((a) => a['is_default'] == true).firstOrNull?['id'] ?? addrs.firstOrNull?['id'];
    if (addr == null) return toast(context, t('need_address'), error: true);
    if (!_accept) return toast(context, t('need_accept'), error: true);
    setState(() => _busy = true);
    final done = <String>[];
    String? err;
    for (final e in _groups.entries) {
      try {
        final r = asMap(await sb.rpc('mk_place_order', params: {
          'p_merchant': e.key,
          'p_items': [for (final l in e.value) {'product_id': l.productId, 'qty': l.qty, 'variant': l.variant}],
          'p_address_id': addr,
          'p_payment': 'cod',
          'p_client_key': '$_seed-${e.key}',
        }));
        done.add('${r['id']}');
        st.clearMerchant(e.key);
      } catch (x) {
        err = '${e.value.first.merchant} : ${errText(x)}';
      }
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) toast(context, err, error: true);
    if (done.isNotEmpty) {
      toast(context, tf('multi_sent', {'n': done.length}));
      if (AppState.i.cart.isEmpty) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (context, _) {
          final st = AppState.i;
          final addrs = asList(st.me['addresses']);
          final sel = _address ?? '${addrs.where((a) => a['is_default'] == true).firstOrNull?['id'] ?? addrs.firstOrNull?['id'] ?? ''}';
          final selAddr = addrs.where((a) => '${a['id']}' == sel).firstOrNull;
          final gov = selAddr?['governorate'] as String?;
          final groups = _groups;
          return Scaffold(
            appBar: AppBar(title: Text(t('multi_title'))),
            body: ListView(padding: const EdgeInsets.all(16), children: [
              Box(color: cSoft, children: [Text(tf('multi_sub', {'n': groups.length}))]),
              Box(children: [
                Text(t('delivery_address'), style: const TextStyle(fontWeight: FontWeight.w900)),
                if (addrs.isEmpty) Text(t('need_address'), style: const TextStyle(color: cRed)),
                for (final a in addrs)
                  RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    value: '${a['id']}',
                    groupValue: sel,
                    onChanged: (v) => setState(() => _address = v),
                    title: Text('${a['address']}'),
                    subtitle: Text('${a['city'] ?? ''} · ${a['governorate'] ?? ''}'),
                  ),
              ]),
              FutureBuilder(
                future: Future.wait([for (final m in groups.keys) _fee(m, gov)]),
                builder: (_, f) {
                  final fees = f.data ?? const [];
                  num grand = 0;
                  final rows = <Widget>[];
                  var i = 0;
                  for (final e in groups.entries) {
                    final sub = e.value.fold<num>(0, (a, l) => a + l.price * l.qty);
                    final fee = (i < fees.length ? fees[i] as num? : null) ?? 7;
                    grand += sub + fee;
                    rows.add(Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(children: [
                        const Icon(Icons.storefront_rounded, color: cBlue),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(e.value.first.merchant, style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('${tProducts(e.value.fold<int>(0, (a, l) => a + l.qty))} · ${t('delivery_fee')} ${money(fee)}',
                                style: const TextStyle(color: cMuted, fontSize: 12.5)),
                          ]),
                        ),
                        Text(money(sub + fee), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                    ));
                    i++;
                  }
                  return Box(children: [
                    ...rows,
                    const Divider(),
                    Row(children: [
                      Text(t('total'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                      const Spacer(),
                      Text(money(grand), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: cBlue)),
                    ]),
                    Text(t('multi_pay_each'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
                  ]);
                },
              ),
              CheckboxListTile(
                value: _accept,
                onChanged: (v) => setState(() => _accept = v == true),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(t('accept_conditions')),
              ),
              MainButton(tf('multi_button', {'n': groups.length}), busy: _busy, color: cOrange, onPressed: groups.isEmpty ? null : _place),
            ]),
          );
        },
      );
}

// ================================================================ 8. Couleur détectée sur la photo
const _named = <String, int>{
  'Noir': 0xFF111111, 'Blanc': 0xFFF5F5F5, 'Gris': 0xFF8E8E8E, 'Beige': 0xFFD8C3A0, 'Marron': 0xFF7A4B2A,
  'Rouge': 0xFFD32F2F, 'Rose': 0xFFEC6FA4, 'Orange': 0xFFF2811D, 'Jaune': 0xFFF4D03F, 'Vert': 0xFF2E9E50,
  'Bleu': 0xFF1E5BD8, 'Bleu marine': 0xFF14284B, 'Violet': 0xFF7E3FB8, 'Bordeaux': 0xFF6D1A2A, 'Doré': 0xFFC9A227,
};

/// Couleurs dominantes du centre de la photo (le produit), sans service payant
Future<List<String>> guessColors(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 48);
    final img = (await codec.getNextFrame()).image;
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return [];
    final w = img.width, h = img.height;
    final votes = <String, int>{};
    for (var y = h ~/ 5; y < h - h ~/ 5; y++) {
      for (var x = w ~/ 5; x < w - w ~/ 5; x++) {
        final i = (y * w + x) * 4;
        final r = data.getUint8(i), g = data.getUint8(i + 1), b = data.getUint8(i + 2);
        String best = 'Noir';
        var bd = 1 << 30;
        _named.forEach((k, v) {
          final dr = r - ((v >> 16) & 255), dg = g - ((v >> 8) & 255), db = b - (v & 255);
          final dist = dr * dr * 3 + dg * dg * 4 + db * db * 2;
          if (dist < bd) { bd = dist; best = k; }
        });
        votes[best] = (votes[best] ?? 0) + 1;
      }
    }
    final total = votes.values.fold<int>(0, (a, b) => a + b);
    final sorted = votes.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return [for (final e in sorted.take(2)) if (e.value > total * .18) e.key];
  } catch (_) {
    return [];
  }
}

/// Modifier prix et stock depuis la liste
Future<bool> quickEditProduct(BuildContext context, Map<String, dynamic> p) async {
  final price = TextEditingController(text: '${p['price'] ?? ''}');
  final stock = TextEditingController(text: '${p['stock'] ?? 0}');
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text('${p['name']}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: price, autofocus: true, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('m_price'), suffixText: 'DT')),
        const SizedBox(height: 10),
        TextField(controller: stock, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('m_stock'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('save'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  return run(context, () => sb.rpc('mk_product_quick', params: {
        'p_id': p['id'], 'p_price': num.tryParse(price.text.replaceAll(',', '.')), 'p_stock': int.tryParse(stock.text.trim())}), done: t('saved'));
}

// ================================================================ 9. Stats commerçant par semaine
class MerchantWeekly extends StatelessWidget {
  const MerchantWeekly({super.key});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_merchant_weekly',
        load: () => sb.rpc('mk_merchant_weekly').then(asMap),        builder: (_, s) {
          final d = s.data ?? {};
          final weeks = asList(d['weeks']);
          if (weeks.isEmpty) return const SizedBox.shrink();
          final maxV = weeks.fold<num>(1, (a, w) => max(a, (w['views'] as num? ?? 0) + (w['orders'] as num? ?? 0) * 5));
          final top = asList(d['top_viewed']);
          return Box(children: [
            Text(t('wk_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            SizedBox(
              height: 120,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final w in weeks)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Text('${w['orders']}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: cOrange)),
                        Container(height: 90 * ((w['orders'] as num? ?? 0) * 5 / maxV).clamp(0, 1).toDouble() + 2,
                            decoration: BoxDecoration(color: cOrange, borderRadius: BorderRadius.circular(4))),
                        const SizedBox(height: 2),
                        Container(height: 90 * ((w['views'] as num? ?? 0) / maxV).clamp(0, 1).toDouble() + 2,
                            decoration: BoxDecoration(color: cBlue.withValues(alpha: .5), borderRadius: BorderRadius.circular(4))),
                      ]),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Container(width: 10, height: 10, color: cOrange), Text(' ${t('wk_orders')}   ', style: const TextStyle(fontSize: 12)),
              Container(width: 10, height: 10, color: cBlue.withValues(alpha: .5)), Text(' ${t('wk_views')}', style: const TextStyle(fontSize: 12)),
            ]),
            const Divider(height: 22),
            Table(
              columnWidths: const {0: FlexColumnWidth(1.4)},
              children: [
                TableRow(children: [
                  for (final h in [t('wk_week'), t('wk_views'), t('wk_orders'), t('wk_delivered'), t('wk_refused'), t('wk_sales')])
                    Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(h, style: const TextStyle(fontSize: 11, color: cMuted, fontWeight: FontWeight.w700))),
                ]),
                for (final w in weeks.reversed.take(4))
                  TableRow(children: [
                    Text('${w['week']}'.substring(5), style: const TextStyle(fontSize: 12)),
                    Text('${w['views']}', style: const TextStyle(fontSize: 12)),
                    Text('${w['orders']}', style: const TextStyle(fontSize: 12)),
                    Text('${w['delivered']}', style: const TextStyle(fontSize: 12, color: cGreen)),
                    Text('${w['refused']}', style: const TextStyle(fontSize: 12, color: cRed)),
                    Text(money(w['sales']), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  ]),
              ],
            ),
            if (top.isNotEmpty) ...[
              const Divider(height: 22),
              Text(t('wk_top_viewed'), style: const TextStyle(fontWeight: FontWeight.w800)),
              for (final p in top)
                ListTile(
                  dense: true, contentPadding: EdgeInsets.zero,
                  leading: NetImage(p['image'] as String?, width: 36, height: 36),
                  title: Text('${p['name']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Text(tf('wk_views_sold', {'v': p['views'], 's': p['sold']}), style: const TextStyle(fontSize: 12, color: cMuted)),
                ),
            ],
          ]);
        },
      );
}

// ================================================================ 12. Caisse du jour
class CompanyCash extends StatefulWidget {
  const CompanyCash({super.key});
  @override
  State<CompanyCash> createState() => _CompanyCashState();
}

class _CompanyCashState extends State<CompanyCash> {
  DateTime _day = DateTime.now();
  late Future<List<Map<String, dynamic>>> _f = _load();
  String get _d => _day.toIso8601String().substring(0, 10);
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_company_cash', params: {'p_day': _d}).then(asList);

  final _pending = GlobalKey<CompanyCashPendingState>();

  Future<void> _confirm(Map<String, dynamic> r) async {
    final day = '${r['day'] ?? _d}';
    final c = TextEditingController(text: '${r['expected'] ?? r['handed'] ?? 0}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${r['name']}'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tf('cash_expected', {'m': money(r['expected']), 'n': r['parcels']})),
          const SizedBox(height: 10),
          TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('cash_received'), suffixText: 'DT')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('cash_confirm'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_company_cash_confirm', params: {
          'p_driver': r['driver_id'], 'p_day': day, 'p_amount': num.tryParse(c.text.replaceAll(',', '.'))}), done: t('saved'))) {
      setState(() => _f = _load());
      _pending.currentState?.reload();
      if (mounted) await cashReceiptPdf(context, '${r['driver_id']}', day);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          final exp = l.fold<num>(0, (a, r) => a + (r['expected'] as num? ?? 0));
          final got = l.fold<num>(0, (a, r) => a + (r['handed'] as num? ?? 0));
          return ListView(padding: const EdgeInsets.all(16), children: [
            Row(children: [
              Expanded(child: Text(t('cash_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
              TextButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(context: context, initialDate: _day, firstDate: DateTime(2025), lastDate: DateTime.now());
                  if (d != null) setState(() { _day = d; _f = _load(); });
                },
                icon: const Icon(Icons.calendar_today_rounded, size: 18),
                label: Text(_d),
              ),
            ]),
            const CompanyLenaShare(),
            CompanyCashPending(key: _pending, onConfirm: _confirm),
            KpiGrid([Kpi(money(exp), t('cash_k_expected'), color: cOrange), Kpi(money(got), t('cash_k_received'), color: cGreen)]),
            if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
            if (s.connectionState == ConnectionState.done && l.isEmpty) EmptyState(t('cash_none'), icon: Icons.payments_outlined),
            for (final r in l)
              Box(children: [
                Row(children: [
                  const Icon(Icons.two_wheeler_rounded, color: cBlue),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w900))),
                  if (r['confirmed_at'] != null)
                    Pill(((r['handed'] as num? ?? 0) - (r['expected'] as num? ?? 0)).abs() < .01 ? t('cash_ok') : t('cash_gap'),
                        fg: ((r['handed'] as num? ?? 0) - (r['expected'] as num? ?? 0)).abs() < .01 ? cGreen : cRed),
                ]),
                Text(tf('cash_expected', {'m': money(r['expected']), 'n': r['parcels']}), style: const TextStyle(color: cMuted)),
                if (r['handed'] != null) Text('${t('cash_received')} : ${money(r['handed'])}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 6, children: [
                  FilledButton.tonalIcon(onPressed: () => _confirm(r), icon: const Icon(Icons.payments_rounded), label: Text(t('cash_confirm'))),
                  if (r['receipt_no'] != null)
                    OutlinedButton.icon(
                      onPressed: () => cashReceiptPdf(context, '${r['driver_id']}', _d),
                      icon: const Icon(Icons.receipt_long_rounded),
                      label: Text('${t('rc_title')} N° ${r['receipt_no']}'),
                    ),
                ]),
              ]),
          ]);
        },
      );
}

class DriverCashCard extends StatelessWidget {
  const DriverCashCard({super.key});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_driver_cash_today',
        load: () => sb.rpc('mk_driver_cash_today').then(asMap),        builder: (_, s) {
          final d = s.data ?? {};
          if (d.isEmpty || (d['parcels'] as num? ?? 0) == 0) return const SizedBox.shrink();
          final handed = d['handed'] as num?;
          return Box(color: const Color(0xFFFFF3EC), children: [
            Row(children: [
              const Icon(Icons.payments_rounded, color: cOrange),
              const SizedBox(width: 8),
              Expanded(child: Text(tf('cash_driver_today', {'m': money(d['expected']), 'n': d['parcels']}), style: const TextStyle(fontWeight: FontWeight.w800))),
            ]),
            const SizedBox(height: 4),
            Text(handed == null ? t('cash_driver_hand') : tf('cash_driver_done', {'m': money(handed)}),
                style: TextStyle(color: handed == null ? cMuted : cGreen, fontWeight: FontWeight.w700)),
          ]);
        },
      );
}

// ================================================================ 13. Tableau de bord admin
class AdminInsights extends StatelessWidget {
  const AdminInsights({super.key});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_admin_insights',
        load: () => sb.rpc('mk_admin_insights').then(asMap),        builder: (_, s) {
          final d = s.data ?? {};
          if (d.isEmpty) return const SizedBox.shrink();
          final days = asList(d['days']);
          final maxS = days.fold<num>(1, (a, x) => max(a, x['sales'] as num? ?? 0));
          final refused = asList(d['most_refused']);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            KpiGrid([
              Kpi(money(d['commission_30d']), t('ai_commission30'), color: cOrange),
              Kpi(money(d['commission_all']), t('ai_commission_all'), color: cBlue),
              Kpi('${d['waiting_assignment']}', t('ai_waiting'), color: cOrange),
              Kpi('${d['disputes_open']}', t('ai_disputes'), color: cRed),
              Kpi('${d['requests_open']}', t('ai_requests'), color: cBlue),
            ]),
            Box(children: [
              Text(t('ai_sales14'), style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 10),
              SizedBox(
                height: 110,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final x in days)
                    Expanded(
                      child: Tooltip(
                        message: '${x['day']} · ${x['orders']} · ${money(x['sales'])}',
                        child: Container(
                          margin: const EdgeInsets.symmetric(horizontal: 2),
                          height: 100 * ((x['sales'] as num? ?? 0) / maxS).clamp(0, 1).toDouble() + 3,
                          decoration: BoxDecoration(color: cOrange, borderRadius: BorderRadius.circular(4)),
                        ),
                      ),
                    ),
                ]),
              ),
            ]),
            if (refused.isNotEmpty)
              Box(children: [
                Text(t('ai_most_refused'), style: const TextStyle(fontWeight: FontWeight.w900)),
                for (final m in refused)
                  ListTile(
                    dense: true, contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.storefront_rounded, color: cRed),
                    title: Text('${m['name']}'),
                    trailing: Text('${m['refused']} / ${m['total']}', style: const TextStyle(fontWeight: FontWeight.w800, color: cRed)),
                  ),
              ]),
            ExportButton(all: true),
          ]);
        },
      );
}

// ================================================================ 14. Export Excel (CSV)
class ExportButton extends StatelessWidget {
  final bool all;
  const ExportButton({super.key, this.all = false});

  Future<void> _export(BuildContext context) async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2025),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(start: DateTime.now().subtract(const Duration(days: 30)), end: DateTime.now()),
    );
    if (range == null || !context.mounted) return;
    try {
      final rows = asList(await sb.rpc('mk_export_orders', params: {
        'p_from': range.start.toIso8601String().substring(0, 10), 'p_to': range.end.toIso8601String().substring(0, 10), 'p_all': all}));
      if (rows.isEmpty) {
        if (context.mounted) toast(context, t('export_empty'), error: true);
        return;
      }
      String cell(Object? v) {
        final s = '${v ?? ''}';
        return s.contains(RegExp(r'[;"\n]')) ? '"${s.replaceAll('"', '""')}"' : s;
      }
      final keys = rows.first.keys.toList();
      final csv = StringBuffer()..writeln(keys.join(';'));
      for (final r in rows) {
        csv.writeln([for (final k in keys) cell(r[k] is num ? '${r[k]}'.replaceAll('.', ',') : r[k])].join(';'));
      }
      final bytes = Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(csv.toString())]);
      final name = 'lena-commandes-${range.start.toIso8601String().substring(0, 10)}_${range.end.toIso8601String().substring(0, 10)}.csv';
      await FilePicker.platform.saveFile(fileName: name, bytes: bytes, type: FileType.custom, allowedExtensions: ['csv']);
      if (context.mounted) toast(context, tf('export_done', {'n': rows.length}));
    } catch (e) {
      if (context.mounted) toast(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => _export(context),
          icon: const Icon(Icons.table_view_rounded),
          label: Text(t('export_excel')),
        ),
      );
}

// ================================================================ 11. Boutons rapides du livreur
class DriverQuickActions extends StatelessWidget {
  final Map<String, dynamic> task;
  final VoidCallback onDone;
  const DriverQuickActions(this.task, {super.key, required this.onDone});

  Future<void> _absent(BuildContext context) async {
    toast(context, t('proof_needed'));
    final proof = await pickAndUpload(context, bucket: 'mk-private');
    if (proof == null || !context.mounted) return;
    if (await run(context, () => sb.rpc('mk_driver_step', params: {'p_id': task['id'], 'p_step': 'failed', 'p_reason': 'absent', 'p_proof': proof}),
        done: t('saved'))) {
      onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = '${task['phone'] ?? ''}';
    if (phone.isEmpty) return const SizedBox.shrink();
    // Carte en pleine largeur, puis appel / WhatsApp / absent sur une ligne (libellés sur une seule ligne)
    Widget lbl(String x) => FittedBox(fit: BoxFit.scaleDown, child: Text(x, maxLines: 1));
    final pad = OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 6));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      FilledButton.icon(
        onPressed: () => openDriverRoute(context, task),
        icon: const Icon(Icons.map_rounded, size: 18),
        label: Text(t('rt_map')),
      ),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(child: OutlinedButton.icon(style: pad, onPressed: () => callPhone(phone), icon: const Icon(Icons.call_rounded, size: 18), label: lbl(t('call')))),
        const SizedBox(width: 6),
        Expanded(
          child: OutlinedButton.icon(
            style: pad.copyWith(foregroundColor: const WidgetStatePropertyAll(cGreen)),
            onPressed: () => openWhatsApp(phone, tf('wa_driver_hello', {'n': task['number'], 'm': task['merchant']})),
            icon: const Icon(Icons.chat_rounded, size: 18),
            label: lbl('WhatsApp'),
          ),
        ),
        if (const ['in_transit', 'out_for_delivery'].contains('${task['status']}')) ...[
          const SizedBox(width: 6),
          Expanded(
            child: OutlinedButton.icon(
              style: pad.copyWith(foregroundColor: const WidgetStatePropertyAll(cRed)),
              onPressed: () => _absent(context),
              icon: const Icon(Icons.person_off_outlined, size: 18),
              label: lbl(t('d_r_absent')),
            ),
          ),
        ],
      ]),
    ]);
  }
}

// ================================================================ Comptes démo (admin) : l'admin choisit les mots de passe
class DemoAccounts extends StatelessWidget {
  const DemoAccounts({super.key});

  Future<void> _set(BuildContext context, String role) async {
    final pw = TextEditingController();
    var show = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text('test.$role@lena.tn'),
          content: TextField(
            controller: pw,
            autofocus: true,
            obscureText: !show,
            decoration: InputDecoration(
              labelText: t('demo_pw'),
              helperText: t('c_owner_password_hint'),
              helperMaxLines: 2,
              suffixIcon: IconButton(tooltip: t('tt_show_pw'), onPressed: () => set(() => show = !show), icon: Icon(show ? Icons.visibility_off_outlined : Icons.visibility_outlined)),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('save'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    await run(context, () async {
      final r = await sb.functions.invoke('mk-admin-user', body: {'action': 'demo_password', 'role': role, 'password': pw.text});
      final m = asMap(r.data);
      if (m['error'] != null) throw Exception('${m['error']}');
    }, done: tf('demo_ready', {'e': 'test.$role@lena.tn'}));
  }

  @override
  Widget build(BuildContext context) => Box(children: [
        Row(children: [
          const Icon(Icons.science_outlined, color: cOrange),
          const SizedBox(width: 8),
          Expanded(child: Text(t('demo_title'), style: const TextStyle(fontWeight: FontWeight.w900))),
        ]),
        const SizedBox(height: 4),
        Text(t('demo_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
        for (final (role, icon) in const [
          ('client', Icons.person_outline_rounded),
          ('merchant', Icons.storefront_outlined),
          ('company', Icons.local_shipping_outlined),
          ('driver', Icons.two_wheeler_rounded),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(icon, color: cBlue),
            title: Text(t('demo_$role'), style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: SelectableText('test.$role@lena.tn'),
            trailing: TextButton(onPressed: () => _set(context, role), child: Text(t('demo_set'))),
          ),
      ]);
}

// ================================================================ Rôles : on démarre dans son espace, on passe en client d'un geste
class RoleState extends ChangeNotifier {
  static final i = RoleState();
  static const _k = 'lena_role_v1';
  String? _chosen;
  bool _loaded = false;

  Future<void> load() async {
    try {
      _chosen = (await SharedPreferences.getInstance()).getString(_k);
    } catch (e, st) { logError(e, 'grow', st); }
    _loaded = true;
  }

  /// Admin ou staff LENA : seuls comptes qui peuvent changer d'espace (pour tester).
  bool get isAdmin {
    final me = AppState.i.me;
    return AppState.i.signedIn && (me['admin'] == true || (me['staff'] as List? ?? const []).isNotEmpty || me['admin_needs_code'] == true);
  }

  /// Rôles du compte. Un compte a un seul rôle : commerçant, société, livreur ou client.
  /// Seul l'admin garde la liste complète (et l'espace client) pour passer d'un espace à l'autre.
  List<String> roles() {
    final st = AppState.i;
    if (!st.signedIn) return const ['client'];
    final me = st.me;
    final pro = [
      if (asMap(me['merchant']).isNotEmpty) 'merchant',
      if (asMap(me['company']).isNotEmpty) 'company',
      if (asMap(me['driver']).isNotEmpty) 'driver',
    ];
    if (isAdmin) return [...pro, 'admin', 'client'];
    return pro.isEmpty ? const ['client'] : [pro.first];
  }

  /// Espace affiché : celui du compte ; l'admin garde son dernier choix.
  String get current {
    final r = roles();
    if (isAdmin && _chosen != null && r.contains(_chosen)) return _chosen!;
    return r.first;
  }

  Future<void> set(String role) async {
    _chosen = role;
    notifyListeners();
    try {
      await (await SharedPreferences.getInstance()).setString(_k, role);
    } catch (e, st) { logError(e, 'grow', st); }
  }

  bool get loaded => _loaded;
}

(IconData, String) roleLook(String r) => switch (r) {
      'merchant' => (Icons.storefront_rounded, t('role_merchant')),
      'company' => (Icons.local_shipping_rounded, t('role_company')),
      'driver' => (Icons.two_wheeler_rounded, t('role_driver')),
      'admin' => (Icons.admin_panel_settings_rounded, t('role_admin')),
      _ => (Icons.shopping_bag_rounded, t('role_client')),
    };

/// Bouton « changer de rôle » : visible seulement si le compte a plusieurs rôles
class RoleSwitcher extends StatelessWidget {
  final bool light;
  const RoleSwitcher({super.key, this.light = false});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppState.i, RoleState.i]),
        builder: (context, _) {
          final roles = RoleState.i.roles();
          if (!RoleState.i.isAdmin || roles.length < 2) return const SizedBox.shrink();
          final cur = RoleState.i.current;
          final (icon, label) = roleLook(cur);
          return PopupMenuButton<String>(
            tooltip: t('role_switch'),
            offset: const Offset(0, 46),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            onSelected: (r) {
              Navigator.of(context).popUntil((route) => route.isFirst);
              RoleState.i.set(r);
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: Text(t('role_switch'), style: const TextStyle(fontWeight: FontWeight.w900))),
              for (final r in roles)
                PopupMenuItem(
                  value: r,
                  child: Row(children: [
                    Icon(roleLook(r).$1, color: r == cur ? cOrange : cNavy),
                    const SizedBox(width: 10),
                    Expanded(child: Text(roleLook(r).$2, style: TextStyle(fontWeight: r == cur ? FontWeight.w900 : FontWeight.w600))),
                    if (r == cur) const Icon(Icons.check_rounded, color: cOrange, size: 18),
                  ]),
                ),
            ],
            child: Container(
              margin: const EdgeInsetsDirectional.only(end: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: light ? Colors.white.withValues(alpha: .18) : cSoft,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: light ? Colors.white.withValues(alpha: .35) : cOrange.withValues(alpha: .35)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 16, color: light ? Colors.white : cOrange),
                const SizedBox(width: 5),
                Text(label, style: TextStyle(color: light ? Colors.white : cNavy, fontWeight: FontWeight.w800, fontSize: 12.5)),
                Icon(Icons.expand_more_rounded, size: 18, color: light ? Colors.white : cNavy),
              ]),
            ),
          );
        },
      );
}

// ================================================================ Mises à jour automatiques (version web)
/// L'app vérifie la version publiée : au retour dans l'app elle se recharge toute seule,
/// pendant l'utilisation elle propose « Mettre à jour » (pour ne pas couper un formulaire).
class Updater with WidgetsBindingObserver {
  static final i = Updater();
  static final messenger = GlobalKey<ScaffoldMessengerState>();
  static const build = String.fromEnvironment('BUILD');
  Timer? _timer;
  bool _shown = false;

  void start() {
    if (!kIsWeb || build.isEmpty) return;
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(minutes: 2), (_) => _check(silent: false));
    Future.delayed(const Duration(seconds: 8), () => _check(silent: true));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _check(silent: true);
  }

  Future<String?> _latest() async {
    try {
      final r = await http.get(Uri.base.resolve('${kAppBase}build.json?t=${DateTime.now().millisecondsSinceEpoch}'));
      if (r.statusCode != 200) return null;
      return '${asMap(jsonDecode(r.body))['build'] ?? ''}';
    } catch (_) {
      return null;
    }
  }

  static void reload() => launchUrl(Uri.parse('${Uri.base.origin}$kAppBase'), webOnlyWindowName: '_self');

  Future<void> _check({required bool silent}) async {
    final v = await _latest();
    if (v == null || v.isEmpty || v == build) return;
    if (silent) return reload();
    if (_shown) return;
    _shown = true;
    messenger.currentState?.showMaterialBanner(MaterialBanner(
      backgroundColor: cNavy,
      leading: const Icon(Icons.system_update_rounded, color: cOrange),
      content: Text(t('update_ready'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
      actions: [
        TextButton(onPressed: reload, child: Text(t('update_now'), style: const TextStyle(color: cOrange, fontWeight: FontWeight.w900))),
      ],
    ));
  }
}
