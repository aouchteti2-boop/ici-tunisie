// Espace société de livraison : inscription, vue d'ensemble et finance, colis à affecter, livreurs.
import 'package:flutter/material.dart';
import 'auth.dart';
import 'core.dart';
import 'i18n.dart';
import 'orders.dart';
import 'batch.dart';

class CompanyHome extends StatefulWidget {
  const CompanyHome({super.key});
  @override
  State<CompanyHome> createState() => _CompanyHomeState();
}

class _CompanyHomeState extends State<CompanyHome> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) => _reload();

  int _tab = 0;
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async => asMap(await sb.rpc('mk_company_dashboard'));
  void _reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done && s.data == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final d = s.data ?? {};
          final c = asMap(d['company']);
          if (c.isEmpty) {
            return CompanyRegister(onDone: () async {
              await AppState.i.refresh();
              _reload();
            });
          }
          final pages = [_Overview(d: d, onReload: _reload), const _Parcels(), _Drivers(d: d, onReload: _reload)];
          return Scaffold(
            appBar: AppBar(title: Text('${c['name']}'), actions: const [AccountButton(), SizedBox(width: 8)]),
            body: pages[_tab],
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              backgroundColor: Theme.of(context).colorScheme.surface,
              destinations: [
                NavigationDestination(icon: const Icon(Icons.dashboard_outlined), label: t('c_overview')),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: (asMap(d['counts'])['new'] as num? ?? 0) > 0,
                    label: Text('${asMap(d['counts'])['new']}'),
                    backgroundColor: cOrange,
                    child: const Icon(Icons.inventory_2_outlined),
                  ),
                  label: t('c_parcels'),
                ),
                NavigationDestination(icon: const Icon(Icons.groups_outlined), label: t('c_drivers')),
              ],
            ),
          );
        },
      );
}

// ------------------------------------------------------------------ Inscription
class CompanyRegister extends StatefulWidget {
  final VoidCallback onDone;
  const CompanyRegister({super.key, required this.onDone});
  @override
  State<CompanyRegister> createState() => _CompanyRegisterState();
}

class _CompanyRegisterState extends State<CompanyRegister> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _phone = TextEditingController(), _email = TextEditingController(text: sb.auth.currentUser?.email ?? '');
  final _addr = TextEditingController(), _rne = TextEditingController(), _price = TextEditingController(text: '7');
  final Set<String> _zones = {};
  bool _all = true, _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_company_register', params: {
          'p_name': _name.text.trim(), 'p_phone': _phone.text.trim(), 'p_email': _email.text.trim(), 'p_address': _addr.text.trim(),
          'p_legal': {'rne': _rne.text.trim()},
          'p_governorates': _all ? <String>[] : _zones.toList(),
          'p_prices': {'default': num.tryParse(_price.text.replaceAll(',', '.')) ?? 7},
        }), done: t('c_pending'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) widget.onDone();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('c_register_title'))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Box(color: cSoft, children: [Text(t('c_register_sub'))]),
            TextFormField(controller: _name, decoration: InputDecoration(labelText: t('c_name')), validator: vReq),
            const SizedBox(height: 12),
            TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('phone'), prefixText: '+216 '), validator: vPhone),
            const SizedBox(height: 12),
            TextFormField(controller: _email, decoration: InputDecoration(labelText: t('email'))),
            const SizedBox(height: 12),
            TextFormField(controller: _addr, decoration: InputDecoration(labelText: t('address')), validator: vReq),
            const SizedBox(height: 12),
            TextFormField(controller: _rne, decoration: InputDecoration(labelText: t('m_rne'))),
            const SizedBox(height: 12),
            TextFormField(controller: _price, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('c_price'))),
            SectionTitle(t('c_zones')),
            SwitchListTile(value: _all, onChanged: (v) => setState(() => _all = v), title: Text(t('c_all_zones'))),
            if (!_all)
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final g in AppState.i.governorates)
                  FilterChip(label: Text(g), selected: _zones.contains(g), onSelected: (v) => setState(() => v ? _zones.add(g) : _zones.remove(g))),
              ]),
            const SizedBox(height: 20),
            MainButton(t('m_submit'), busy: _busy, onPressed: _submit, icon: Icons.send_rounded),
          ]),
        ),
      );
}

// ------------------------------------------------------------------ Vue d'ensemble + finance
class _Overview extends StatelessWidget {
  final Map<String, dynamic> d;
  final VoidCallback onReload;
  const _Overview({required this.d, required this.onReload});
  @override
  Widget build(BuildContext context) {
    final c = asMap(d['company']), k = asMap(d['counts']);
    final status = '${c['status']}';
    return RefreshIndicator(
      onRefresh: () async => onReload(),
      child: ListView(padding: const EdgeInsets.all(16), children: [
        if (status != 'approved')
          Box(color: status == 'rejected' || status == 'suspended' ? const Color(0xFFFEF2F2) : const Color(0xFFFFF3EC), children: [
            Text('${t('status')} : ${t('st_$status')}', style: const TextStyle(fontWeight: FontWeight.w900)),
            if ('${c['review_note'] ?? ''}'.isNotEmpty) Text('${c['review_note']}'),
            if (status == 'pending' || status == 'under_review') Text(t('c_pending'), style: const TextStyle(color: cMuted)),
          ]),
        KpiGrid([
          Kpi('${k['new'] ?? 0}', t('c_k_new'), color: cOrange),
          Kpi('${k['assigned'] ?? 0}', t('c_k_assigned'), color: cBlue),
          Kpi('${k['transit'] ?? 0}', t('c_k_transit'), color: cBlue),
          Kpi('${k['delivered'] ?? 0}', t('c_k_delivered'), color: cGreen),
          Kpi('${k['refused'] ?? 0}', t('c_k_refused'), color: cRed),
          Kpi('${k['returned'] ?? 0}', t('c_k_returned'), color: const Color(0xFF7C3AED)),
        ]),
        SectionTitle(t('c_finance')),
        KpiGrid([
          Kpi(money(k['cod_expected']), t('c_cod_expected'), color: cOrange),
          Kpi(money(k['cod_collected']), t('c_cod_collected'), color: cGreen),
          Kpi(money(k['fees']), t('c_fees'), color: cBlue),
        ]),
        const SizedBox(height: 12),
        const CompanyBalances(),
      ]),
    );
  }
}

