// Administration LENA : tableau de bord, vérification commerçants (badge, abonnement), sociétés, commandes, clients, réglages.
import 'package:flutter/material.dart';
import 'auth.dart';
import 'core.dart';
import 'grow.dart';
import 'i18n.dart';
import 'orders.dart';
import 'trust.dart';
import 'batch.dart';
import 'feat4.dart';

class AdminHome extends StatelessWidget {
  const AdminHome({super.key});
  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 12,
        child: Scaffold(
          appBar: AppBar(
            title: Text(t('space_admin')),
            actions: const [RoleSwitcher(light: true), AccountButton(light: true), SizedBox(width: 8)],
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: t('a_dashboard')),
              Tab(text: t('a_requests')),
              Tab(text: t('a_merchants')),
              Tab(text: t('a_companies')),
              Tab(text: t('a_orders')),
              Tab(text: t('a_customers')),
              Tab(text: t('a_appeals')),
              Tab(text: t('a_disputes')),
              Tab(text: t('a_billing')),
              Tab(text: t('a_reports')),
              Tab(text: t('banners')),
              Tab(text: t('a_settings')),
            ]),
          ),
          body: const TabBarView(children: [_Dash(), AdminRequests(), _Merchants(), _Companies(), _Orders(), _Customers(), AdminAppeals(), AdminDisputes(), AdminBilling(), AdminReports(), AdminBanners(), _Settings()]),
        ),
      );
}

/// Petite aide : une liste chargée par RPC avec rafraîchissement
class _Loader extends StatefulWidget {
  final Future<Object?> Function() load;
  final Widget Function(BuildContext, Object?, VoidCallback reload) builder;
  const _Loader({required this.load, required this.builder});
  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> with AutomaticKeepAliveClientMixin {
  late Future<Object?> _f = widget.load();
  void _reload() => setState(() => _f = widget.load());
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return FutureBuilder(
      future: _f,
      builder: (_, s) {
        if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (s.hasError) return EmptyState(errText(s.error!));
        return RefreshIndicator(onRefresh: () async => _reload(), child: widget.builder(context, s.data, _reload));
      },
    );
  }
}

class _Dash extends StatelessWidget {
  const _Dash();
  @override
  Widget build(BuildContext context) => _Loader(
        load: () => sb.rpc('mk_admin_dashboard'),
        builder: (_, data, __) {
          final d = asMap(data);
          return ListView(padding: const EdgeInsets.all(16), children: [
            const DemoAccounts(),
            const AdminInsights(),
            KpiGrid([
              Kpi('${d['merchants_pending']}', t('a_k_pending'), color: cOrange),
              Kpi('${d['companies_pending']}', '${t('a_k_pending')} · ${t('a_k_companies')}', color: cOrange),
              Kpi('${d['customers']}', t('a_k_customers')),
              Kpi('${d['merchants']}', t('a_k_merchants')),
              Kpi('${d['verified']}', t('a_k_verified'), color: cGreen),
              Kpi('${d['subscribed']}', t('a_k_subscribed'), color: cBlue),
              Kpi('${d['companies']}', t('a_k_companies')),
              Kpi('${d['drivers']}', t('a_k_drivers')),
              Kpi('${d['orders']}', t('a_k_orders')),
              Kpi('${d['delivered']}', t('a_k_delivered'), color: cGreen),
              Kpi('${d['refused']}', t('a_k_refused'), color: cRed),
              Kpi('${d['returned']}', t('a_k_returned'), color: const Color(0xFF7C3AED)),
              Kpi(money(d['gmv']), t('a_k_gmv'), color: cBlue),
              Kpi(money(d['cod_collected']), t('c_cod_collected'), color: cGreen),
            ]),
          ]);
        },
      );
}

const _statuses = ['pending', 'under_review', 'approved', 'rejected', 'suspended'];

class _Merchants extends StatelessWidget {
  const _Merchants();

