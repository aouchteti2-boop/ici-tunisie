// Espace commerçant : clients (regroupés par téléphone) et statistiques par produit. Mode Pro.
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';
import 'orders.dart' show OrderScreen;
import 'grow.dart' show openWhatsApp;

class MerchantCustomersScreen extends StatefulWidget {
  const MerchantCustomersScreen({super.key});
  @override
  State<MerchantCustomersScreen> createState() => _MerchantCustomersScreenState();
}

class _MerchantCustomersScreenState extends State<MerchantCustomersScreen> {
  final _q = TextEditingController();
  String _sort = 'recent';
  final _items = <Map<String, dynamic>>[];
  int _total = 0;
  bool _loading = true, _end = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) _items.clear();
    setState(() { _loading = true; _error = null; });
    try {
      final d = asMap(await sb.rpc('mk_merchant_customers', params: {'p_q': _q.text.trim(), 'p_sort': _sort, 'p_limit': 50, 'p_offset': _items.length}));
      final l = asList(d['items']);
      setState(() { _items.addAll(l); _total = (d['total'] as num?)?.toInt() ?? 0; _end = l.length < 50; });
    } catch (e) {
      setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tf('cu_title', {'n': _total}))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _load(reset: true),
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('cu_search')),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final (k, l) in [('recent', t('cu_s_recent')), ('spent', t('cu_s_spent')), ('orders', t('cu_s_orders'))])
              ChoiceChip(label: Text(l), selected: _sort == k, onSelected: (_) { _sort = k; _load(reset: true); }),
          ]),
          const SizedBox(height: 8),
          if (_error != null) EmptyState(_error!),
          if (!_loading && _items.isEmpty && _error == null) EmptyState(t('cu_empty'), icon: Icons.people_outline),
          for (final c in _items)
            Box(padding: const EdgeInsets.all(12), children: [
              Row(children: [
                CircleAvatar(backgroundColor: cSoft, child: Text('${c['name'] ?? '?'}'.trim().isEmpty ? '?' : '${c['name']}'.trim()[0].toUpperCase())),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${c['name'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('${c['phone'] ?? ''}${c['governorate'] != null ? ' · ${c['governorate']}' : ''}', style: const TextStyle(color: cMuted, fontSize: 13)),
                  ]),
                ),
                if ((c['refusals_all_shops'] as num? ?? 0) > 0)
                  Pill(tf('cu_refusals', {'n': c['refusals_all_shops']}), fg: cRed)
                else if ((c['delivered'] as num? ?? 0) > 0)
                  Pill(t('cu_reliable'), fg: cGreen),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                Pill(tf('cu_orders', {'n': c['orders']})),
                Pill(tf('cu_delivered', {'n': c['delivered']}), fg: cGreen),
                if ((c['refused'] as num? ?? 0) > 0) Pill(tf('cu_refused', {'n': c['refused']}), fg: cRed),
                Pill(money(c['spent']), fg: cBlue),
              ]),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: Text(tf('cu_last', {'d': '${c['last_order']}'.substring(0, 10)}), style: const TextStyle(color: cMuted, fontSize: 12))),
                if ('${c['phone'] ?? ''}'.isNotEmpty)
                  IconButton(tooltip: t('call'), icon: const Icon(Icons.call_rounded, color: cBlue), onPressed: () => callPhone('${c['phone']}')),
                if ('${c['phone'] ?? ''}'.isNotEmpty)
                  IconButton(tooltip: 'WhatsApp', icon: const Icon(Icons.chat_rounded, color: cGreen), onPressed: () => openWhatsApp('${c['phone']}', '')),
                TextButton(
                  onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${c['last_order_id']}'))),
                  child: Text(t('cu_last_order')),
                ),
              ]),
            ]),
          if (_loading) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
          if (!_loading && !_end && _items.isNotEmpty) Center(child: OutlinedButton(onPressed: _load, child: Text(t('al_more')))),
        ]),
      );
}

class MerchantProductStatsScreen extends StatefulWidget {
  const MerchantProductStatsScreen({super.key});
  @override
  State<MerchantProductStatsScreen> createState() => _MerchantProductStatsScreenState();
}

class _MerchantProductStatsScreenState extends State<MerchantProductStatsScreen> {
  int _days = 30;
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() => sb.rpc('mk_merchant_product_stats', params: {'p_days': _days}).then(asMap);

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('pst_title'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return EmptyState(errText(s.error!));
            final items = asList(s.data?['items']);
            num sum(String k) => items.fold<num>(0, (a, p) => a + (p[k] as num? ?? 0));
            return ListView(padding: const EdgeInsets.all(16), children: [
              Wrap(spacing: 8, children: [
                for (final d in [7, 30, 90])
                  ChoiceChip(label: Text(tf('ps_days', {'n': d})), selected: _days == d, onSelected: (_) => setState(() { _days = d; _f = _load(); })),
              ]),
              const SizedBox(height: 10),
              KpiGrid([
                Kpi('${sum('views')}', t('ps_views'), color: cBlue),
                Kpi('${sum('orders')}', t('ps_orders'), color: cOrange),
                Kpi(money(sum('revenue')), t('ps_revenue'), color: cGreen),
              ]),
              const SizedBox(height: 8),
              if (items.isEmpty) EmptyState(t('empty')),
              for (final p in items)
                Box(padding: const EdgeInsets.all(10), children: [
                  Row(children: [
                    NetImage(p['image'] as String?, width: 52, height: 52),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${p['name']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                        Text('${money(p['price'])} · ${t('m_stock')} ${p['stock'] ?? 0}${p['active'] == true ? '' : ' · ${t('co_hidden')}'}',
                            style: const TextStyle(color: cMuted, fontSize: 12.5)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    Pill(tf('ps_v', {'n': p['views']}), fg: cBlue),
                    Pill(tf('ps_o', {'n': p['orders']}), fg: cOrange),
                    Pill(tf('ps_q', {'n': p['qty']})),
                    Pill(money(p['revenue']), fg: cGreen),
                    Pill(tf('ps_rate', {'n': (p['views'] as num? ?? 0) > 0 ? ((p['orders'] as num) * 100 / (p['views'] as num)).toStringAsFixed(1) : '0'})),
                    if ((p['refused'] as num? ?? 0) > 0) Pill(tf('cu_refused', {'n': p['refused']}), fg: cRed),
                  ]),
                ]),
            ]);
          },
        ),
      );
}