// ------------------------------------------------------------------ Colis
class _Parcels extends StatefulWidget {
  const _Parcels();
  @override
  State<_Parcels> createState() => _ParcelsState();
}

class _ParcelsState extends State<_Parcels> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) => _reload();

  String _filter = 'new';
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_company_parcels', params: {'p_filter': _filter}).then(asList);
  void _reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: () async => _reload(),
        child: FutureBuilder(
          future: _f,
          builder: (_, s) {
            final l = s.data ?? [];
            return ListView(padding: const EdgeInsets.all(16), children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final f in const [('new', 'c_k_new'), ('active', 'f_current'), ('done', 'c_k_delivered'), ('returns', 'f_returns'), ('all', 'see_all')])
                  ChoiceChip(label: Text(t(f.$2)), selected: _filter == f.$1, onSelected: (_) {
                    _filter = f.$1;
                    _reload();
                  }),
              ]),
              const SizedBox(height: 12),
              if (s.connectionState != ConnectionState.done)
                const Center(child: CircularProgressIndicator())
              else if (l.isEmpty)
                EmptyState(t('empty'), icon: Icons.inventory_2_outlined)
              else
                for (final o in l)
                  Box(padding: const EdgeInsets.all(10), children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${o['number']} · ${o['customer']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${t('merchant')} : ${o['merchant']} → ${o['city'] ?? ''} · ${o['governorate'] ?? ''}'),
                        if (o['driver'] != null) Text('${t('driver')} : ${o['driver']}', style: const TextStyle(color: cMuted, fontSize: 12)),
                        const SizedBox(height: 4),
                        StatusPill('${o['status']}'),
                      ]),
                      trailing: Text(money(o['cod']), style: const TextStyle(fontWeight: FontWeight.w900, color: cOrange)),
                      onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}')));
                        _reload();
                      },
                    ),
                  ]),
            ]);
          },
        ),
      );
}

// ------------------------------------------------------------------ Livreurs
class _Drivers extends StatelessWidget {
  final Map<String, dynamic> d;
  final VoidCallback onReload;
  const _Drivers({required this.d, required this.onReload});

  Future<void> _add(BuildContext context) async {
    final email = TextEditingController(), name = TextEditingController(), phone = TextEditingController(), veh = TextEditingController(text: 'Moto');
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => AlertDialog(
        title: Text(t('c_add_driver')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(t('c_driver_email_hint'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
            const SizedBox(height: 8),
            TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: t('c_driver_email'))),
            const SizedBox(height: 8),
            TextField(controller: name, decoration: InputDecoration(labelText: t('name'))),
            const SizedBox(height: 8),
            TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('phone'))),
            const SizedBox(height: 8),
            TextField(controller: veh, decoration: InputDecoration(labelText: t('c_vehicle'))),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('add'))),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    if (await run(context, () => sb.rpc('mk_company_add_driver', params: {
          'p_email': email.text.trim(), 'p_name': name.text.trim(), 'p_phone': phone.text.trim(), 'p_vehicle': veh.text.trim(),
        }), done: t('saved'))) {
      onReload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = asList(d['drivers']);
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(context), icon: const Icon(Icons.person_add_alt_1), label: Text(t('c_add_driver'))),
      body: l.isEmpty
          ? EmptyState(t('c_no_driver'), icon: Icons.groups_outlined)
          : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              for (final x in l)
                Box(padding: const EdgeInsets.all(8), children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                        backgroundColor: x['active'] == true ? const Color(0xFFDCFCE7) : cLine,
                        child: Icon(Icons.two_wheeler_rounded, color: x['active'] == true ? cGreen : cMuted)),
                    title: Text('${x['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${x['vehicle'] ?? ''} · ${x['current']} ${t('c_current')} · ${x['delivered']} ${t('c_k_delivered')} · '
                        '${x['refused']} ${t('c_k_refused')} · ${money(x['cod_held'])} ${t('c_cod_held')}'),
                    isThreeLine: true,
                    trailing: Switch(
                      value: x['active'] == true,
                      onChanged: (v) async {
                        if (await run(context, () => sb.rpc('mk_company_driver_active', params: {'p_user': x['user_id'], 'p_active': v}))) onReload();
                      },
                    ),
                  ),
                  if ('${x['phone'] ?? ''}'.isNotEmpty)
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(onPressed: () => callPhone('${x['phone']}'), icon: const Icon(Icons.call_rounded), label: Text(t('call'))),
                    ),
                ]),
            ]),
    );
  }
}
