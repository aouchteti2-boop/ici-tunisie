// LENA – admin : recours, litiges, abonnements, réglages.
part of 'trust.dart';

// ================================================================ Admin : recours, litiges, abonnements, réglages
class AdminAppeals extends StatefulWidget {
  const AdminAppeals({super.key});
  @override
  State<AdminAppeals> createState() => _AdminAppealsState();
}

class _AdminAppealsState extends State<AdminAppeals> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_admin_appeals').then(asList);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) return EmptyState(errText(s.error!));
          final l = s.data ?? [];
          if (l.isEmpty) return EmptyState(t('empty'));
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final r in l)
              Box(color: r['status'] == 'appealed' ? const Color(0xFFFFF3EC) : null, children: [
                Row(children: [
                  Expanded(child: Text('${r['number']} · ${r['customer']} (${r['phone']})', style: const TextStyle(fontWeight: FontWeight.w800))),
                  Pill(t('r_${r['status']}')),
                ]),
                Text('${r['merchant']} · ${reasonText(r['reason'])} · ${when(r['at'])}', style: const TextStyle(color: cMuted)),
                if ('${r['driver_note'] ?? ''}'.isNotEmpty) Text('${t('driver_note')} : ${reasonText(r['driver_note'])}'),
                if ('${r['appeal_text'] ?? ''}'.isNotEmpty) Text('« ${r['appeal_text']} »', style: const TextStyle(fontWeight: FontWeight.w700)),
                if ('${r['decision_note'] ?? ''}'.isNotEmpty) Text('→ ${r['decision_note']}'),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${r['order_id']}'))),
                    child: Text(t('order')),
                  ),
                  if (r['status'] != 'cancelled')
                    TextButton(onPressed: () => _decide(r, true), child: Text(t('a_accept_appeal'))),
                  if (r['status'] == 'appealed')
                    TextButton(onPressed: () => _decide(r, false), child: Text(t('a_keep_refusal'), style: const TextStyle(color: cRed))),
                ]),
              ]),
          ]);
        },
      );

  Future<void> _decide(Map<String, dynamic> r, bool accept) async {
    final note = await askText(context, accept ? t('a_accept_appeal') : t('a_keep_refusal'), label: t('a_note'), required: false);
    if (note == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_appeal_decide', params: {'p_id': r['id'], 'p_accept': accept, 'p_note': note}), done: t('saved'))) {
      setState(() => _f = sb.rpc('mk_admin_appeals').then(asList));
    }
  }
}

class AdminDisputes extends StatefulWidget {
  const AdminDisputes({super.key});
  @override
  State<AdminDisputes> createState() => _AdminDisputesState();
}

class _AdminDisputesState extends State<AdminDisputes> {
  String _st = 'open';
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_admin_disputes', params: {'p_status': _st}).then(asList);

