// Espace société de livraison : inscription, vue d'ensemble et finance, colis à affecter, livreurs.
import 'package:flutter/material.dart';
import 'auth.dart';
import 'core.dart';
import 'wallet.dart';
import 'offers.dart';
import 'ops.dart';
import 'grow.dart';
import 'i18n.dart';
import 'orders.dart';
import 'batch.dart';
import 'bridge.dart';
import 'launch.dart' show confirmDialog;
import 'pipo.dart' show Pipo;

class CompanyHome extends StatefulWidget {
  const CompanyHome({super.key});
  @override
  State<CompanyHome> createState() => _CompanyHomeState();
}

class _CompanyHomeState extends State<CompanyHome> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) => _reload();

  // ?ptab=N : onglet de départ (captures automatiques)
  int _tab = (int.tryParse(Uri.base.queryParameters['ptab'] ?? '') ?? 0).clamp(0, 4);
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async {
    final d = asMap(await sb.rpc('mk_company_dashboard'));
    if (asMap(d['company']).isNotEmpty) {
      try {
        d['ov'] = asMap(await sb.rpc('mk_company_overview'));
      } catch (_) {}
    }
    return d;
  }

  void _reload() => setState(() => _f = _load());
  void _go(int i) => setState(() => _tab = i);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done && s.data == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final d = s.data ?? {};
          final c = asMap(d['company']);
          if (c.isEmpty) {
            return Scaffold(
              appBar: AppBar(title: Text(t('space_company'))),
              body: Center(child: EmptyState(t('company_by_lena'), icon: Icons.local_shipping_outlined)),
            );
          }
          final offers = (d['offers'] as num? ?? 0).toInt(), fresh = (asMap(d['counts'])['new'] as num? ?? 0).toInt();
          final pages = [_Overview(d: d, onReload: _reload, onGo: _go), CompanyOffers(onChanged: _reload), const _Parcels(), _Drivers(d: d, onReload: _reload), const CompanyCash()];
          return LayoutBuilder(builder: (_, bc) {
            final wide = bc.maxWidth >= 1000;
            if (wide) {
              return Scaffold(
                body: Row(children: [
                  _CoMenu(name: '${c['name']}', tab: _tab, offers: offers, fresh: fresh, onTap: _go),
                  Expanded(child: Column(children: [
                    Align(alignment: AlignmentDirectional.centerEnd, child: Padding(
                      padding: const EdgeInsets.fromLTRB(0, 8, 12, 0),
                      child: Row(mainAxisSize: MainAxisSize.min, children: const [HelpButton(role: 'company'), RoleSwitcher(), AccountButton()]),
                    )),
                    Expanded(child: pages[_tab]),
                  ])),
                ]),
              );
            }
            return Scaffold(
              appBar: AppBar(title: Text('${c['name']}'), actions: [const HelpButton(role: 'company'), const RoleSwitcher(light: true), const AccountButton(light: true), const SizedBox(width: 8)]),
              body: pages[_tab],
              bottomNavigationBar: floatingNav(context, NavigationBar(
                selectedIndex: _tab,
                onDestinationSelected: _go,
                backgroundColor: Colors.transparent,
                elevation: 0,
                height: 68,
                indicatorColor: cSoft,
                labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
                destinations: [
                  NavigationDestination(icon: const Icon(Icons.dashboard_outlined), label: t('co_home')),
                  NavigationDestination(
                    icon: Badge(isLabelVisible: offers > 0, label: Text('$offers'), backgroundColor: cOrange, child: const Icon(Icons.campaign_outlined)),
                    label: t('of_tab'),
                  ),
                  NavigationDestination(
                    icon: Badge(isLabelVisible: fresh > 0, label: Text('$fresh'), backgroundColor: cOrange, child: const Icon(Icons.inventory_2_outlined)),
                    label: t('c_parcels'),
                  ),
                  NavigationDestination(icon: const Icon(Icons.groups_outlined), label: t('c_drivers')),
                  NavigationDestination(icon: const Icon(Icons.payments_outlined), label: t('cash_tab')),
                ],
              )),
            );
          });
        },
      );
}

