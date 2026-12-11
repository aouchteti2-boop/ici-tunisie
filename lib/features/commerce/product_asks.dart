import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/contact.dart' show callPhone;
import '../../core/l10n.dart';
import '../../core/motion.dart' show tapFeedback;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_picker.dart' show LocationChip;
import '../geo/location_controller.dart';
import '../requests/requests_common.dart' show rpcErrMsg;
import '../search/pro_profile_screen.dart';
import '../../core/glass.dart';

/// « Chkoun 3andou ? » : le client demande un produit, les commerces de sa zone répondent (dispo + prix)
/// pendant 24 heures.

String _dt(num v) => '${v.toStringAsFixed(3)} ${tr('tnd')}';
String _ago(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  final m = DateTime.now().difference(d).inMinutes;
  if (m < 60) return '${m < 1 ? 1 : m} min';
  return '${m ~/ 60} h';
}

// ============================================================ Client
class ProductAskScreen extends StatefulWidget {
  const ProductAskScreen({super.key});
  @override
  State<ProductAskScreen> createState() => _ProductAskScreenState();
}

class _ProductAskScreenState extends State<ProductAskScreen> {
  final _text = TextEditingController();
  List<Map<String, dynamic>>? _asks;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_product_asks') as List;
      if (mounted) setState(() => _asks = r.map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (_) {
      if (mounted) setState(() => _asks = const []);
    }
  }

  Future<void> _ask() async {
    final body = _text.text.trim();
    if (body.length < 3) return;
    final loc = LocationController.i;
    if (loc.governorateId == null) {
      showMsg(context, tr('sos_pick_zone'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await supabase.rpc('create_product_ask', params: {
        'p_body': body,
        'p_governorate': loc.governorateId,
        'p_delegation': loc.delegationId,
      }) as Map);
      if (!mounted) return;
      _text.clear();
      FocusScope.of(context).unfocus();
      showMsg(context, '${tr('pa_sent')} ${r['sent_to']} ${tr('pa_shops')}');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asks = _asks;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('pa_title'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(tr('pa_hint'), style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          const LocationChip(),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _text,
                maxLength: 200,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _ask(),
                decoration: InputDecoration(hintText: tr('pa_example'), counterText: ''),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: _busy ? null : _ask, child: Text(tr('pa_ask'))),
          ]),
          const SizedBox(height: 16),
          if (asks == null)
            const Center(child: CircularProgressIndicator())
          else if (asks.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 30),
              child: EmptyState(icon: Icons.help_outline_rounded, message: tr('pa_none')),
            )
          else
            for (final a in asks) _AskCard(ask: a),
        ]),
      ),
    );
  }
}

class _AskCard extends StatelessWidget {
  final Map<String, dynamic> ask;
  const _AskCard({required this.ask});
  @override
  Widget build(BuildContext context) {
    final replies = ((ask['replies'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final yes = replies.where((r) => r['available'] == true).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('🔎 ${ask['body']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
          Text('${tr('ago_prefix')} ${_ago(ask['created_at'] as String?)} · ${yes.length} ${tr('pa_have_it')}',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 6),
          if (yes.isEmpty) Text(tr('pa_waiting'), style: TextStyle(color: AppColors.textSecondary)),
          for (final r in yes)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Text('✔️', style: TextStyle(fontSize: 20)),
              title: Text('${r['business_name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text([
                if (r['price'] is num) _dt(r['price'] as num),
                if ((r['note'] as String?)?.isNotEmpty == true) '${r['note']}',
              ].join(' · ')),
              trailing: r['phone'] is String
                  ? IconButton(icon: const Icon(Icons.call_rounded), onPressed: () => callPhone(context, r['phone'] as String))
                  : null,
              onTap: () => Navigator.push(
                  context, LenaRoute(builder: (_) => ProProfileScreen(proId: r['commerce_id'] as String))),
            ),
        ]),
      ),
    );
  }
}

/// Bandeau d'accès pour l'accueil client.
class ProductAskEntry extends StatelessWidget {
  const ProductAskEntry({super.key});
  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            tapFeedback();
            Navigator.push(context, LenaRoute(builder: (_) => const ProductAskScreen()));
          },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: AppColors.border)),
            child: Row(children: [
              const Text('🔎', style: TextStyle(fontSize: 28)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('pa_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(tr('pa_entry_sub'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                ]),
              ),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        ),
      );
}

// ============================================================ Commerçant
class ShopProductAsksScreen extends StatefulWidget {
  const ShopProductAsksScreen({super.key});
  @override
  State<ShopProductAsksScreen> createState() => _ShopProductAsksScreenState();
}

class _ShopProductAsksScreenState extends State<ShopProductAsksScreen> {
  List<Map<String, dynamic>>? _asks;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('shop_product_asks') as List;
      if (mounted) setState(() => _asks = r.map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (_) {
      if (mounted) setState(() => _asks = const []);
    }
  }

  Future<void> _reply(Map<String, dynamic> a, bool available) async {
    final price = TextEditingController();
    final note = TextEditingController();
    final ok = available
        ? await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text('✔️ ${a['body']}'),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(
                    controller: price,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: tr('pa_price'))),
                TextField(controller: note, maxLength: 200, decoration: InputDecoration(labelText: tr('pa_note'))),
              ]),
              actions: [
                TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
                FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('send'))),
              ],
            ),
          )
        : true;
    if (ok != true) return;
    try {
      await supabase.rpc('reply_product_ask', params: {
        'p_ask': a['id'],
        'p_available': available,
        'p_price': double.tryParse(price.text.trim().replaceAll(',', '.')),
        'p_note': note.text.trim(),
      });
      if (mounted) showMsg(context, tr(available ? 'pa_replied' : 'pa_replied_no'));
      _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      price.dispose();
      note.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final asks = _asks;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('pa_shop_title'))),
      body: asks == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Text(tr('pa_shop_hint'), style: TextStyle(color: AppColors.textSecondary)),
                const SizedBox(height: 12),
                if (asks.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 30),
                    child: EmptyState(icon: Icons.help_outline_rounded, message: tr('pa_shop_none')),
                  ),
                for (final a in asks)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('🔎 ${a['body']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
                        Text('${tr('ago_prefix')} ${_ago(a['created_at'] as String?)}',
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                        const SizedBox(height: 8),
                        if (a['my_reply'] is Map)
                          Text(
                              (a['my_reply'] as Map)['available'] == true
                                  ? '✔️ ${tr('pa_you_have')}${(a['my_reply'] as Map)['price'] is num ? ' · ${_dt((a['my_reply'] as Map)['price'] as num)}' : ''}'
                                  : '❌ ${tr('pa_you_dont')}',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                        Row(children: [
                          Expanded(
                            child: FilledButton(onPressed: () => _reply(a, true), child: Text(tr('pa_yes'))),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton(onPressed: () => _reply(a, false), child: Text(tr('pa_no'))),
                          ),
                        ]),
                      ]),
                    ),
                  ),
              ]),
            ),
    );
  }
}
