// Espace livreur : mes colis et étapes de livraison (code client, montant encaissé, photo, raison de refus).
import 'package:flutter/material.dart';
import 'auth.dart';
import 'core.dart';
import 'route.dart';
import 'wallet.dart';
import 'ops.dart';
import 'grow2.dart';
import 'grow.dart';
import 'i18n.dart';
import 'orders.dart';

class DriverHome extends StatefulWidget {
  const DriverHome({super.key});
  @override
  State<DriverHome> createState() => _DriverHomeState();
}

class _DriverHomeState extends State<DriverHome> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) => _reload();

  String _filter = 'current';

  @override
  void initState() {
    super.initState();
    // Aperçu : ?screen=wallet ouvre le portefeuille du livreur (captures automatiques)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (Uri.base.queryParameters['screen'] == 'wallet' && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => const DriverWalletScreen()));
    });
  }
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_driver_tasks', params: {'p_filter': _filter}).then(asList);
  void _reload() => setState(() => _f = _load());

  int get _navIndex => _filter == 'done' ? 1 : _filter == 'returns' ? 2 : 0;

  void _nav(int i) {
    if (i == 3) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const DriverWalletScreen())).then((_) => _reload());
      return;
    }
    _filter = const ['current', 'done', 'returns'][i];
    _reload();
  }

  Future<void> _open(Map<String, dynamic> o) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}')));
    _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('space_driver')), actions: [const HelpButton(role: 'driver'), const RoleSwitcher(light: true), const AccountButton(light: true), const SizedBox(width: 8)]),
        bottomNavigationBar: floatingNav(context, NavigationBar(
          selectedIndex: _navIndex,
          onDestinationSelected: _nav,
          backgroundColor: Colors.transparent,
          elevation: 0,
          height: 68,
          indicatorColor: cSoft,
          destinations: [
            NavigationDestination(icon: const Icon(Icons.two_wheeler_rounded), label: t('dv_nav_tour')),
            NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), label: t('dv_nav_done')),
            NavigationDestination(icon: const Icon(Icons.assignment_return_outlined), label: t('dv_nav_returns')),
            NavigationDestination(icon: const Icon(Icons.account_balance_wallet_outlined), label: t('dv_nav_money')),
          ],
        )),
        body: RefreshIndicator(
          onRefresh: () async => _reload(),
          child: FutureBuilder(
            future: _f,
            builder: (_, s) {
              final l = s.data ?? [];
              final cod = l.fold<num>(0, (a, o) => a + ((o['cod'] as num?) ?? 0));
              final loading = s.connectionState != ConnectionState.done;
              final first = '${AppState.i.account['full_name'] ?? ''}'.split(' ').first;
              return ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 110), children: [
                if (_filter == 'current') ...[
                  _DriverHeader(name: first, todo: l.length, cod: cod),
                  const SizedBox(height: 10),
                  const LiveShareTile(),
                  const DriverCashCard(),
                ] else
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                    child: Text(t(_filter == 'done' ? 'd_done' : 'd_returns'), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  ),
                if (loading)
                  const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
                else if (l.isEmpty)
                  EmptyState(t(_filter == 'current' ? 'dv_empty' : 'empty'), icon: Icons.two_wheeler_outlined)
                else if (_filter == 'current') ...[
                  _title(t('dv_next')),
                  _NextParcel(o: l.first, index: 1, total: l.length, onOpen: () => _open(l.first), onDone: _reload),
                  if (l.length > 1) ...[
                    _title(t('dv_tour')),
                    for (var i = 1; i < l.length; i++) _TourRow(o: l[i], n: i + 1, onTap: () => _open(l[i])),
                  ],
                ] else
                  for (final o in l) _TourRow(o: o, onTap: () => _open(o), showStatus: true),
              ]);
            },
          ),
        ),
      );

  Widget _title(String x) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
        child: Text(x, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
      );
}

// ------------------------------------------------------------------ En-tête (maquette du 1er janvier 2027)
class _DriverHeader extends StatelessWidget {
  final String name;
  final int todo;
  final num cod;
  const _DriverHeader({required this.name, required this.todo, required this.cod});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_driver_wallet:${{'p_days': 30}}',
        load: () => sb.rpc('mk_driver_wallet', params: {'p_days': 30}).then(asMap),
        builder: (_, s) {
          final d = s.data ?? {};
          final done = asMap(d['today'])['delivered'];
          Widget k(String label, String v, Color c) => Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: cMuted, fontSize: 11, fontWeight: FontWeight.w700)),
                    FittedBox(fit: BoxFit.scaleDown, child: Text(v, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: c))),
                  ]),
                ),
              );
          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [cNavy, Color(0xFF1565D8)], begin: Alignment.topLeft, end: Alignment.bottomRight),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if ('${d['company'] ?? ''}'.isNotEmpty)
                Text('${d['company']}', style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 12, fontWeight: FontWeight.w700)),
              Text(tf('ax_hello', {'n': name}), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
              const SizedBox(height: 12),
              Row(children: [
                k(t('dv_k_todo'), '$todo', cNavy),
                const SizedBox(width: 8),
                k(t('dv_k_done'), '${done ?? '—'}', cGreen),
                const SizedBox(width: 8),
                k(t('dv_k_cod'), money(cod), cOrange),
              ]),
            ]),
          );
        },
      );
}