  Future<void> _review(BuildContext context, Map<String, dynamic> m, VoidCallback reload) async {
    var status = '${m['status']}', verif = '${m['verification']}';
    final note = TextEditingController(text: '${m['review_note'] ?? ''}');
    final sub = TextEditingController(text: '${m['subscribed_until'] ?? ''}');
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (b) => StatefulBuilder(
        builder: (b, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(b).bottom + 20),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              Text('${m['phone']} · ${m['email_login'] ?? m['email'] ?? ''}\n${m['address'] ?? ''} · ${m['governorate'] ?? ''}', style: const TextStyle(color: cMuted)),
              const SizedBox(height: 6),
              Text('${asMap(m['legal'])}', style: const TextStyle(fontSize: 12)),
              const Divider(),
              Text(t('a_docs'), style: const TextStyle(fontWeight: FontWeight.w800)),
              for (final d in asList(m['documents']))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.description_outlined),
                  title: Text('${d['kind']}'),
                  subtitle: Text(when(d['at'])),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () async {
                    try {
                      final url = await sb.storage.from('mk-private').createSignedUrl('${d['path']}', 600);
                      await openUrl(url);
                    } catch (e) {
                      if (b.mounted) toast(b, errText(e), error: true);
                    }
                  },
                ),
              if (asList(m['documents']).isEmpty) Text(t('empty'), style: const TextStyle(color: cMuted)),
              const SizedBox(height: 12),
              Text(t('a_shop_status'), style: const TextStyle(fontWeight: FontWeight.w800)),
              Wrap(spacing: 6, children: [
                for (final s in _statuses) ChoiceChip(label: Text(t('st_$s')), selected: status == s, onSelected: (_) => set(() => status = s)),
              ]),
              const SizedBox(height: 10),
              Text(t('a_badge'), style: const TextStyle(fontWeight: FontWeight.w800)),
              Wrap(spacing: 6, children: [
                for (final s in [..._statuses, 'expired']) ChoiceChip(label: Text(t('st_$s')), selected: verif == s, onSelected: (_) => set(() => verif = s)),
              ]),
              const SizedBox(height: 10),
              TextField(controller: sub, decoration: InputDecoration(labelText: t('a_sub_until'))),
              const SizedBox(height: 10),
              TextField(controller: note, maxLines: 2, decoration: InputDecoration(labelText: t('a_note'))),
              const SizedBox(height: 10),
              Text(t('a_history'), style: const TextStyle(fontWeight: FontWeight.w800)),
              for (final h in asList(m['history']).take(6))
                Text('${when(h['at'])} · ${h['status']}${h['note'] != null ? ' · ${h['note']}' : ''}', style: const TextStyle(color: cMuted, fontSize: 12)),
              const SizedBox(height: 14),
              MainButton(t('save'), onPressed: () => Navigator.pop(b, true)),
            ]),
          ),
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    final date = DateTime.tryParse(sub.text.trim());
    if (await run(context, () => sb.rpc('mk_admin_merchant_review', params: {
          'p_id': m['id'], 'p_status': status, 'p_verification': verif, 'p_note': note.text.trim(),
          'p_subscribed_until': date == null ? null : '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        }), done: t('saved'))) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => sb.rpc('mk_admin_merchants'),
        builder: (context, data, reload) {
          final l = asList(data);
          if (l.isEmpty) return ListView(children: [EmptyState(t('empty'))]);
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final m in l)
              Box(padding: const EdgeInsets.all(8), children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: NetImage(m['logo_path'] as String?, width: 46, height: 46, radius: 23),
                  title: Row(children: [
                    Flexible(child: Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                    if (m['verification'] == 'approved') ...[const SizedBox(width: 6), const Icon(Icons.verified_rounded, color: cGreen, size: 18)],
                  ]),
                  subtitle: Text('${t('st_${m['status']}')} · ${m['governorate'] ?? ''} · ${m['orders']} ${t('a_k_orders')} · ${asList(m['documents']).length} docs'),
                  trailing: FilledButton.tonal(onPressed: () => _review(context, m, reload), child: Text(t('a_review'))),
                ),
              ]),
          ]);
        },
      );
}

class _Companies extends StatelessWidget {
  const _Companies();