// ------------------------------------------------------------------ Menu à gauche (ordinateur)
class _CoMenu extends StatelessWidget {
  final String name;
  final int tab, offers, fresh;
  final ValueChanged<int> onTap;
  const _CoMenu({required this.name, required this.tab, required this.offers, required this.fresh, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final groups = <(String?, List<(IconData, String, int, int)>)>[
      (null, [(Icons.dashboard_rounded, t('co_dash'), 0, 0)]),
      (t('co_g_parcels'), [(Icons.campaign_rounded, t('co_m_offers'), 1, offers), (Icons.inventory_2_rounded, t('co_m_parcels'), 2, fresh)]),
      (t('co_g_team'), [(Icons.two_wheeler_rounded, t('c_drivers'), 3, 0)]),
      (t('co_g_money'), [(Icons.payments_rounded, t('co_m_cash'), 4, 0)]),
    ];
    return Container(
      width: 250,
      color: cNavy,
      child: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(14, 18, 14, 18), children: [
        Row(children: [
          const Icon(Icons.local_shipping_rounded, color: Colors.white, size: 22),
          const SizedBox(width: 9),
          Expanded(child: Text('LENA ${t('co_brand')}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(31, 2, 0, 16),
          child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF7F93B3), fontSize: 12)),
        ),
        for (final g in groups) ...[
          if (g.$1 != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 14, 8, 6),
              child: Text(g.$1!.toUpperCase(), style: const TextStyle(color: Color(0xFF7F93B3), fontSize: 10.5, letterSpacing: .8, fontWeight: FontWeight.w800)),
            ),
          for (final x in g.$2)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Material(
                color: tab == x.$3 ? _coBlue : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onTap(x.$3),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    child: Row(children: [
                      Icon(x.$1, color: tab == x.$3 ? Colors.white : const Color(0xFFC9D7EC), size: 18),
                      const SizedBox(width: 9),
                      Expanded(child: Text(x.$2, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: tab == x.$3 ? Colors.white : const Color(0xFFDCE6F4), fontSize: 13.5, fontWeight: tab == x.$3 ? FontWeight.w800 : FontWeight.w500))),
                      if (x.$4 > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                          decoration: BoxDecoration(color: cOrange, borderRadius: BorderRadius.circular(20)),
                          child: Text('${x.$4}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
        ],
      ])),
    );
  }
}

// ------------------------------------------------------------------ Tableau de bord (maquette du 1er janvier 2027)
const _coBlue = Color(0xFF1565D8);

class _Overview extends StatelessWidget {
  final Map<String, dynamic> d;
  final VoidCallback onReload;
  final ValueChanged<int> onGo;
  const _Overview({required this.d, required this.onReload, required this.onGo});
  @override
  Widget build(BuildContext context) {
    final c = asMap(d['company']), ov = asMap(d['ov']);
    final k = asMap(ov['kpi']), todoM = asMap(ov['todo']);
    final status = '${c['status']}';
    int n(Map m, String x) => (m[x] as num? ?? 0).toInt();
    final todo = <(String, int, Color, int)>[
      (t('co_todo_not_picked'), n(todoM, 'not_picked'), cRed, 2),
      (t('co_todo_no_driver'), n(todoM, 'no_driver'), cRed, 2),
      (t('co_todo_offers'), n(k, 'offers'), cOrange, 1),
      (t('co_todo_returning'), n(todoM, 'returning'), cOrange, 2),
    ].where((x) => x.$2 > 0).toList();
    return LayoutBuilder(builder: (_, bc) {
      final wide = bc.maxWidth >= 900;
      return RefreshIndicator(
        onRefresh: () async => onReload(),
        child: ListView(padding: EdgeInsets.fromLTRB(wide ? 24 : 14, 16, wide ? 24 : 14, 110), children: [
          if (status != 'approved')
            Box(color: status == 'rejected' || status == 'suspended' ? const Color(0xFFFEF2F2) : const Color(0xFFFFF3EC), children: [
              Text('${t('status')} : ${t('st_$status')}', style: const TextStyle(fontWeight: FontWeight.w900)),
              if ('${c['review_note'] ?? ''}'.isNotEmpty) Text('${c['review_note']}'),
              if (status == 'pending' || status == 'under_review') Text(t('c_pending'), style: const TextStyle(color: cMuted)),
            ]),
          const CompanyTermsBanner(),
          Text(tf('ax_hello', {'n': '${c['name']}'}), style: TextStyle(fontSize: wide ? 22 : 19, fontWeight: FontWeight.w900)),
          const SizedBox(height: 14),
          if (ov.isEmpty) ...[
            KpiGrid([
              Kpi('${asMap(d['counts'])['new'] ?? 0}', t('c_k_new'), color: cOrange),
              Kpi('${asMap(d['counts'])['transit'] ?? 0}', t('c_k_transit'), color: cBlue),
              Kpi('${asMap(d['counts'])['delivered'] ?? 0}', t('c_k_delivered'), color: cGreen),
            ]),
          ] else ...[
            _CoKpis(k),
            const SizedBox(height: 12),
            _pair(wide, [
              _CoCard(title: t('co_offers_t'), side: t('co_offers_s'), child: _CoOffersPreview(total: n(k, 'offers'), onGo: () => onGo(1), onChanged: onReload)),
              _CoCard(
                title: t('ax_todo'),
                side: t('ax_by_urgency'),
                child: todo.isEmpty
                    ? Row(children: [
                        const Icon(Icons.check_circle_rounded, color: cGreen),
                        const SizedBox(width: 8),
                        Expanded(child: Text(t('ax_all_clear'), style: const TextStyle(fontWeight: FontWeight.w800))),
                      ])
                    : Column(children: [for (final x in todo) _coRow(x.$3, x.$1, '${x.$2}', () => onGo(x.$4))]),
              ),
            ], flex: const [16, 10]),
            const SizedBox(height: 12),
            _pair(wide, [
              _CoCard(title: t('co_pipe_t'), side: t('ax_live'), child: _CoPipeline(asMap(ov['pipeline']))),
              _CoCard(title: t('c_drivers'), side: t('co_today'), child: _CoDrivers(asList(ov['drivers']), onGo: () => onGo(3))),
              _CoCard(title: t('co_money_t'), side: t('co_today'), child: _CoMoney(asMap(ov['money']), onGo: () => onGo(4))),
            ]),
            const SizedBox(height: 12),
            _CoCard(title: t('co_chart_t'), side: t('ax_30d'), child: _CoChart(asList(ov['series']))),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: const Color(0xFFFFF4EA), borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                const Pipo('salut', size: 46, float: false),
                const SizedBox(width: 10),
                Expanded(child: Text(n(k, 'offers') > 0 ? tf('co_pipo_offers', {'n': n(k, 'offers')}) : t('co_pipo_ok'), style: const TextStyle(fontWeight: FontWeight.w600))),
              ]),
            ),
          ],
          const SizedBox(height: 12),
          const CompanyBalances(),
          const CompanyBenefitsCard(),
        ]),
      );
    });
  }
}

