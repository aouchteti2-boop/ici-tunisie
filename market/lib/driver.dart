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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('space_driver')), actions: [const HelpButton(role: 'driver'), const RoleSwitcher(light: true), const AccountButton(light: true), const SizedBox(width: 8)]),
        body: RefreshIndicator(
          onRefresh: () async => _reload(),
          child: FutureBuilder(
            future: _f,
            builder: (_, s) {
              final l = s.data ?? [];
              final cod = l.fold<num>(0, (a, o) => a + ((o['cod'] as num?) ?? 0));
              return ListView(padding: const EdgeInsets.all(16), children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(value: 'current', label: Text(t('d_current'))),
                    ButtonSegment(value: 'done', label: Text(t('d_done'))),
                    ButtonSegment(value: 'returns', label: Text(t('d_returns'))),
                  ],
                  selected: {_filter},
                  onSelectionChanged: (x) {
                    _filter = x.first;
                    _reload();
                  },
                ),
                const SizedBox(height: 12),
                if (_filter == 'current') const DriverWalletTile(),
                if (_filter == 'current') const LiveShareTile(),
                if (_filter == 'current') const DriverCashCard(),
                if (_filter == 'current' && l.isNotEmpty)
                  KpiGrid([Kpi('${l.length}', t('d_tasks'), color: cBlue), Kpi(money(cod), t('d_cod'), color: cOrange)]),
                const SizedBox(height: 12),
                if (s.connectionState != ConnectionState.done)
                  const Center(child: CircularProgressIndicator())
                else if (l.isEmpty)
                  EmptyState(t('empty'), icon: Icons.two_wheeler_outlined)
                else
                  for (var i = 0; i < l.length; i++) ...[
                    if (_filter == 'current' && (i == 0 || '${l[i - 1]['governorate']}|${l[i - 1]['city']}' != '${l[i]['governorate']}|${l[i]['city']}'))
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 8, 4, 6),
                        child: Row(children: [
                          const Icon(Icons.place_rounded, color: cOrange, size: 18),
                          const SizedBox(width: 4),
                          Text('${l[i]['governorate'] ?? ''}${'${l[i]['city'] ?? ''}'.isNotEmpty ? ' · ${l[i]['city']}' : ''}', style: const TextStyle(fontWeight: FontWeight.w900)),
                        ]),
                      ),
                    Builder(builder: (context) { final o = l[i]; return
                    Box(padding: const EdgeInsets.all(10), children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text('${o['customer']} · ${o['number']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${o['address']}, ${o['city'] ?? ''} · ${o['governorate'] ?? ''}'),
                          Text('${t('merchant')} : ${o['merchant']}', style: const TextStyle(color: cMuted, fontSize: 12)),
                          const SizedBox(height: 4),
                          StatusPill('${o['status']}'),
                        ]),
                        trailing: Text(money(o['cod']), style: const TextStyle(fontWeight: FontWeight.w900, color: cOrange)),
                        onTap: () async {
                          await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}')));
                          _reload();
                        },
                      ),
                      if (_filter == 'current') DriverQuickActions(o, onDone: _reload),
                    ]); }),
                  ],
              ]);
            },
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