  Future<void> _edit(BuildContext context, Map<String, dynamic>? c, VoidCallback reload) async {
    final email = TextEditingController(), name = TextEditingController(text: '${c?['name'] ?? ''}');
    final phone = TextEditingController(text: '${c?['phone'] ?? ''}'), mail = TextEditingController(text: '${c?['email'] ?? ''}');
    final addr = TextEditingController(text: '${c?['address'] ?? ''}');
    final price = TextEditingController(text: '${asMap(c?['prices'])['default'] ?? 7}');
    final zones = <String>{for (final z in (c?['governorates'] as List? ?? const [])) '$z'};
    var all = zones.isEmpty;
    var createAccount = true;
    var showPw = false;
    final pw = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(c == null ? t('c_add_company') : '${c['name']}'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (c == null) ...[
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: createAccount,
                    onChanged: (v) => set(() => createAccount = v),
                    title: Text(t('c_create_account')),
                    subtitle: Text(createAccount ? t('c_create_account_on') : t('c_owner_hint')),
                  ),
                  TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: t('c_owner_email'))),
                  const SizedBox(height: 8),
                  if (createAccount) ...[
                    TextField(
                      controller: pw,
                      obscureText: !showPw,
                      decoration: InputDecoration(
                        labelText: t('c_owner_password'),
                        helperText: t('c_owner_password_hint'),
                        helperMaxLines: 2,
                        suffixIcon: IconButton(onPressed: () => set(() => showPw = !showPw), icon: Icon(showPw ? Icons.visibility_off_outlined : Icons.visibility_outlined)),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
                TextField(controller: name, decoration: InputDecoration(labelText: t('c_name'))),
                const SizedBox(height: 8),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('phone'))),
                const SizedBox(height: 8),
                TextField(controller: mail, decoration: InputDecoration(labelText: t('email'))),
                const SizedBox(height: 8),
                TextField(controller: addr, decoration: InputDecoration(labelText: t('address'))),
                const SizedBox(height: 8),
                TextField(controller: price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('c_price'))),
                SwitchListTile(contentPadding: EdgeInsets.zero, value: all, onChanged: (v) => set(() => all = v), title: Text(t('c_all_zones'))),
                if (!all)
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final g in AppState.i.governorates)
                      FilterChip(label: Text(g), selected: zones.contains(g), onSelected: (v) => set(() => v ? zones.add(g) : zones.remove(g))),
                  ]),
              ]),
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
    if (c == null && createAccount) {
      final made = await run(context, () async {
        final res = await sb.functions.invoke('mk-admin-user', body: {'email': email.text.trim(), 'password': pw.text, 'name': name.text.trim()});
        final d = asMap(res.data);
        if (d['error'] != null) throw Exception('${d['error']}');
      });
      if (!made || !context.mounted) return;
    }
    if (await run(context, () => sb.rpc('mk_admin_company_save', params: {
          'p_id': c?['id'], 'p_owner_email': email.text.trim(), 'p_name': name.text.trim(), 'p_phone': phone.text.trim(), 'p_email': mail.text.trim(),
          'p_address': addr.text.trim(), 'p_governorates': all ? <String>[] : zones.toList(), 'p_price': num.tryParse(price.text.replaceAll(',', '.')),
        }), done: t('saved'))) {
      reload();
    }
  }

  Future<void> _review(BuildContext context, Map<String, dynamic> c, VoidCallback reload) async {
    var status = '${c['status']}';
    final note = TextEditingController(text: '${c['review_note'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => StatefulBuilder(
        builder: (b, set) => AlertDialog(
          title: Text('${c['name']}'),
          content: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text('${c['phone']} · ${c['email'] ?? ''}\n${c['address'] ?? ''}', style: const TextStyle(color: cMuted)),
              Text('${t('c_zones')} : ${(c['governorates'] as List?)?.isEmpty ?? true ? t('c_all_zones') : (c['governorates'] as List).join(', ')}'),
              Text('${t('c_price')} : ${asMap(c['prices'])['default']}'),
              const SizedBox(height: 10),
              Wrap(spacing: 6, children: [
                for (final s in _statuses) ChoiceChip(label: Text(t('st_$s')), selected: status == s, onSelected: (_) => set(() => status = s)),
              ]),
              const SizedBox(height: 10),
              TextField(controller: note, maxLines: 2, decoration: InputDecoration(labelText: t('a_note'))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('save'))),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_company_review', params: {'p_id': c['id'], 'p_status': status, 'p_note': note.text.trim()}),
        done: t('saved'))) {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => _Loader(
        load: () => sb.rpc('mk_admin_companies'),
        builder: (context, data, reload) {
          final l = asList(data);
          return ListView(padding: const EdgeInsets.all(16), children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.icon(onPressed: () => _edit(context, null, reload), icon: const Icon(Icons.add_business_rounded), label: Text(t('c_add_company'))),
            ),
            const SizedBox(height: 12),
            FutureBuilder(
              future: sb.rpc('mk_admin_uncovered', params: {'p_govs': AppState.i.governorates}),
              builder: (_, f) {
                final u = [for (final g in (f.data as List? ?? const [])) '$g'];
                if (u.isEmpty) return const SizedBox.shrink();
                return Box(children: [
                  Row(children: [
                    const Icon(Icons.warning_amber_rounded, color: cOrange),
                    const SizedBox(width: 8),
                    Expanded(child: Text(tf('uncovered_title', {'n': u.length}), style: const TextStyle(fontWeight: FontWeight.w900))),
                  ]),
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [for (final g in u) Pill(g, fg: cOrange)]),
                ]);
              },
            ),
            if (l.isEmpty) EmptyState(t('company_by_lena'), icon: Icons.local_shipping_outlined),
            for (final c in l)
              Box(padding: const EdgeInsets.all(8), children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: cSoft, child: Icon(Icons.local_shipping_rounded, color: cBlue)),
                  title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${t('st_${c['status']}')} · ${c['drivers']} ${t('c_drivers')} · ${c['parcels']} ${t('c_parcels')} · '
                      '${c['delivered']} ${t('c_k_delivered')} · ${c['returns']} ${t('c_k_returned')}'),
                  trailing: Wrap(children: [
                    IconButton(tooltip: t('edit'), onPressed: () => _edit(context, c, reload), icon: const Icon(Icons.edit_outlined)),
                    FilledButton.tonal(onPressed: () => _review(context, c, reload), child: Text(t('a_review'))),
                  ]),
                ),
              ]),
          ]);
        },
      );
}