// ------------------------------------------------------------------ Prochain colis, en grand
class _NextParcel extends StatelessWidget {
  final Map<String, dynamic> o;
  final int index, total;
  final VoidCallback onOpen, onDone;
  const _NextParcel({required this.o, required this.index, required this.total, required this.onOpen, required this.onDone});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0xFF1565D8), width: 2),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InkWell(
            onTap: onOpen,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Pill('$index / $total · ${o['city'] ?? o['governorate'] ?? ''}', fg: const Color(0xFF1565D8), bg: const Color(0xFFE8F0FD)),
                const Spacer(),
                StatusPill('${o['status']}'),
              ]),
              const SizedBox(height: 8),
              Text('${o['customer']} · ${o['number']}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
              Text('${o['address'] ?? ''}, ${o['city'] ?? ''} · ${o['governorate'] ?? ''}', style: const TextStyle(color: cMuted)),
              Text('${t('merchant')} : ${o['merchant']}', style: const TextStyle(color: cMuted, fontSize: 12)),
            ]),
          ),
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: const Color(0xFFFFF4EA), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(child: Text(t('d_cod'), style: const TextStyle(fontWeight: FontWeight.w700))),
              Text(money(o['cod']), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: cOrange)),
            ]),
          ),
          if (const ['in_transit', 'out_for_delivery'].contains('${o['status']}'))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(children: [
                const Icon(Icons.pin_rounded, size: 18, color: cMuted),
                const SizedBox(width: 6),
                Expanded(child: Text(t('dv_code_hint'), style: const TextStyle(color: cMuted, fontSize: 12.5))),
              ]),
            ),
          DriverQuickActions(o, onDone: onDone),
          const SizedBox(height: 8),
          DriverSteps(order: o, onDone: onDone),
        ]),
      );
}

class _TourRow extends StatelessWidget {
  final Map<String, dynamic> o;
  final int? n;
  final bool showStatus;
  final VoidCallback onTap;
  const _TourRow({required this.o, this.n, required this.onTap, this.showStatus = false});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                if (n != null) ...[
                  CircleAvatar(radius: 13, backgroundColor: cNavy, child: Text('$n', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12))),
                  const SizedBox(width: 10),
                ],
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${o['city'] ?? o['governorate'] ?? ''} · ${o['number']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text('${o['customer']} · ${o['address'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: cMuted, fontSize: 12)),
                  if (showStatus) ...[const SizedBox(height: 4), StatusPill('${o['status']}')],
                ])),
                Text(money(o['cod']), style: const TextStyle(fontWeight: FontWeight.w900, color: cOrange)),
              ]),
            ),
          ),
        ),
      );
}

/// Boutons d'étape affichés dans la fiche commande pour le livreur
class DriverSteps extends StatelessWidget {
  final Map<String, dynamic> order;
  final VoidCallback onDone;
  const DriverSteps({super.key, required this.order, required this.onDone});

  Future<void> _step(BuildContext context, String step, {String? reason}) async {
    if (await run(context, () => sb.rpc('mk_driver_step', params: {'p_id': order['id'], 'p_step': step, 'p_reason': reason}), done: t('saved'))) {
      onDone();
      // Colis récupéré / en livraison → la carte s'ouvre dans l'application vers le client
      if ((step == 'picked_up' || step == 'out_for_delivery') && context.mounted) openDriverRoute(context, {...order, 'status': step});
    }
  }

