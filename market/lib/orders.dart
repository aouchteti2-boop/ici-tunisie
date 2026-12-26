// Fiche commande partagée par tous les rôles (client, commerçant, société, livreur, admin) + contrat d'achat.
import 'pipo.dart' show PipoOrderNote;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core.dart';
import 'offers.dart';
import 'grow2.dart';
import 'grow.dart';
import 'driver.dart';
import 'i18n.dart';
import 'trust.dart';
import 'privacy.dart' show BlockClientButton;
import 'more.dart';
import 'batch.dart';
import 'feat4.dart';

class OrderScreen extends StatefulWidget {
  final String id;
  const OrderScreen({super.key, required this.id});
  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) {
    if ('${asMap(n['data'])['order_id']}' == widget.id) _reload();
  }

  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async => asMap(await sb.rpc('mk_order', params: {'p_id': widget.id}));
  void _reload() => setState(() => _f = _load());

  Future<void> _act(Future<void> Function() f, {String? done}) async {
    if (await run(context, f, done: done ?? t('saved'))) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done && s.data == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          if (s.hasError) return Scaffold(appBar: AppBar(), body: EmptyState(errText(s.error!)));
          final o = s.data ?? {};
          if (o.isEmpty) return Scaffold(appBar: AppBar(), body: EmptyState(t('empty')));
          final viewer = '${o['viewer']}';
          final status = '${o['status']}';
          final m = asMap(o['merchant']), c = asMap(o['company']), d = asMap(o['driver']);
          final items = asList(o['items']);
          final events = asList(o['events']);
          return Scaffold(
            appBar: AppBar(title: Text('${t('order')} ${o['number']}')),
            body: RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Box(children: [
                  Row(children: [
                    StatusPill(status),
                    const Spacer(),
                    Text(when(o['created_at']), style: const TextStyle(color: cMuted, fontSize: 12)),
                  ]),
                  if ('${o['reason'] ?? ''}'.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('${t('reason')} : ${reasonText(o['reason'])}', style: const TextStyle(color: cRed, fontWeight: FontWeight.w700)),
                  ],
                ]),
                OrderProgress(status),
                if (viewer == 'client') PipoOrderNote(status: status),
                if (viewer == 'client') TrackingCard(o),
                if (const ['client', 'merchant', 'admin'].contains(viewer) && const ['picked_up', 'in_transit', 'out_for_delivery', 'returning'].contains(status))
                  LiveDriverMap(orderId: widget.id),
                PackPhotoBox(order: o, onDone: _reload),
                RefundBox(order: o, onDone: _reload),
                InvoiceButton(o),
                // Code de livraison (client seulement)
                if (viewer == 'client' && o['delivery_code'] != null && !const ['delivered', 'rejected', 'cancelled', 'returned'].contains(status))
                  Box(color: const Color(0xFFFFF3EC), children: [
                    Row(children: [
                      const Icon(Icons.key_rounded, color: cOrange),
                      const SizedBox(width: 8),
                      Text(t('delivery_code'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      const Spacer(),
                      Text('${o['delivery_code']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 28, letterSpacing: 6, color: cOrange)),
                    ]),
                    const SizedBox(height: 4),
                    Text(t('delivery_code_hint'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
                  ]),
                // Actions selon le rôle
                ..._actions(viewer, status, o),
                OrderExtras(key: ValueKey('${o['status']}${o['updated_at']}'), order: o, onChanged: _reload),
                // Articles
                Box(children: [
                  for (final it in items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(children: [
                        NetImage(it['image'] as String?, width: 52, height: 52),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${it['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('${it['qty']} × ${money(it['unit_price'])}${it['variant'] != null ? ' · ${it['variant']}' : ''}',
                                style: const TextStyle(color: cMuted, fontSize: 12.5)),
                          ]),
                        ),
                        Text(money(it['total']), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  const Divider(),
                  Row(children: [Text(t('subtotal')), const Spacer(), Text(money(o['subtotal']))]),
                  if ((o['discount'] as num? ?? 0) > 0)
                    Row(children: [Text('${t('promo_code')} ${o['promo_code'] ?? ''}', style: const TextStyle(color: cGreen)), const Spacer(),
                      Text('-${money(o['discount'])}', style: const TextStyle(color: cGreen))]),
                  Row(children: [Text(t('delivery_fee')), const Spacer(), Text(money(o['delivery_fee']))]),
                  Row(children: [
                    Text(t('total'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    const Spacer(),
                    Text(money(o['total']), style: const TextStyle(fontWeight: FontWeight.w900, color: cBlue, fontSize: 17)),
                  ]),
                  const SizedBox(height: 4),
                  Text('${t('payment')} : ${t('cod')}${o['cod_collected'] != null ? ' · ${t('c_cod_collected')} ${money(o['cod_collected'])}' : ''}',
                      style: const TextStyle(color: cMuted, fontSize: 12.5)),
                ]),
                // Parties
                Box(children: [
                  if (viewer == 'client')
                    _party(Icons.verified_user_rounded, t('merchant'), m['verified'] == true ? t('lena_seller_verified') : t('lena_seller'), null)
                  else
                    _party(Icons.storefront_rounded, t('merchant'), '${m['name']}', m['verified'] == true ? t('verified') : null,
                        phone: viewer != 'merchant' ? m['phone'] as String? : null),
                  if (viewer != 'client')
                    _party(Icons.person_rounded, t('customer'), '${o['customer_name']}', '${o['address']}, ${o['city'] ?? ''} · ${o['governorate'] ?? ''}',
                        phone: o['phone'] as String?, address: '${o['address']}, ${o['city'] ?? ''}, ${o['governorate'] ?? ''}'),
                  if (viewer == 'client')
                    _party(Icons.place_rounded, t('delivery_address'), '${o['address']}', '${o['city'] ?? ''} · ${o['governorate'] ?? ''}'),
                  if (c.isNotEmpty) _party(Icons.local_shipping_rounded, t('company'), '${c['name']}', null, phone: c['phone'] as String?),
                  if (d.isNotEmpty) _party(Icons.two_wheeler_rounded, t('driver'), '${d['name']}', null, phone: d['phone'] as String?),
                  if ('${o['instructions'] ?? ''}'.isNotEmpty) Text('${t('instructions')} : ${o['instructions']}', style: const TextStyle(color: cMuted)),
                ]),
                if (const ['client', 'merchant', 'admin'].contains(viewer)) ...[
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderChat(
                        orderId: widget.id, title: viewer == 'client' ? t('lena_seller') : '${o['customer_name']} · ${o['number']}'))),
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    label: Text(viewer == 'client' ? t('chat_merchant') : t('chat_client')),
                  ),
                  const SizedBox(height: 10),
                ],
                // Contrat
                if ((o['agreement_versions'] as num? ?? 0) > 0 && viewer != 'driver')
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AgreementScreen(orderId: widget.id))),
                    icon: const Icon(Icons.description_outlined),
                    label: Text(t('agreement_open')),
                  ),
                const SizedBox(height: 12),
                // Historique
                Box(children: [
                  Text(t('timeline'), style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  for (var i = 0; i < events.length; i++)
                    Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Column(children: [
                        Icon(Icons.circle, size: 12, color: i == events.length - 1 ? statusTone('${events[i]['status']}').$1 : cLine),
                        if (i < events.length - 1) Container(width: 2, height: 34, color: cLine),
                      ]),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(t('s_${events[i]['status']}'), style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('${when(events[i]['at'])}${'${events[i]['note'] ?? ''}'.isNotEmpty ? ' · ${reasonText(events[i]['note'])}' : ''}',
                                style: const TextStyle(color: cMuted, fontSize: 12)),
                          ]),
                        ),
                      ),
                    ]),
                ]),
              ]),
            ),
          );
        },
      );

  Widget _party(IconData icon, String role, String name, String? sub, {String? phone, String? address}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          CircleAvatar(radius: 18, backgroundColor: cSoft, child: Icon(icon, color: cBlue, size: 18)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(role, style: const TextStyle(color: cMuted, fontSize: 11.5)),
              Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
              if (sub != null && sub.trim().isNotEmpty) Text(sub, style: const TextStyle(color: cMuted, fontSize: 12.5)),
            ]),
          ),
          if (address != null) IconButton(tooltip: t('tt_map'), onPressed: () => openMaps(address), icon: const Icon(Icons.map_outlined, color: cBlue)),
          if (phone != null && phone.isNotEmpty) IconButton(tooltip: t('tt_call'), onPressed: () => callPhone(phone), icon: const Icon(Icons.call_rounded, color: cGreen)),
        ]),
      );

  List<Widget> _actions(String viewer, String status, Map<String, dynamic> o) {
    final id = widget.id;
    switch (viewer) {
      case 'client':
        if (status == 'pending_merchant' || status == 'accepted' || status == 'awaiting_assignment') {
          return [
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(foregroundColor: cRed, minimumSize: const Size.fromHeight(46)),
              onPressed: () async {
                final r = await askText(context, t('cancel_order'), label: t('reason'));
                if (r != null) _act(() => sb.rpc('mk_client_cancel', params: {'p_id': id, 'p_reason': r}));
              },
              icon: const Icon(Icons.close_rounded),
              label: Text(t('cancel_order')),
            ),
            const SizedBox(height: 12),
          ];
        }
      case 'merchant':
        if (status == 'pending_merchant') {
          return [
            if (o['guest'] == true)
              // Commande sans compte : le commerçant appelle le client avant d'accepter (comme les grands sites tunisiens)
              Box(color: const Color(0xFFFFF3EC), children: [
                Row(children: [
                  const Icon(Icons.phone_in_talk_rounded, color: cOrange),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t('gu_call_t'), style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFC2410C)))),
                ]),
                const SizedBox(height: 6),
                Text(t('gu_call_s')),
                const SizedBox(height: 10),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: cGreen, minimumSize: const Size.fromHeight(46)),
                  onPressed: () => callPhone('${o['phone'] ?? ''}'),
                  icon: const Icon(Icons.call_rounded),
                  label: Text('${t('tt_call')} ${o['phone'] ?? ''}'),
                ),
              ]),
            _Reliability(orderId: id, phone: '${o['phone'] ?? ''}', onChanged: _reload),
            Align(alignment: AlignmentDirectional.centerEnd, child: BlockClientButton(orderId: id, onDone: _reload)),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: cRed, minimumSize: const Size.fromHeight(50)),
                  onPressed: () async {
                    final r = await askText(context, t('m_reject'), label: t('m_reject_reason'));
                    if (r != null) _act(() => sb.rpc('mk_merchant_decide', params: {'p_id': id, 'p_accept': false, 'p_reason': r}));
                  },
                  icon: const Icon(Icons.close_rounded),
                  label: Text(t('m_reject')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: cGreen, minimumSize: const Size.fromHeight(50)),
                  onPressed: () => _act(() => sb.rpc('mk_merchant_decide', params: {'p_id': id, 'p_accept': true, 'p_reason': null})),
                  icon: const Icon(Icons.check_rounded),
                  label: Text(t('m_accept')),
                ),
              ),
            ]),
            const SizedBox(height: 12),
          ];
        }
        if (status == 'accepted' || status == 'awaiting_assignment') {
          return [MerchantWaitingCompany(picker: _CompanyPicker(orderId: id, onDone: _reload))];
        }
        if (o['driver_id'] == sb.auth.currentUser?.id) {
          return [DriverSteps(order: o, onDone: _reload), Align(alignment: AlignmentDirectional.centerEnd, child: LabelButton(o)), const SizedBox(height: 12)];
        }
        if (const ['assigned_company', 'assigned_driver', 'picked_up'].contains(status)) {
          return [Align(alignment: AlignmentDirectional.centerEnd, child: LabelButton(o)), const SizedBox(height: 8)];
        }
      case 'company':
        if (status == 'returning') {
          return [
            Box(color: const Color(0xFFF3E8FF), children: [
              Text(t('rt_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
              Text('${o['address']}, ${o['city'] ?? ''} · ${o['governorate'] ?? ''}', style: const TextStyle(color: cMuted)),
            ]),
            MainButton(t('rt_send_driver'), icon: Icons.assignment_return_rounded, color: const Color(0xFF7C3AED), onPressed: () async {
              final dash = asMap(await sb.rpc('mk_company_dashboard'));
              final drivers = asList(dash['drivers']).where((x) => x['active'] == true).toList();
              if (!mounted) return;
              if (drivers.isEmpty) return toast(context, t('c_no_driver'), error: true);
              final pick = await showModalBottomSheet<String>(
                context: context,
                builder: (b) => SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                    ListTile(title: Text(t('c_pick_driver'), style: const TextStyle(fontWeight: FontWeight.w900))),
                    for (final dr in drivers)
                      ListTile(leading: const Icon(Icons.two_wheeler_rounded), title: Text('${dr['name']}'), onTap: () => Navigator.pop(b, '${dr['user_id']}')),
                  ]),
                ),
              );
              if (pick != null) _act(() => sb.rpc('mk_company_return_dispatch', params: {'p_id': id, 'p_driver': pick}));
            }),
            const SizedBox(height: 12),
          ];
        }
        if (status == 'assigned_company' || status == 'assigned_driver') {
          return [
            Align(alignment: AlignmentDirectional.centerEnd, child: LabelButton(o)),
            const SizedBox(height: 8),
            MainButton(status == 'assigned_company' ? t('c_assign') : t('c_reassign'), icon: Icons.person_add_alt_1_rounded, onPressed: () async {
              final dash = asMap(await sb.rpc('mk_company_dashboard'));
              final drivers = asList(dash['drivers']).where((x) => x['active'] == true).toList();
              if (!mounted) return;
              if (drivers.isEmpty) return toast(context, t('c_no_driver'), error: true);
              final pick = await showModalBottomSheet<String>(
                context: context,
                builder: (b) => SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                    ListTile(title: Text(t('c_pick_driver'), style: const TextStyle(fontWeight: FontWeight.w900))),
                    for (final dr in drivers)
                      ListTile(
                        leading: const Icon(Icons.two_wheeler_rounded),
                        title: Text('${dr['name']}'),
                        subtitle: Text('${dr['vehicle'] ?? ''} · ${dr['current']} ${t('c_current')}'),
                        onTap: () => Navigator.pop(b, '${dr['user_id']}'),
                      ),
                  ]),
                ),
              );
              if (pick != null) _act(() => sb.rpc('mk_company_dispatch', params: {'p_id': id, 'p_driver': pick}));
            }),
            const SizedBox(height: 12),
          ];
        }
      case 'driver':
        return [DriverSteps(order: o, onDone: _reload), const SizedBox(height: 12)];
      case 'admin':
        if (o['proof_path'] != null) {
          return [
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  await openUrl(await sb.storage.from('mk-private').createSignedUrl('${o['proof_path']}', 600));
                } catch (e) {
                  if (mounted) toast(context, errText(e), error: true);
                }
              },
              icon: const Icon(Icons.photo_outlined),
              label: Text(t('proof_photo')),
            ),
            const SizedBox(height: 12),
          ];
        }
    }
    return const [];
  }
}