Widget _coRow(Color dot, String label, String value, VoidCallback onTap) => InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 10),
          Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(width: 10),
          Text(t('ax_see'), style: const TextStyle(color: _coBlue, fontWeight: FontWeight.w800, fontSize: 12.5)),
        ]),
      ),
    );

Widget _pair(bool wide, List<Widget> l, {List<int>? flex}) {
  if (!wide) return Column(children: [for (final (i, w) in l.indexed) ...[if (i > 0) const SizedBox(height: 12), w]]);
  return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    for (final (i, w) in l.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(flex: flex == null ? 1 : flex[i], child: w)],
  ]));
}

class _CoCard extends StatelessWidget {
  final String title;
  final String? side;
  final Widget child;
  const _CoCard({required this.title, this.side, required this.child});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: const Color(0x140B1F3A)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15))),
            if (side != null) Flexible(child: Text(side!, textAlign: TextAlign.end, style: const TextStyle(color: cMuted, fontSize: 11.5, fontWeight: FontWeight.w700))),
          ]),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

class _CoKpis extends StatelessWidget {
  final Map<String, dynamic> k;
  const _CoKpis(this.k);
  @override
  Widget build(BuildContext context) {
    int v(String x) => (k[x] as num? ?? 0).toInt();
    String trend(int a, int b) {
      if (b == 0) return a == 0 ? '—' : '▲';
      final p = ((a - b) * 100 / b).round();
      return p >= 0 ? '▲ $p %' : '▼ ${-p} %';
    }
    final cards = <(String, String, String, Color)>[
      (t('co_k_offers'), '${v('offers')}', t('co_k_offers_s'), v('offers') > 0 ? cOrange : cGreen),
      (t('co_k_transit'), '${v('transit')}', tf('co_k_transit_s', {'n': v('drivers_on_road')}), cGreen),
      (t('co_k_delivered'), '${v('delivered_today')}', '${trend(v('delivered_today'), v('delivered_yday'))} ${t('ax_vs_yday')}',
          v('delivered_today') >= v('delivered_yday') ? cGreen : cRed),
      (t('co_k_gains'), money(k['gains_today'] ?? 0), tf('co_k_gains_s', {'n': v('delivered_today')}), cGreen),
      (t('co_k_refusal'), '${v('refusal_rate_7d')} %', t('ax_7d'), v('refusal_rate_7d') > 10 ? cRed : cGreen),
    ];
    return LayoutBuilder(builder: (_, c) {
      final cols = c.maxWidth >= 900 ? 5 : c.maxWidth >= 560 ? 3 : 2;
      final w = (c.maxWidth - (cols - 1) * 12) / cols;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final x in cards)
          Container(
            width: w,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0x140B1F3A))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x.$1, style: const TextStyle(color: cMuted, fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              FittedBox(fit: BoxFit.scaleDown, child: Text(x.$2, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900))),
              Text(x.$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: x.$4, fontSize: 11.5, fontWeight: FontWeight.w800)),
            ]),
          ),
      ]);
    });
  }
}