  Future<void> _resolve(Map<String, dynamic> d, String st) async {
    final x = await askText(context, st == 'resolved' ? t('resolve') : t('reject'), label: t('dispute_resolution'));
    if (x == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_dispute_resolve', params: {'p_id': d['id'], 'p_status': st, 'p_resolution': x}), done: t('saved'))) {
      setState(() => _f = _load());
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return ListView(padding: const EdgeInsets.all(16), children: [
            Wrap(spacing: 6, children: [
              for (final x in const ['open', 'resolved', 'rejected'])
                ChoiceChip(label: Text(t('d_$x')), selected: _st == x, onSelected: (_) => setState(() {
                      _st = x;
                      _f = _load();
                    })),
            ]),
            const SizedBox(height: 10),
            if (s.connectionState != ConnectionState.done)
              const Center(child: CircularProgressIndicator())
            else if (s.hasError)
              EmptyState(errText(s.error!))
            else if (l.isEmpty)
              EmptyState(t('empty'))
            else
              for (final d in l)
                Box(children: [
                  Text('${d['number']} · ${d['reason']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text('${t(d['role'] == 'client' ? 'customer' : 'merchant')} : ${d['role'] == 'client' ? d['customer'] : d['merchant']} · ${money(d['total'])} · ${t('s_${d['order_status']}')}',
                      style: const TextStyle(color: cMuted)),
                  const SizedBox(height: 6),
                  Text('${t(d['role'] == 'client' ? 'dsp_by_client' : 'dsp_by_merchant')} : ${d['details']}'),
                  if ('${d['response'] ?? ''}'.isNotEmpty) Text('${t(d['role'] == 'client' ? 'dsp_resp_merchant' : 'dsp_resp_client')} : ${d['response']}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  if ('${d['resolution'] ?? ''}'.isNotEmpty) Text('${t('dispute_resolution')} : ${d['resolution']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  AdminDisputeActions(d: d, onDone: () => setState(() => _f = _load())),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    TextButton(onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${d['order_id']}'))), child: Text(t('order'))),
                    if (d['status'] == 'open') ...[
                      TextButton(onPressed: () => _resolve(d, 'rejected'), child: Text(t('reject'), style: const TextStyle(color: cRed))),
                      FilledButton(onPressed: () => _resolve(d, 'resolved'), child: Text(t('resolve'))),
                    ],
                  ]),
                ]),
          ]);
        },
      );
}

class AdminBilling extends StatefulWidget {
  const AdminBilling({super.key});
  @override
  State<AdminBilling> createState() => _AdminBillingState();
}

class _AdminBillingState extends State<AdminBilling> {
  late Future<Map<String, dynamic>> _f = sb.rpc('mk_admin_billing').then(asMap);
  void _reload() => setState(() => _f = sb.rpc('mk_admin_billing').then(asMap));

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) return EmptyState(errText(s.error!));
          final d = s.data ?? {};
          return ListView(padding: const EdgeInsets.all(16), children: [
            KpiGrid([Kpi(money(d['total_due']), t('a_total_due'), color: cOrange)]),
            const PromoManager(lena: true),
            const SizedBox(height: 12),
            for (final r in asList(d['requests']))
              Box(padding: const EdgeInsets.all(8), children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${r['merchant']} · ${r['plan']} · ${money(r['price'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${when(r['created_at'])} · ${t('req_${r['status']}')}'),
                  trailing: r['status'] != 'pending'
                      ? null
                      : Wrap(children: [
                          IconButton(tooltip: t('tt_close'), icon: const Icon(Icons.close, color: cRed), onPressed: () => _decide(r, false)),
                          IconButton(tooltip: t('tt_accept'), icon: const Icon(Icons.check, color: cGreen), onPressed: () => _decide(r, true)),
                        ]),
                ),
              ]),
            SectionTitle(t('commission_due')),
            for (final c in asList(d['commissions']))
              ListTile(
                dense: true,
                title: Text('${c['merchant']}'),
                subtitle: Text('${c['orders']} ${t('a_k_delivered')} · ${t('cm_due')} ${money(c['due'])} · ${t('cm_paid')} ${money(c['paid'])}'
                    '${c['subscribed_until'] != null ? ' · ${tf('sub_until', {'d': c['subscribed_until']})}' : ''}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(money(c['balance']), style: TextStyle(fontWeight: FontWeight.w900, color: (c['balance'] as num? ?? 0) > 0 ? cOrange : cGreen)),
                  if ((c['balance'] as num? ?? 0) > 0)
                    TextButton(
                      onPressed: () async {
                        final v = await askText(context, '${t('cm_mark_paid')} · ${c['merchant']}', label: t('d_amount'), initial: '${c['balance']}');
                        if (v == null || !mounted) return;
                        if (await run(context, () => sb.rpc('mk_admin_commission_paid', params: {
                              'p_merchant': c['merchant_id'], 'p_amount': num.tryParse(v.replaceAll(',', '.')), 'p_note': null}), done: t('saved'))) _reload();
                      },
                      child: Text(t('cm_paid_btn')),
                    ),
                ]),
              ),
          ]);
        },
      );

  Future<void> _decide(Map<String, dynamic> r, bool ok) async {
    final note = await askText(context, ok ? t('confirm') : t('reject'), label: t('a_note'), required: false);
    if (note == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_subscription_decide', params: {'p_id': r['id'], 'p_accept': ok, 'p_note': note}), done: t('saved'))) _reload();
  }
}

/// Réglages protection + frais (dans l'onglet Réglages de l'admin)
class AdminTrustSettings extends StatefulWidget {
  const AdminTrustSettings({super.key});
  @override
  State<AdminTrustSettings> createState() => _AdminTrustSettingsState();
}

class _AdminTrustSettingsState extends State<AdminTrustSettings> {
  Map<String, dynamic>? _s;
  final _c = <String, TextEditingController>{};
  TextEditingController _ctl(String k, Object? v) => _c.putIfAbsent(k, () => TextEditingController(text: '${v ?? ''}'));

  @override
  void initState() {
    super.initState();
    sb.rpc('mk_admin_settings').then((v) => mounted ? setState(() => _s = asMap(v)) : null).catchError((_) => null);
  }

  num _n(String k) => num.tryParse(_c[k]!.text.replaceAll(',', '.')) ?? 0;

  @override
  Widget build(BuildContext context) {
    if (_s == null) return const Padding(padding: EdgeInsets.all(20), child: LinearProgressIndicator());
    final pr = asMap(_s!['protection']), fe = asMap(_s!['fees']);
    final plans = asList(fe['plans']);
    num planPrice(String id) => (plans.where((p) => p['id'] == id).firstOrNull?['price'] as num?) ?? 0;
    Widget f(String k, String label, Object? v) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextField(controller: _ctl(k, v), keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t(label))),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SectionTitle(t('reliability')),
      f('limit', 'a_refusal_limit', pr['refusal_limit']),
      f('window', 'a_window_days', pr['window_days']),
      f('ret', 'a_return_days', pr['return_days']),
      SectionTitle(t('billing')),
      f('cf', 'a_comm_free', fe['commission_free']),
      f('cs', 'a_comm_sub', fe['commission_subscribed']),
      f('pm', 'a_price_monthly', planPrice('monthly')),
      f('py', 'a_price_yearly', planPrice('yearly')),
      MainButton(t('save'), onPressed: () async {
        await run(context, () async {
          await sb.rpc('mk_admin_settings_set', params: {
            'p_key': 'protection',
            'p_value': {'refusal_limit': _n('limit').toInt(), 'window_days': _n('window').toInt(), 'return_days': _n('ret').toInt()},
          });
          await sb.rpc('mk_admin_settings_set', params: {
            'p_key': 'fees',
            'p_value': {
              'commission_free': _n('cf'),
              'commission_subscribed': _n('cs'),
              'plans': [
                {'id': 'monthly', 'months': 1, 'price': _n('pm')},
                {'id': 'yearly', 'months': 12, 'price': _n('py')},
              ],
            },
          });
        }, done: t('saved'));
      }),
    ]);
  }
}