class _Reliability extends StatelessWidget {
  final String orderId, phone;
  final VoidCallback onChanged;
  const _Reliability({required this.orderId, required this.phone, required this.onChanged});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_client_reliability:${{'p_order': orderId}}',
        load: () => sb.rpc('mk_client_reliability', params: {'p_order': orderId}).then(asMap),        builder: (_, s) {
          final r = s.data ?? {};
          if (r.isEmpty) return const SizedBox.shrink();
          final level = '${r['level'] ?? 'new'}';
          final (Color bg, Color fg, IconData ic) = switch (level) {
            'blocked' => (const Color(0xFFFEE2E2), cRed, Icons.block_rounded),
            'risky' => (const Color(0xFFFFF3EC), cOrange, Icons.warning_amber_rounded),
            'reliable' => (const Color(0xFFEFFAF3), cGreen, Icons.verified_user_rounded),
            _ => (const Color(0xFFEFF4FB), cBlue, Icons.fiber_new_rounded),
          };
          return Box(color: bg, children: [
            Row(children: [
              Icon(ic, color: fg, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('cl_level_$level'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: fg)),
                  Text(tf('cl_level_${level}_sub', {'n': r['refusals'] ?? 0, 'l': r['limit'] ?? 3}), style: const TextStyle(fontSize: 12.5)),
                ]),
              ),
            ]),
            const SizedBox(height: 4),
            Text(t('m_client_file'), style: const TextStyle(fontWeight: FontWeight.w800, color: cMuted, fontSize: 12.5)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 6, children: [
              Pill('${r['orders']} ${t('m_k_total')}'),
              Pill('${r['delivered']} ${t('m_k_delivered')}', fg: cGreen, bg: const Color(0xFFDCFCE7)),
              Pill('${r['refused']} ${t('s_refused')}', fg: cRed, bg: const Color(0xFFFEE2E2)),
              Pill('${r['cancelled']} ${t('s_cancelled')}'),
              if (r['phone_checked'] == true) Pill('📞 ${t('phone_checked')}', fg: cGreen, bg: const Color(0xFFDCFCE7)),
            ]),
            if (r['phone_checked'] != true) ...[
              const SizedBox(height: 10),
              Text(r['first_order'] == true ? t('call_first_order') : t('call_hint'), style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Row(children: [
                Expanded(child: OutlinedButton.icon(onPressed: () => callPhone(phone), icon: const Icon(Icons.call_rounded), label: Text(t('call')))),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: () async {
                      await run(context, () => sb.rpc('mk_merchant_confirm_phone', params: {'p_order': orderId}), done: t('phone_checked'));
                      onChanged();
                    },
                    child: Text(t('phone_confirm_btn')),
                  ),
                ),
              ]),
            ],
          ]);
        },
      );
}