  Future<void> _reason(BuildContext context, String step) async {
    const keys = ['absent', 'no_answer', 'refused_door', 'wrong_address', 'damaged', 'not_as_described'];
    final r = await showModalBottomSheet<String>(
      context: context,
      builder: (b) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          ListTile(title: Text(t('reason'), style: const TextStyle(fontWeight: FontWeight.w900))),
          for (final k in keys) ListTile(title: Text(t('d_r_$k')), onTap: () => Navigator.pop(b, k)),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: Text(t('note_opt')),
            onTap: () async {
              final x = await askText(b, t('reason'));
              if (b.mounted) Navigator.pop(b, x);
            },
          ),
        ]),
      ),
    );
    if (r == null || !context.mounted) return;
    toast(context, t('proof_needed'));
    final proof = await pickAndUpload(context, bucket: 'mk-private');
    if (proof == null || !context.mounted) return;
    if (await run(context, () => sb.rpc('mk_driver_step', params: {'p_id': order['id'], 'p_step': step, 'p_reason': r, 'p_proof': proof}), done: t('saved'))) {
      onDone();
    }
  }

  Future<void> _deliver(BuildContext context) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      builder: (_) => _DeliverSheet(order: order),
    );
    if (ok == true) onDone();
  }

  @override
  Widget build(BuildContext context) {
    final s = '${order['status']}';
    Widget btn(String label, IconData icon, Color color, VoidCallback f) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: MainButton(label, icon: icon, color: color, onPressed: f),
        );
    final out = <Widget>[];
    if (s == 'assigned_driver') out.add(btn(t('d_picked'), Icons.inventory_2_rounded, cBlue, () => _step(context, 'picked_up')));
    if (s == 'picked_up') {
      out.add(btn(t('d_transit'), Icons.route_rounded, cBlue, () => _step(context, 'in_transit')));
      out.add(btn(t('d_out'), Icons.delivery_dining_rounded, cOrange, () => _step(context, 'out_for_delivery')));
    }
    if (s == 'in_transit') out.add(btn(t('d_out'), Icons.delivery_dining_rounded, cOrange, () => _step(context, 'out_for_delivery')));
    if (s == 'in_transit' || s == 'out_for_delivery') {
      out.add(btn(t('d_delivered'), Icons.check_circle_rounded, cGreen, () => _deliver(context)));
      out.add(Row(children: [
        Expanded(child: OutlinedButton(onPressed: () => _reason(context, 'refused'), style: OutlinedButton.styleFrom(foregroundColor: cRed), child: Text(t('d_refused')))),
        const SizedBox(width: 8),
        Expanded(child: OutlinedButton(onPressed: () => _reason(context, 'failed'), style: OutlinedButton.styleFrom(foregroundColor: cRed), child: Text(t('d_failed')))),
      ]));
    }
    if (s == 'refused' || s == 'failed') out.add(btn(t('d_returning'), Icons.undo_rounded, const Color(0xFF7C3AED), () => _step(context, 'returning')));
    if (s == 'returning') {
      final picked = asList(order['events']).any((e) => e['status'] == 'return_picked');
      final fromClient = asList(order['events']).any((e) => e['status'] == 'return_requested');
      if (fromClient && !picked) {
        out.add(btn(t('rt_picked'), Icons.inventory_rounded, const Color(0xFF7C3AED), () async {
          final proof = await pickAndUpload(context, bucket: 'mk-private');
          if (!context.mounted) return;
          if (await run(context, () => sb.rpc('mk_driver_return_picked', params: {'p_id': order['id'], 'p_proof': proof}), done: t('saved'))) onDone();
        }));
      } else {
        out.add(btn(t('d_returned'), Icons.assignment_return_rounded, const Color(0xFF7C3AED), () => _step(context, 'returned')));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: out);
  }
}

class _DeliverSheet extends StatefulWidget {
  final Map<String, dynamic> order;
  const _DeliverSheet({required this.order});
  @override
  State<_DeliverSheet> createState() => _DeliverSheetState();
}

class _DeliverSheetState extends State<_DeliverSheet> {
  final _code = TextEditingController();
  late final _amount = TextEditingController(text: '${widget.order['cod_expected'] ?? widget.order['total'] ?? ''}');
  String? _proof;
  bool _busy = false;
  final _sig = GlobalKey<SignaturePadState>();

  bool _signed = false;

  Future<void> _go() async {
    if (!_signed || (_sig.currentState?.isEmpty ?? true)) {
      toast(context, t('sig_needed'), error: true);
      return;
    }
    setState(() => _busy = true);
    final ok = await run(context, () async {
      // 1. la signature d'abord : si l'envoi échoue, le livreur le voit et peut réessayer
      final png = await _sig.currentState!.png();
      if (png == null) throw t('sig_needed');
      final path = await uploadSignature(png);
      if (path == null) throw t('error');
      await sb.rpc('mk_driver_signature', params: {'p_id': widget.order['id'], 'p_path': path});
      // 2. puis la livraison
      await sb.rpc('mk_driver_step', params: {
        'p_id': widget.order['id'],
        'p_step': 'delivered',
        'p_code': _code.text.trim(),
        'p_amount': num.tryParse(_amount.text.replaceAll(',', '.')),
        'p_proof': _proof,
      });
    }, done: t('s_delivered'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('d_delivered'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 12),
          TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            maxLength: 4,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 26, letterSpacing: 8, fontWeight: FontWeight.w900),
            decoration: InputDecoration(labelText: t('d_code'), counterText: ''),
          ),
          const SizedBox(height: 12),
          TextField(controller: _amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('d_amount'))),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final p = await pickAndUpload(context, bucket: 'mk-private');
              if (p != null) setState(() => _proof = p);
            },
            icon: Icon(_proof == null ? Icons.photo_camera_outlined : Icons.check_rounded),
            label: Text(t('d_photo_req')),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Text(t('sig_title'), style: const TextStyle(fontWeight: FontWeight.w800))),
            TextButton(onPressed: () { _sig.currentState?.clear(); setState(() => _signed = false); }, child: Text(t('sig_clear'))),
          ]),
          SignaturePad(key: _sig, onChanged: (v) => setState(() => _signed = v)),
          Text(t('sig_hint'), style: const TextStyle(color: cMuted, fontSize: 12)),
          const SizedBox(height: 12),
          if (_proof == null) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t('proof_needed'), style: const TextStyle(color: cMuted, fontSize: 12))),
          MainButton(t('confirm'), busy: _busy, color: cGreen, onPressed: _proof == null ? null : _go),
        ])),
      );
}