class _CoOffersPreview extends StatefulWidget {
  final int total;
  final VoidCallback onGo, onChanged;
  const _CoOffersPreview({required this.total, required this.onGo, required this.onChanged});
  @override
  State<_CoOffersPreview> createState() => _CoOffersPreviewState();
}

class _CoOffersPreviewState extends State<_CoOffersPreview> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_company_offers').then(asList);
  void _reload() {
    if (mounted) setState(() => _f = sb.rpc('mk_company_offers').then(asList));
    widget.onChanged();
  }

  Future<void> _take(Map<String, dynamic> o) async {
    if (!await confirmDialog(context, tf('of_take_confirm', {'number': o['number'], 'city': o['city'] ?? o['governorate']}))) return;
    if (!mounted) return;
    await run(context, () => sb.rpc('mk_company_take', params: {'p_id': o['id']}), done: t('of_taken'));
    _reload();
  }

  Future<void> _decline(Map<String, dynamic> o) async {
    final why = await askText(context, t('of_decline_why'), label: t('reason'));
    if (why == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_company_decline', params: {'p_id': o['id'], 'p_reason': why}))) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const LinearProgressIndicator();
          final l = s.data ?? [];
          if (l.isEmpty) return Text(t('of_none'), style: const TextStyle(color: cMuted));
          return Column(children: [
            for (final o in l.take(3))
              LayoutBuilder(builder: (_, bc) {
                final info = Row(children: [
                  Container(
                    width: 38, height: 38,
                    decoration: BoxDecoration(color: const Color(0xFFFFF1E8), borderRadius: BorderRadius.circular(10)),
                    child: const Icon(Icons.inventory_2_rounded, color: cOrange, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${o['number']} · ${o['merchant_governorate'] ?? ''} → ${o['city'] ?? o['governorate'] ?? ''}',
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    Text('${t('of_cod')} ${money(o['cod'])} · ${tf('of_items', {'n': o['items'] ?? 1})}', style: const TextStyle(color: cMuted, fontSize: 12)),
                  ])),
                ]);
                final no = OutlinedButton(
                  style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10)),
                  onPressed: () => _decline(o),
                  child: Text(t('of_decline')),
                );
                final yes = FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: cOrange, visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 10)),
                  onPressed: () => _take(o),
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: Text(t('of_take')),
                );
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: bc.maxWidth < 520
                      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          info,
                          const SizedBox(height: 8),
                          Row(children: [Expanded(child: no), const SizedBox(width: 8), Expanded(flex: 2, child: yes)]),
                        ])
                      : Row(children: [Expanded(child: info), const SizedBox(width: 6), no, const SizedBox(width: 6), yes]),
                );
              }),
            if (l.length > 3 || widget.total > 3)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(onPressed: widget.onGo, child: Text(tf('co_more', {'n': (l.length > widget.total ? l.length : widget.total) - 3}))),
              ),
          ]);
        },
      );
}