class _CompanyPicker extends StatefulWidget {
  final String orderId;
  final VoidCallback onDone;
  const _CompanyPicker({required this.orderId, required this.onDone});
  @override
  State<_CompanyPicker> createState() => _CompanyPickerState();
}

class _CompanyPickerState extends State<_CompanyPicker> {
  late final _f = sb.rpc('mk_companies_for', params: {'p_order': widget.orderId}).then(asList);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return Box(children: [
            Row(children: [
              Expanded(child: Text(t('m_choose_company'), style: const TextStyle(fontWeight: FontWeight.w900))),
            ]),
            const SizedBox(height: 6),
            if (s.connectionState != ConnectionState.done)
              const LinearProgressIndicator()
            else if (l.isEmpty)
              Text(t('m_no_company'), style: const TextStyle(color: cMuted))
            else
              for (final c in l)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(backgroundColor: cSoft, child: Icon(Icons.local_shipping_rounded, color: cBlue)),
                  title: Row(children: [
                    Flexible(child: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w800))),
                    if (c['preferred'] == true) ...[const SizedBox(width: 6), Pill(t('m_preferred'), fg: cOrange, bg: const Color(0xFFFEEDE6))],
                  ]),
                  subtitle: Text([
                    money(c['price']),
                    if (c['success'] != null) '${c['success']}% ${t('m_success')}',
                    '${c['delivered'] ?? 0} ${t('m_k_delivered')}',
                  ].join(' · ')),
                  trailing: FilledButton(
                    onPressed: () async {
                      if (await run(context, () => sb.rpc('mk_assign_company', params: {'p_id': widget.orderId, 'p_company': c['id']}), done: t('saved'))) {
                        widget.onDone();
                      }
                    },
                    child: Text(t('c_assign')),
                  ),
                ),
          ]);
        },
      );
}

