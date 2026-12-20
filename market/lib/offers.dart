// LENA – colis proposés aux sociétés de livraison : la première qui accepte prend le colis.
// Le commerçant peut aussi choisir lui-même, ou toujours confier à sa société habituelle.
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';
import 'launch.dart' show confirmDialog;

/// Société : colis disponibles à accepter
class CompanyOffers extends StatefulWidget {
  final VoidCallback onChanged;
  const CompanyOffers({super.key, required this.onChanged});
  @override
  State<CompanyOffers> createState() => _CompanyOffersState();
}

class _CompanyOffersState extends State<CompanyOffers> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) => _reload();

  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_company_offers').then(asList);
  void _reload() {
    if (mounted) setState(() => _f = _load());
  }

  Future<void> _take(Map<String, dynamic> o) async {
    if (!await confirmDialog(context, tf('of_take_confirm', {'number': o['number'], 'city': o['city'] ?? o['governorate']}))) return;
    if (!mounted) return;
    if (await run(context, () => sb.rpc('mk_company_take', params: {'p_id': o['id']}), done: t('of_taken'))) {
      _reload();
      widget.onChanged();
    } else {
      _reload();
    }
  }

  Future<void> _decline(Map<String, dynamic> o) async {
    final why = await askText(context, t('of_decline_why'), label: t('reason'));
    if (why == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_company_decline', params: {'p_id': o['id'], 'p_reason': why}))) {
      _reload();
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 110), children: [
              Box(color: cSoft, children: [
                Text(t('of_intro'), style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
              if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
              if (s.hasError) Text(errText(s.error!), style: const TextStyle(color: cRed)),
              if (s.connectionState == ConnectionState.done && !s.hasError && l.isEmpty)
                EmptyState(t('of_none'), icon: Icons.inventory_2_outlined),
              for (final o in l)
                Box(children: [
                  Row(children: [
                    const CircleAvatar(backgroundColor: Color(0xFFFFF4EC), child: Icon(Icons.inventory_2_rounded, color: cOrange)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${o['number']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                        Text(when(o['waiting_since']), style: const TextStyle(color: cMuted, fontSize: 12)),
                      ]),
                    ),
                    if (o['price'] != null) Pill(money(o['price']), fg: cGreen, bg: const Color(0xFFEAF7EF)),
                  ]),
                  const SizedBox(height: 10),
                  _line(Icons.storefront_rounded, t('of_from'), '${o['merchant']} · ${o['merchant_address'] ?? ''} ${o['merchant_governorate'] ?? ''}'),
                  _line(Icons.place_rounded, t('of_to'), '${o['city'] ?? ''}, ${o['governorate'] ?? ''}'),
                  _line(Icons.payments_rounded, t('of_cod'), '${money(o['cod'])} · ${tf('of_items', {'n': o['items'] ?? 1})}'),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(onPressed: () => _decline(o), child: Text(t('of_decline'))),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: cOrange),
                        onPressed: () => _take(o),
                        icon: const Icon(Icons.check_rounded),
                        label: Text(t('of_take')),
                      ),
                    ),
                  ]),
                ]),
            ]),
          );
        },
      );

  Widget _line(IconData i, String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(i, size: 18, color: cMuted),
          const SizedBox(width: 8),
          Text('$label : ', style: const TextStyle(color: cMuted)),
          Expanded(child: Text(value, style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      );
}

/// Commerçant : commande acceptée, en attente d'une société
class MerchantWaitingCompany extends StatefulWidget {
  final Widget picker;
  const MerchantWaitingCompany({super.key, required this.picker});
  @override
  State<MerchantWaitingCompany> createState() => _MerchantWaitingCompanyState();
}

class _MerchantWaitingCompanyState extends State<MerchantWaitingCompany> {
  bool _choose = false;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Box(color: const Color(0xFFFFF4EC), children: [
          Row(children: [
            const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: cOrange)),
            const SizedBox(width: 12),
            Expanded(child: Text(t('of_waiting'), style: const TextStyle(fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 6),
          Text(t('of_waiting_sub'), style: const TextStyle(fontSize: 12.5)),
          const SizedBox(height: 6),
          if (!_choose)
            TextButton.icon(onPressed: () => setState(() => _choose = true), icon: const Icon(Icons.local_shipping_rounded), label: Text(t('of_choose_self'))),
        ]),
        if (_choose) widget.picker,
        const SizedBox(height: 12),
      ]);
}

/// Commerçant (réglages) : société habituelle
class MerchantCompanyPref extends StatefulWidget {
  const MerchantCompanyPref({super.key});
  @override
  State<MerchantCompanyPref> createState() => _MerchantCompanyPrefState();
}

class _MerchantCompanyPrefState extends State<MerchantCompanyPref> {
  Map<String, dynamic>? _d;
  String? _sel;
  bool _always = false;

  @override
  void initState() {
    super.initState();
    sb.rpc('mk_merchant_companies').then((r) {
      if (!mounted) return;
      final d = asMap(r);
      setState(() {
        _d = d;
        _sel = d['preferred'] as String?;
        _always = d['always'] == true;
      });
    }, onError: (_) {});
  }

  Future<void> _save() => run(context, () => sb.rpc('mk_merchant_company_pref', params: {'p_company': _sel, 'p_always': _always && _sel != null}), done: t('saved'));

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    final list = asList(d['companies']);
    return Box(children: [
      Text(t('of_pref_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
      const SizedBox(height: 4),
      Text(t('of_pref_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
      const SizedBox(height: 8),
      DropdownButtonFormField<String?>(
        value: list.any((c) => c['id'] == _sel) ? _sel : null,
        isExpanded: true,
        decoration: InputDecoration(labelText: t('m_preferred_company')),
        items: [
          DropdownMenuItem<String?>(value: null, child: Text(t('of_pref_none'))),
          for (final c in list)
            DropdownMenuItem<String?>(
              value: '${c['id']}',
              child: Text('${c['name']}${c['price'] != null ? ' · ${money(c['price'])}' : ''}', overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (v) => setState(() {
          _sel = v;
          if (v == null) _always = false;
        }),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        value: _always && _sel != null,
        onChanged: _sel == null ? null : (v) => setState(() => _always = v),
        title: Text(t('of_pref_always')),
        subtitle: Text(_always && _sel != null ? t('of_pref_always_on') : t('of_pref_always_off')),
      ),
      Align(alignment: AlignmentDirectional.centerEnd, child: FilledButton(onPressed: _save, child: Text(t('save')))),
    ]);
  }
}