class _CoPipeline extends StatelessWidget {
  final Map<String, dynamic> p;
  const _CoPipeline(this.p);
  @override
  Widget build(BuildContext context) {
    final steps = <(String, int, Color)>[
      (t('co_p_pickup'), (p['to_pickup'] as num? ?? 0).toInt(), _coBlue),
      (t('co_p_nodriver'), (p['no_driver'] as num? ?? 0).toInt(), _coBlue),
      (t('co_p_delivery'), (p['in_delivery'] as num? ?? 0).toInt(), _coBlue),
      (t('co_p_delivered'), (p['delivered_today'] as num? ?? 0).toInt(), cGreen),
      (t('co_p_refused'), (p['refused_today'] as num? ?? 0).toInt(), cRed),
    ];
    final mx = steps.fold<int>(1, (a, x) => x.$2 > a ? x.$2 : a);
    return SizedBox(
      height: 170,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final x in steps)
          Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
            Container(
              width: 38,
              height: 24 + 96 * x.$2 / mx,
              alignment: Alignment.topCenter,
              padding: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(color: x.$3, borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(4))),
              child: Text('${x.$2}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12.5)),
            ),
            const SizedBox(height: 6),
            SizedBox(height: 30, child: Text(x.$1, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11, color: cMuted, fontWeight: FontWeight.w700))),
          ])),
      ]),
    );
  }
}

class _CoDrivers extends StatelessWidget {
  final List<Map<String, dynamic>> l;
  final VoidCallback onGo;
  const _CoDrivers(this.l, {required this.onGo});
  @override
  Widget build(BuildContext context) {
    if (l.isEmpty) return TextButton.icon(onPressed: onGo, icon: const Icon(Icons.person_add_alt_1), label: Text(t('c_add_driver')));
    String ini(String s) {
      final p = s.trim().split(RegExp(r'\s+')).where((x) => x.isNotEmpty).toList();
      if (p.isEmpty) return '?';
      return (p.length == 1 ? p[0].substring(0, p[0].length < 2 ? p[0].length : 2) : '${p[0][0]}${p[1][0]}').toUpperCase();
    }
    return Column(children: [
      for (final x in l.take(5))
        InkWell(
          onTap: onGo,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              CircleAvatar(radius: 16, backgroundColor: const Color(0xFFE8F0FD),
                  child: Text(ini('${x['name']}'), style: const TextStyle(color: _coBlue, fontWeight: FontWeight.w900, fontSize: 11.5))),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${x['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                Row(children: [
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: x['active'] == true ? cGreen : const Color(0xFFC0C8D4), shape: BoxShape.circle)),
                  const SizedBox(width: 4),
                  Flexible(child: Text(
                      x['active'] != true ? t('co_d_off') : (x['current'] as num? ?? 0) > 0 ? tf('co_d_road', {'n': x['current']}) : t('co_d_free'),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: cMuted, fontSize: 12))),
                ]),
              ])),
              Text(tf('co_d_today', {'n': x['today'] ?? 0}), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
            ]),
          ),
        ),
    ]);
  }
}