// ------------------------------------------------------------------ Contrat d'achat
class AgreementScreen extends StatefulWidget {
  final String orderId;
  const AgreementScreen({super.key, required this.orderId});
  @override
  State<AgreementScreen> createState() => _AgreementScreenState();
}

class _AgreementScreenState extends State<AgreementScreen> {
  int? _v;
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async => asMap(await sb.rpc('mk_agreement', params: {'p_order': widget.orderId, 'p_version': _v}));

  String _plain(Map<String, dynamic> g) {
    final s = asMap(g['snapshot']);
    final cu = asMap(s['customer']), me = asMap(s['merchant']), te = asMap(s['terms']);
    final b = StringBuffer()
      ..writeln('${t('agreement')} ${g['number']} — ${tf('agreement_version', {'v': g['version']})}')
      ..writeln('${t('order')} : ${s['order_number']}')
      ..writeln('${t('merchant')} : ${me['name']} (${me['phone']})')
      ..writeln('${t('customer')} : ${cu['name']} (${cu['phone']})')
      ..writeln('${t('address')} : ${cu['address']}, ${cu['city'] ?? ''}, ${cu['governorate'] ?? ''}');
    for (final it in asList(s['items'])) {
      b.writeln('- ${it['qty']} × ${it['name']}${it['variant'] != null ? ' (${it['variant']})' : ''} = ${money(it['total'])}');
    }
    b
      ..writeln('${t('total')} : ${money(s['total'])} (${t('cod')})')
      ..writeln('${t('delivery_cond')} : ${te['delivery'] ?? ''}')
      ..writeln('${t('returns_cond')} : ${te['returns'] ?? ''}')
      ..writeln('${t('warranty')} : ${te['warranty'] ?? ''}')
      ..writeln('${t('agreement_client_ok')} : ${when(g['client_accepted_at'])}')
      ..writeln('${t('agreement_merchant_ok')} : ${g['merchant_accepted_at'] == null ? t('agreement_waiting') : when(g['merchant_accepted_at'])}')
      ..writeln(t('agreement_legal'));
    return b.toString();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final g = s.data ?? {};
          final sn = asMap(g['snapshot']);
          final cu = asMap(sn['customer']), me = asMap(sn['merchant']), te = asMap(sn['terms']);
          final versions = asList(g['versions']);
          return Scaffold(
            appBar: AppBar(title: Text(t('agreement')), actions: [
              if (g.isNotEmpty) IconButton(tooltip: t('pdf'), icon: const Icon(Icons.picture_as_pdf_outlined), onPressed: () => agreementPdf(context, g)),
              if (g.isNotEmpty)
                IconButton(
                  tooltip: t('copy_text'),
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _plain(g)));
                    toast(context, t('copied'));
                  },
                ),
            ]),
            body: s.connectionState != ConnectionState.done
                ? const Center(child: CircularProgressIndicator())
                : g.isEmpty
                    ? EmptyState(t('empty'))
                    : ListView(padding: const EdgeInsets.all(16), children: [
                        if (versions.length > 1)
                          Wrap(spacing: 6, children: [
                            for (final v in versions)
                              ChoiceChip(
                                label: Text(tf('agreement_version', {'v': v['version']})),
                                selected: g['version'] == v['version'],
                                onSelected: (_) => setState(() {
                                  _v = v['version'] as int?;
                                  _f = _load();
                                }),
                              ),
                          ]),
                        Box(children: [
                          Row(children: [
                            const Icon(Icons.description_rounded, color: cBlue, size: 30),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text('${g['number']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                                Text('${t('order')} ${sn['order_number']} · ${tf('agreement_version', {'v': g['version']})}', style: const TextStyle(color: cMuted)),
                              ]),
                            ),
                          ]),
                          const Divider(height: 24),
                          _kv(t('merchant'), '${me['name']}${me['verified'] == true ? ' · ${t('verified')}' : ''}\n${me['phone'] ?? ''} · ${me['address'] ?? ''}'),
                          _kv(t('customer'), '${cu['name']}\n${cu['phone'] ?? ''}\n${cu['address'] ?? ''}, ${cu['city'] ?? ''} · ${cu['governorate'] ?? ''}'),
                          const Divider(height: 24),
                          for (final it in asList(sn['items']))
                            _kv('${it['qty']} × ${it['name']}${it['variant'] != null ? ' (${it['variant']})' : ''}', money(it['total'])),
                          _kv(t('delivery_fee'), money(sn['delivery_fee'])),
                          _kv(t('total'), '${money(sn['total'])} · ${t('cod')}'),
                          const Divider(height: 24),
                          _kv(t('delivery_cond'), '${te['delivery'] ?? ''}'),
                          _kv(t('returns_cond'), '${te['returns'] ?? ''}'),
                          _kv(t('warranty'), '${te['warranty'] ?? ''}'),
                          const Divider(height: 24),
                          _sig(t('agreement_client_ok'), g['client_accepted_at']),
                          _sig(t('agreement_merchant_ok'), g['merchant_accepted_at']),
                        ]),
                        if ('${g['change_note'] ?? ''}'.isNotEmpty) Box(color: cSoft, children: [Text('${t('agreement_changes')} : ${g['change_note']}')]),
                        OutlinedButton.icon(onPressed: () => agreementPdf(context, g), icon: const Icon(Icons.picture_as_pdf_outlined), label: Text(t('pdf'))),
                        const SizedBox(height: 8),
                        Text(t('agreement_legal'), style: const TextStyle(color: cMuted, fontSize: 12)),
                      ]),
          );
        },
      );

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(flex: 2, child: Text(k, style: const TextStyle(color: cMuted))),
          Expanded(flex: 3, child: Text(v, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );

  Widget _sig(String label, Object? at) => Row(children: [
        Icon(at != null ? Icons.check_circle_rounded : Icons.hourglass_empty_rounded, color: at != null ? cGreen : cMuted, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(label)),
        Text(at != null ? when(at) : t('agreement_waiting'), style: const TextStyle(color: cMuted, fontSize: 12)),
      ]);
}