class _Orders extends StatefulWidget {
  const _Orders();
  @override
  State<_Orders> createState() => _OrdersState();
}

class _OrdersState extends State<_Orders> {
  final _q = TextEditingController();
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      sb.rpc('mk_admin_orders', params: {'p_q': _q.text.trim().isEmpty ? null : _q.text.trim()}).then(asList);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return ListView(padding: const EdgeInsets.all(16), children: [
            TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => setState(() => _f = _load()),
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'LN-… / nom / téléphone'),
            ),
            const SizedBox(height: 12),
            if (s.connectionState != ConnectionState.done)
              const Center(child: CircularProgressIndicator())
            else if (l.isEmpty)
              EmptyState(t('empty'))
            else
              for (final o in l)
                Box(padding: const EdgeInsets.all(8), children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${o['number']} · ${o['customer']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${o['merchant']}${o['company'] != null ? ' → ${o['company']}' : ''} · ${when(o['created_at'])}'),
                      const SizedBox(height: 4),
                      StatusPill('${o['status']}'),
                    ]),
                    trailing: Text(money(o['total']), style: const TextStyle(fontWeight: FontWeight.w900)),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}'))),
                  ),
                ]),
          ]);
        },
      );
}

class _Customers extends StatelessWidget {
  const _Customers();
  @override
  Widget build(BuildContext context) => _Loader(
        load: () => sb.rpc('mk_admin_customers'),
        builder: (_, data, __) {
          final l = asList(data);
          if (l.isEmpty) return ListView(children: [EmptyState(t('empty'))]);
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final c in l)
              Box(padding: const EdgeInsets.all(8), children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(c['verified'] == true ? Icons.verified_user_rounded : Icons.person_outline, color: c['verified'] == true ? cGreen : cMuted),
                  title: Text('${c['name'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${c['phone'] ?? ''} · ${c['orders']} ${t('a_k_orders')} · ${c['delivered']} ${t('a_k_delivered')} · ${c['refused']} ${t('a_k_refused')}'),
                ),
              ]),
          ]);
        },
      );
}

class _Settings extends StatefulWidget {
  const _Settings();
  @override
  State<_Settings> createState() => _SettingsState();
}

class _SettingsState extends State<_Settings> {
  late final p = asMap(AppState.i.settings['platform']);
  late final _fee = TextEditingController(text: '${p['default_delivery_fee'] ?? 7}');
  late bool _sub = p['require_subscription'] == true;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _fee, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('a_default_fee'))),
        SwitchListTile(value: _sub, onChanged: (v) => setState(() => _sub = v), title: Text(t('a_require_sub'))),
        const SizedBox(height: 12),
        MainButton(t('save'), onPressed: () async {
          final np = {...p, 'default_delivery_fee': num.tryParse(_fee.text.replaceAll(',', '.')) ?? 7, 'require_subscription': _sub};
          if (await run(context, () => sb.rpc('mk_admin_settings_save', params: {'p_platform': np}), done: t('saved'))) {
            AppState.i.settings['platform'] = np;
          }
        }),
        const SizedBox(height: 16),
        const AdminTrustSettings(),
      ]);
}