class _CoMoney extends StatelessWidget {
  final Map<String, dynamic> m;
  final VoidCallback onGo;
  const _CoMoney(this.m, {required this.onGo});
  @override
  Widget build(BuildContext context) {
    final lena = asMap(m['lena']);
    final due = (lena['due'] as num? ?? 0).toDouble(), limit = (lena['limit'] as num? ?? 150).toDouble();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [cNavy, _coBlue], begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t('co_lena_due'), style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(money(due), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
          Text(tf('co_lena_sub', {'p': money(lena['per_parcel'] ?? 3), 'l': money(limit), 'd': lena['days'] ?? 15}),
              style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 12, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(value: limit <= 0 ? 0 : (due / limit).clamp(0, 1), minHeight: 8,
                backgroundColor: Colors.white24, valueColor: const AlwaysStoppedAnimation(cOrange)),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: cOrange, visualDensity: VisualDensity.compact),
            onPressed: onGo,
            icon: const Icon(Icons.check_circle_rounded, size: 18),
            label: Text(t('co_paid_btn')),
          ),
        ]),
      ),
      const SizedBox(height: 6),
      _coRow(cOrange, t('co_cod_today'), money(m['cod_today'] ?? 0), onGo),
    ]);
  }
}

class _CoChart extends StatelessWidget {
  final List<Map<String, dynamic>> series;
  const _CoChart(this.series);
  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return Text(t('ax_no_data'), style: const TextStyle(color: cMuted));
    double mn = 1, mg = 1;
    for (final x in series) {
      final a = ((x['n'] as num?) ?? 0).toDouble(), b = ((x['gain'] as num?) ?? 0).toDouble();
      if (a > mn) mn = a;
      if (b > mg) mg = b;
    }
    Widget legend(Color c, String s) => Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 5),
          Text(s, style: const TextStyle(fontSize: 11.5, color: cMuted)),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 150,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (i, x) in series.indexed)
            Expanded(
              child: Tooltip(
                message: '${'${x['day']}'.substring(5)} · ${x['n']} ${t('co_chart_n')} · ${money(x['gain'] ?? 0)}',
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.center, children: [
                    Flexible(child: Container(height: 110 * (((x['n'] as num?) ?? 0) / mn) + 2, margin: const EdgeInsets.symmetric(horizontal: .5),
                        decoration: BoxDecoration(color: _coBlue, borderRadius: BorderRadius.circular(3)))),
                    Flexible(child: Container(height: 110 * (((x['gain'] as num?) ?? 0) / mg) * .8 + 2, margin: const EdgeInsets.symmetric(horizontal: .5),
                        decoration: BoxDecoration(color: cOrange.withValues(alpha: .85), borderRadius: BorderRadius.circular(3)))),
                  ]),
                  const SizedBox(height: 4),
                  SizedBox(height: 12, child: i % 5 == 0 || i == series.length - 1
                      ? Text('${'${x['day']}'.substring(8)}', style: const TextStyle(fontSize: 9.5, color: cMuted))
                      : null),
                ]),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 14, children: [legend(_coBlue, t('co_chart_n')), legend(cOrange, t('co_chart_gain'))]),
    ]);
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
                  Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
                    TextButton.icon(
                      onPressed: () async {
                        if (await editDriverRate(context, x)) onReload();
                      },
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(x['rate'] == null ? t('rt_set') : tf('rt_per', {'m': money(x['rate'])})),
                    ),
                    if ('${x['phone'] ?? ''}'.isNotEmpty)
                      TextButton.icon(onPressed: () => callPhone('${x['phone']}'), icon: const Icon(Icons.call_rounded), label: Text(t('call'))),
                  ]),
                ]),
            ]),
    );
  }
}
