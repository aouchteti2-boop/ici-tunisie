// Administration LENA : tableau de bord, vérification commerçants (badge, abonnement), sociétés, commandes, clients, réglages.
import 'package:flutter/material.dart';
import 'auth.dart';
import 'client.dart' show StoreScreen, ProductScreen;
import 'core.dart';
import 'launch.dart';
import 'ops.dart';
import 'grow2.dart';
import 'grow.dart';
import 'i18n.dart';
import 'orders.dart';
import 'trust.dart';
import 'batch.dart';
import 'feat4.dart';
import 'justice.dart';
import 'sellers.dart';
import 'legal.dart';
import 'lena_share.dart';
import 'pipo.dart' show Pipo;

class AdminHome extends StatefulWidget {
  const AdminHome({super.key});
  @override
  State<AdminHome> createState() => _AdminHomeState();
}

/// Centre de contrôle : recherche, chiffres du jour, « À traiter », puis toutes les sections en grandes tuiles
class _AdminHomeState extends State<AdminHome> {
  late Future<Map<String, dynamic>> _f = _load();
  final _q = TextEditingController();
  void _reload() => setState(() => _f = _load());

  /// Droits de la personne : admin = tout ; équipe = support / commandes / modération
  Set<String> get _areas => {for (final a in (AppState.i.me['staff'] as List? ?? const [])) '$a'};
  bool _can(String a) => AppState.i.me['admin'] == true || a == 'any' || _areas.contains(a);

  Future<Map<String, dynamic>> _load() async {
    final d = asMap(await sb.rpc('mk_admin_inbox'));
    if (_can('support')) {
      try {
        d['support'] = asList(await sb.rpc('mk_admin_support', params: {'p_status': 'open'})).where((x) => (x['unread'] as num? ?? 0) > 0).length;
      } catch (e, st) { logError(e, 'admin', st); }
    }
    if (AppState.i.me['admin'] == true) {
      try {
        d['ov'] = asMap(await sb.rpc('mk_admin_overview', params: {'p_days': 30}));
      } catch (e, st) { logError(e, 'admin', st); }
    }
    return d;
  }

  void _open(String title, Widget child) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(title)), body: child)));
    if (mounted) _reload();
  }

  void _search() {
    final q = _q.text.trim();
    if (q.length < 2) return;
    _open(t('ax_search_title'), AdminSearch(q: q));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final d = s.data ?? {};
          int n(String k) => (d[k] as num? ?? 0).toInt();
          final loading = s.connectionState != ConnectionState.done;
          // À traiter, trié par urgence : rouge (bloqué), orange (à valider), bleu (à suivre)
          final todo = <(IconData, String, int, Color, String, Widget, String)>[
            (Icons.hourglass_bottom_rounded, t('ax_todo_stuck_m'), n('stuck_merchant'), cRed, t('a_orders'), const _Orders(status: 'pending_merchant'), 'orders'),
            (Icons.inventory_2_rounded, t('ax_todo_stuck_a'), n('stuck_assign'), cRed, t('a_orders'), const _Orders(status: 'awaiting_assignment'), 'orders'),
            (Icons.running_with_errors_rounded, t('ax_todo_stuck_d'), n('stuck_delivery'), cRed, t('a_orders'), const _Orders(), 'orders'),
            (Icons.gavel_rounded, t('ax_todo_disputes'), n('disputes'), cRed, t('a_disputes'), const AdminDisputes(), 'support'),
            (Icons.flag_rounded, t('ax_todo_reports'), n('reports'), cRed, t('a_reports'), const AdminReports(), 'moderation'),
            (Icons.storefront_rounded, t('ax_todo_merchants'), n('merchants'), cOrange, t('a_merchants'), const _Merchants(), 'admin'),
            (Icons.local_shipping_rounded, t('ax_todo_companies'), n('companies'), cOrange, t('a_companies'), const _Companies(), 'admin'),
            (Icons.support_agent_rounded, t('ax_todo_support'), n('support'), cOrange, t('sp_admin'), const AdminSupport(), 'support'),
            (Icons.content_paste_go_rounded, t('ax_todo_requests'), n('requests'), _kBlue, t('a_requests'), const AdminRequests(), 'orders'),
            (Icons.how_to_reg_rounded, t('ax_todo_appeals'), n('appeals'), _kBlue, t('a_appeals'), const AdminAppeals(), 'admin'),
          ].where((x) => x.$3 > 0 && _can(x.$7)).toList();
          // Menu rangé en 6 groupes (au lieu de 30 tuiles). Plus d'abonnements : LENA se paie 3 DT par colis livré.
          final groups = <(String, List<(IconData, String, Widget, String, int)>)>[
            (t('ax_g_orders'), [
              (Icons.receipt_long_rounded, t('a_orders'), const _Orders(), 'orders', n('stuck_merchant') + n('stuck_assign') + n('stuck_delivery')),
              (Icons.local_shipping_rounded, t('a_companies'), const _Companies(), 'admin', n('companies')),
              (Icons.two_wheeler_rounded, t('ax_drivers'), const AdminDrivers(), 'admin', 0),
              (Icons.gavel_rounded, t('a_disputes'), const AdminDisputes(), 'support', n('disputes')),
              (Icons.content_paste_go_rounded, t('a_requests'), const AdminRequests(), 'orders', n('requests')),
            ]),
            (t('ax_g_merchants'), [
              (Icons.storefront_rounded, t('a_merchants'), const _Merchants(), 'admin', n('merchants')),
              (Icons.inventory_2_rounded, t('ax_products'), const AdminProducts(), 'moderation', 0),
              (Icons.upgrade_rounded, t('up_admin'), const AdminUpgrades(), 'moderation', 0),
              (Icons.reviews_rounded, t('rv_admin'), const AdminReviews(), 'moderation', 0),
              (Icons.category_rounded, t('ct_admin'), const AdminCategories(), 'admin', 0),
            ]),
            (t('ax_g_clients'), [
              (Icons.people_alt_rounded, t('a_customers'), const _Customers(), 'support', 0),
              (Icons.support_agent_rounded, t('sp_admin'), const AdminSupport(), 'support', n('support')),
              (Icons.how_to_reg_rounded, t('a_appeals'), const AdminAppeals(), 'admin', n('appeals')),
              (Icons.flag_rounded, t('a_reports'), const AdminReports(), 'moderation', n('reports')),
            ]),
            (t('ax_g_money'), [
              (Icons.handshake_rounded, t('ls_admin'), const AdminLenaShare(), 'admin', 0),
              (Icons.savings_rounded, t('ju_fund'), const AdminFund(), 'admin', 0),
            ]),
            (t('ax_g_content'), [
              (Icons.view_carousel_rounded, t('banners'), const AdminBanners(), 'admin', 0),
              (Icons.campaign_rounded, t('ax_broadcast'), const AdminBroadcast(), 'admin', 0),
              (Icons.gavel_rounded, t('lg_title'), const AdminLegalCommittee(), 'admin', 0),
              (Icons.gavel_rounded, t('te_admin'), const AdminTermsEditor(), 'admin', 0),
              (Icons.policy_rounded, t('lp_admin'), const AdminLegalPagesEditor(), 'admin', 0),
            ]),
            (t('ax_g_settings'), [
              (Icons.insights_rounded, t('ax_stats'), const _Dash(), 'admin', 0),
              (Icons.tune_rounded, t('a_settings'), const _Settings(), 'admin', 0),
              (Icons.tune_rounded, t('lm_admin'), const AdminLimits(), 'admin', 0),
              (Icons.groups_rounded, t('tm_admin'), const AdminStaff(), 'admin', 0),
              (Icons.sms_rounded, t('sr_admin'), const SmsInboxSettings(), 'admin', 0),
              (Icons.history_rounded, t('ax_log'), const AdminLog(), 'admin', 0),
              (Icons.bug_report_rounded, t('er_admin'), const AdminErrors(), 'admin', 0),
              (Icons.science_outlined, t('demo_title'), ListView(padding: const EdgeInsets.all(16), children: const [DemoAccounts()]), 'admin', 0),
            ]),
          ];
          Widget menu({required bool inDrawer}) => Container(
                width: 250,
                color: cNavy,
                child: SafeArea(
                  child: ListView(padding: const EdgeInsets.fromLTRB(12, 14, 12, 20), children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
                      child: Row(children: [
                        Image.asset('assets/brand/lena-mark-blanc.png', height: 26),
                        const SizedBox(width: 8),
                        Text(t('ax_title'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                      ]),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      decoration: BoxDecoration(color: _kBlue, borderRadius: BorderRadius.circular(10)),
                      child: Row(children: [
                        const Icon(Icons.dashboard_rounded, color: Colors.white, size: 18),
                        const SizedBox(width: 9),
                        Text(t('ax_g_dash'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                    for (final g in groups)
                      if (g.$2.any((x) => _can(x.$4))) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 16, 10, 6),
                          child: Text(g.$1.toUpperCase(), style: const TextStyle(color: Color(0xFF7F93B3), fontSize: 10.5, fontWeight: FontWeight.w800, letterSpacing: .8)),
                        ),
                        for (final x in g.$2.where((x) => _can(x.$4)))
                          InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () {
                              if (inDrawer) Navigator.pop(context);
                              _open(x.$2, x.$3);
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              child: Row(children: [
                                Icon(x.$1, color: const Color(0xFFC9D7EC), size: 18),
                                const SizedBox(width: 9),
                                Expanded(child: Text(x.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFFDCE6F4), fontSize: 13.5))),
                                if (x.$5 > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                    decoration: BoxDecoration(color: cOrange, borderRadius: BorderRadius.circular(20)),
                                    child: Text('${x.$5}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                                  ),
                              ]),
                            ),
                          ),
                      ],
                  ]),
                ),
              );
          final ov = asMap(d['ov']);
          Widget dashboard(bool wide) => RefreshIndicator(
                onRefresh: () async => _reload(),
                child: ListView(padding: EdgeInsets.fromLTRB(wide ? 24 : 14, 16, wide ? 24 : 14, 32), children: [
                  Row(children: [
                    Expanded(child: Text(tf('ax_hello', {'n': '${AppState.i.account['full_name'] ?? ''}'.split(' ').first}),
                        style: TextStyle(fontSize: wide ? 22 : 19, fontWeight: FontWeight.w900))),
                    if (wide) SizedBox(width: 420, child: _searchField()),
                  ]),
                  if (!wide) ...[const SizedBox(height: 10), _searchField()],
                  const SizedBox(height: 14),
                  if (loading) const LinearProgressIndicator(),
                  if (ov.isNotEmpty) ...[
                    _AdminKpis(asMap(ov['kpi'])),
                    const SizedBox(height: 12),
                  ],
                  _pair(wide,
                      ov.isNotEmpty ? _AdminCard(title: t('ax_chart_t'), side: t('ax_30d'), child: _AdminChart(asList(ov['series']))) : null,
                      _AdminCard(
                        title: t('ax_todo'),
                        side: t('ax_by_urgency'),
                        child: todo.isEmpty
                            ? Row(children: [
                                const Icon(Icons.check_circle_rounded, color: cGreen),
                                const SizedBox(width: 8),
                                Expanded(child: Text(t('ax_all_clear'), style: const TextStyle(fontWeight: FontWeight.w800))),
                              ])
                            : Column(children: [
                                for (final x in todo)
                                  InkWell(
                                    onTap: () => _open(x.$5, x.$6),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 9),
                                      child: Row(children: [
                                        Container(width: 9, height: 9, decoration: BoxDecoration(color: x.$4, shape: BoxShape.circle)),
                                        const SizedBox(width: 10),
                                        Expanded(child: Text(x.$2, style: const TextStyle(fontWeight: FontWeight.w600))),
                                        Text('${x.$3}', style: const TextStyle(fontWeight: FontWeight.w900)),
                                        const SizedBox(width: 10),
                                        Text(t('ax_see'), style: const TextStyle(color: _kBlue, fontWeight: FontWeight.w800, fontSize: 12.5)),
                                      ]),
                                    ),
                                  ),
                              ]),
                      ),
                      flexA: 16, flexB: 10),
                  if (ov.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    _triple(wide, [
                      _AdminCard(title: t('ax_pipe_t'), side: t('ax_live'), child: _AdminPipeline(asMap(ov['pipeline']))),
                      _AdminCard(title: t('a_companies'), side: t('ax_due_t'), child: _AdminCompanies(asList(ov['companies']))),
                      _AdminCard(title: t('ax_alerts_t'), side: t('ax_health'), child: _AdminAlerts(asMap(ov['alerts']), todo.where((x) => x.$4 == cRed).fold<int>(0, (a, x) => a + x.$3))),
                    ]),
                  ],
                  const SizedBox(height: 12),
                  if (AppState.i.me['admin'] == true)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                      onPressed: () => adminReportPdf(context),
                      icon: const Icon(Icons.picture_as_pdf_rounded, color: cOrange),
                      label: Text(t('rp_button')),
                    ),
                ]),
              );
          if (AppState.i.me['admin_needs_code'] == true) {
            return Scaffold(appBar: AppBar(title: Text(t('ax_title'))), body: const AdminCodeGate());
          }
          return LayoutBuilder(builder: (_, c) {
            final wide = c.maxWidth >= 1000;
            return Scaffold(
              appBar: wide ? null : AppBar(title: Text(t('ax_title')), actions: const [RoleSwitcher(light: true), AccountButton(light: true), SizedBox(width: 8)]),
              drawer: wide ? null : Drawer(backgroundColor: cNavy, child: menu(inDrawer: true)),
              body: wide
                  ? Row(children: [
                      menu(inDrawer: false),
                      Expanded(child: Column(children: [
                        Align(alignment: AlignmentDirectional.centerEnd, child: Padding(
                          padding: const EdgeInsets.fromLTRB(0, 8, 12, 0),
                          child: Row(mainAxisSize: MainAxisSize.min, children: const [RoleSwitcher(), AccountButton()]),
                        )),
                        Expanded(child: dashboard(true)),
                      ])),
                    ])
                  : dashboard(false),
            );
          });
        },
      );

  Widget _searchField() => TextField(
        controller: _q,
        textInputAction: TextInputAction.search,
        onSubmitted: (_) => _search(),
        decoration: InputDecoration(
          hintText: t('ax_search_ph'),
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: IconButton(tooltip: t('tt_search'), onPressed: _search, icon: const Icon(Icons.arrow_forward_rounded, color: cOrange)),
        ),
      );

  Widget _pair(bool wide, Widget? a, Widget b, {int flexA = 1, int flexB = 1}) {
    if (a == null) return b;
    if (!wide) return Column(children: [a, const SizedBox(height: 12), b]);
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(flex: flexA, child: a),
      const SizedBox(width: 12),
      Expanded(flex: flexB, child: b),
    ]));
  }

  Widget _triple(bool wide, List<Widget> l) {
    if (!wide) return Column(children: [for (final (i, w) in l.indexed) ...[if (i > 0) const SizedBox(height: 12), w]]);
    return IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, w) in l.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: w)],
    ]));
  }
}

// ================================================================ Tableau de bord admin (maquette du 1er janvier 2027)
const _kBlue = Color(0xFF1565D8);

class _AdminCard extends StatelessWidget {
  final String title;
  final String? side;
  final Widget child;
  const _AdminCard({required this.title, this.side, required this.child});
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
            if (side != null) Text(side!, style: const TextStyle(color: cMuted, fontSize: 11.5, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          child,
        ]),
      );
}

class _AdminKpis extends StatelessWidget {
  final Map<String, dynamic> k;
  const _AdminKpis(this.k);
  @override
  Widget build(BuildContext context) {
    int v(String x) => (k[x] as num? ?? 0).toInt();
    String trend(int a, int b) {
      if (b == 0) return a == 0 ? '—' : '▲';
      final p = ((a - b) * 100 / b).round();
      return p >= 0 ? '▲ $p %' : '▼ ${-p} %';
    }
    final cards = <(String, String, String, Color)>[
      (t('ax_k_orders'), '${v('orders_today')}', '${trend(v('orders_today'), v('orders_yday'))} ${t('ax_vs_yday')}', v('orders_today') >= v('orders_yday') ? cGreen : cRed),
      (t('ax_k_delivered'), '${v('delivered_today')}', trend(v('delivered_today'), v('delivered_yday')), v('delivered_today') >= v('delivered_yday') ? cGreen : cRed),
      (t('ax_k_lena'), money(k['lena_today'] ?? 0), tf('ax_k_lena_s', {'n': v('delivered_today')}), cGreen),
      (t('ax_k_refusal'), '${v('refusal_rate_7d')} %', t('ax_7d'), v('refusal_rate_7d') > 10 ? cRed : cGreen),
      (t('ax_k_new_m'), '${v('merchants_new_7d')}', tf('ax_k_new_m_s', {'n': v('merchants_pending')}), v('merchants_pending') > 0 ? cOrange : cGreen),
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
              Text(x.$3, style: TextStyle(color: x.$4, fontSize: 11.5, fontWeight: FontWeight.w800)),
            ]),
          ),
      ]);
    });
  }
}

class _AdminChart extends StatelessWidget {
  final List<Map<String, dynamic>> series;
  const _AdminChart(this.series);
  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return Text(t('ax_no_data'), style: const TextStyle(color: cMuted));
    double mo = 1, ml = 1;
    for (final x in series) {
      mo = mo < ((x['orders'] as num?) ?? 0) ? ((x['orders'] as num?) ?? 0).toDouble() : mo;
      ml = ml < ((x['lena'] as num?) ?? 0) ? ((x['lena'] as num?) ?? 0).toDouble() : ml;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: 160,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (i, x) in series.indexed)
            Expanded(
              child: Tooltip(
                message: '${'${x['day']}'.substring(5)} · ${x['orders']} ${t('a_k_orders')} · ${money(x['lena'] ?? 0)}',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Container(height: 110 * (((x['orders'] as num?) ?? 0) / mo) + 2,
                        decoration: BoxDecoration(color: _kBlue, borderRadius: BorderRadius.circular(3))),
                    const SizedBox(height: 2),
                    Container(height: 30 * (((x['lena'] as num?) ?? 0) / ml) + 2,
                        decoration: BoxDecoration(color: cOrange.withValues(alpha: .85), borderRadius: BorderRadius.circular(3))),
                    const SizedBox(height: 4),
                    SizedBox(height: 12, child: i % 5 == 0 || i == series.length - 1
                        ? Text('${'${x['day']}'.substring(8)}', style: const TextStyle(fontSize: 9.5, color: cMuted))
                        : null),
                  ]),
                ),
              ),
            ),
        ]),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 14, children: [
        _legend(_kBlue, t('a_k_orders')),
        _legend(cOrange, t('ax_k_lena')),
      ]),
    ]);
  }

  Widget _legend(Color c, String s) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 5),
        Text(s, style: const TextStyle(fontSize: 11.5, color: cMuted)),
      ]);
}

class _AdminPipeline extends StatelessWidget {
  final Map<String, dynamic> p;
  const _AdminPipeline(this.p);
  @override
  Widget build(BuildContext context) {
    final l = <(String, int, Color)>[
      (t('ax_p_merchant'), (p['at_merchant'] as num? ?? 0).toInt(), _kBlue),
      (t('ax_p_nocompany'), (p['no_company'] as num? ?? 0).toInt(), (p['no_company'] as num? ?? 0) > 0 ? cOrange : _kBlue),
      (t('ax_p_delivery'), (p['in_delivery'] as num? ?? 0).toInt(), _kBlue),
      (t('ax_p_delivered'), (p['delivered_today'] as num? ?? 0).toInt(), cGreen),
      (t('ax_p_refused'), (p['refused_today'] as num? ?? 0).toInt(), cRed),
    ];
    final mx = l.fold<int>(1, (a, x) => x.$2 > a ? x.$2 : a);
    return SizedBox(
      height: 170,
      child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (final x in l)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
              Container(
                width: 38,
                height: 24 + 96 * x.$2 / mx,
                alignment: Alignment.topCenter,
                padding: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(color: x.$3, borderRadius: const BorderRadius.vertical(top: Radius.circular(8), bottom: Radius.circular(4))),
                child: Text('${x.$2}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
              ),
              const SizedBox(height: 6),
              SizedBox(height: 30, child: Text(x.$1, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 10.5, color: cMuted, fontWeight: FontWeight.w700))),
            ]),
          ),
      ]),
    );
  }
}

class _AdminCompanies extends StatelessWidget {
  final List<Map<String, dynamic>> l;
  const _AdminCompanies(this.l);
  @override
  Widget build(BuildContext context) {
    if (l.isEmpty) return Text(t('ax_no_data'), style: const TextStyle(color: cMuted));
    return Column(children: [
      for (final c in l) (() {
        final due = (c['due'] as num? ?? 0).toDouble();
        final limit = (c['limit'] as num? ?? 150).toDouble();
        final days = (c['days'] as num? ?? 15).toInt();
        final since = DateTime.tryParse('${c['since'] ?? ''}');
        final late = due > 0 && since != null && DateTime.now().difference(since).inDays > days;
        final (label, fg, bg) = late
            ? (tf('ax_c_late', {'n': DateTime.now().difference(since).inDays}), cRed, const Color(0xFFFEECEC))
            : due >= limit * .8
                ? (t('ax_c_near'), const Color(0xFFC2410C), const Color(0xFFFFF1E8))
                : (t('ax_c_ok'), cGreen, const Color(0xFFE8F7EE));
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Expanded(child: Text('${c['name']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
            Text('${c['parcels'] ?? 0}', style: const TextStyle(color: cMuted)),
            const SizedBox(width: 12),
            SizedBox(width: 70, child: Text(money(due), textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800))),
            const SizedBox(width: 8),
            Pill(label, fg: fg, bg: bg),
          ]),
        );
      })(),
    ]);
  }
}

class _AdminAlerts extends StatelessWidget {
  final Map<String, dynamic> a;
  final int urgent;
  const _AdminAlerts(this.a, this.urgent);
  @override
  Widget build(BuildContext context) {
    final rows = <(Color, String)>[
      for (final m in asList(a['merchants_refusals'])) (cRed, tf('ax_a_refusals', {'m': '${m['name']}', 'n': m['n']})),
      if ((a['phones_multi_blocked'] as num? ?? 0) > 0) (cOrange, tf('ax_a_phones', {'n': a['phones_multi_blocked']})),
      if ((a['errors_today'] as num? ?? 0) > 0) (_kBlue, tf('ax_a_errors', {'n': a['errors_today']})),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (rows.isEmpty) Text(t('ax_a_none'), style: const TextStyle(color: cMuted)),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(color: r.$1, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(child: Text(r.$2)),
          ]),
        ),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: const Color(0xFFFFF4EA), borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          const Pipo('salut', size: 46, float: false),
          const SizedBox(width: 10),
          Expanded(child: Text(urgent == 0 ? t('ax_pipo_ok') : tf('ax_pipo_n', {'n': urgent}), style: const TextStyle(fontWeight: FontWeight.w700))),
        ]),
      ),
    ]);
  }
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
              if (m['kind'] == 'individual') Pill(t('sl_badge'), fg: Colors.white, bg: cOrange, icon: Icons.person_rounded),
              Text('${asMap(m['legal'])..remove('cin_path')}', style: const TextStyle(fontSize: 12)),
              if ('${asMap(m['legal'])['cin_path'] ?? ''}'.isNotEmpty)
                TextButton.icon(
                  onPressed: () async {
                    try {
                      await openUrl(await sb.storage.from('mk-private').createSignedUrl('${asMap(m['legal'])['cin_path']}', 600));
                    } catch (e) {
                      if (context.mounted) toast(context, errText(e), error: true);
                    }
                  },
                  icon: const Icon(Icons.badge_outlined),
                  label: Text(t('sl_cin_see')),
                ),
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
              const Divider(),
              MerchantChecklist(merchantId: '${m['id']}'),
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
                        suffixIcon: IconButton(tooltip: t('tt_show_pw'), onPressed: () => set(() => showPw = !showPw), icon: Icon(showPw ? Icons.visibility_off_outlined : Icons.visibility_outlined)),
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
            Fetch(
              id: 'mk_admin_uncovered:${{'p_govs': AppState.i.governorates}}',
              load: () => sb.rpc('mk_admin_uncovered', params: {'p_govs': AppState.i.governorates}),              builder: (_, f) {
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
  final String? status;
  const _Orders({this.status});
  @override
  State<_Orders> createState() => _OrdersState();
}

class _OrdersState extends State<_Orders> {
  int _shown = 20;
  final _q = TextEditingController();
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      sb.rpc('mk_admin_orders', params: {'p_status': widget.status, 'p_q': _q.text.trim().isEmpty ? null : _q.text.trim()}).then(asList);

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
              for (final o in l.take(_shown))
                Box(padding: const EdgeInsets.all(8), children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${o['number']} · ${o['customer']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${o['merchant']}${o['company'] != null ? ' → ${o['company']}' : ''} · ${when(o['created_at'])}'),
                      const SizedBox(height: 4),
                      StatusPill('${o['status']}'),
                    ]),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(money(o['total']), style: const TextStyle(fontWeight: FontWeight.w900)),
                      IconButton(
                        tooltip: t('ax_actions'),
                        icon: const Icon(Icons.more_vert_rounded),
                        onPressed: () async { if (await adminOrderActions(context, o)) setState(() => _f = _load()); },
                      ),
                    ]),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}'))),
                  ),
                ]),
            MoreButton(shown: _shown, total: l.length, onMore: () => setState(() => _shown += 20)),
          ]);
        },
      );
}

class _Customers extends StatefulWidget {
  const _Customers();
  @override
  State<_Customers> createState() => _CustomersState();
}

class _CustomersState extends State<_Customers> {
  int _shown = 20;
  final _q = TextEditingController();
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_admin_customers', params: {'p_q': _q.text.trim().isEmpty ? null : _q.text.trim()}).then(asList);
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
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('ax_customer_ph')),
            ),
            const SizedBox(height: 12),
            if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
            if (s.connectionState == ConnectionState.done && l.isEmpty) EmptyState(t('empty')),
            for (final c in l.take(_shown)) _CustomerTile(c, onChanged: () => setState(() => _f = _load())),
            MoreButton(shown: _shown, total: l.length, onMore: () => setState(() => _shown += 20)),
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
  late final _free = TextEditingController(text: '${p['free_delivery_above'] ?? 0}');
  late final _ref = TextEditingController(text: '${p['referral_reward'] ?? 5}');
  late bool _sub = p['require_subscription'] == true;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _fee, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('a_default_fee'))),
        const SizedBox(height: 10),
        TextField(controller: _free, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t('st_free_above'), helperText: t('st_free_above_hint'), suffixText: 'DT')),
        const SizedBox(height: 10),
        TextField(controller: _ref, keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: t('st_referral'), helperText: t('st_referral_hint'), suffixText: 'DT')),
        SwitchListTile(value: _sub, onChanged: (v) => setState(() => _sub = v), title: Text(t('a_require_sub'))),
        const SizedBox(height: 12),
        MainButton(t('save'), onPressed: () async {
          final np = {...p, 'default_delivery_fee': num.tryParse(_fee.text.replaceAll(',', '.')) ?? 7, 'require_subscription': _sub,
            'free_delivery_above': num.tryParse(_free.text.replaceAll(',', '.')) ?? 0, 'referral_reward': num.tryParse(_ref.text.replaceAll(',', '.')) ?? 5};
          if (await run(context, () => sb.rpc('mk_admin_settings_save', params: {'p_platform': np}), done: t('saved'))) {
            AppState.i.settings['platform'] = np;
          }
        }),
        const SizedBox(height: 16),
        const _GuardSettings(),
        const SizedBox(height: 16),
        const AdminTrustSettings(),
      ]);
}

// ================================================================ Recherche globale
class AdminSearch extends StatelessWidget {
  final String q;
  const AdminSearch({super.key, required this.q});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_admin_search:${{'p_q': q}}',
        load: () => sb.rpc('mk_admin_search', params: {'p_q': q}).then(asMap),        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final d = s.data ?? {};
          final orders = asList(d['orders']), shops = asList(d['merchants']), people = asList(d['customers']), prods = asList(d['products']), cos = asList(d['companies']);
          if (orders.isEmpty && shops.isEmpty && people.isEmpty && prods.isEmpty && cos.isEmpty) return EmptyState(t('no_match'), icon: Icons.search_off_rounded);
          return ListView(padding: const EdgeInsets.all(16), children: [
            if (orders.isNotEmpty) ...[
              SectionTitle(t('a_orders')),
              for (final o in orders)
                Box(padding: const EdgeInsets.all(6), children: [
                  ListTile(
                    title: Text('${o['number']} · ${o['customer']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Align(alignment: AlignmentDirectional.centerStart, child: StatusPill('${o['status']}')),
                    trailing: Text(money(o['total'])),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}'))),
                  ),
                ]),
            ],
            if (shops.isNotEmpty) ...[
              SectionTitle(t('a_merchants')),
              for (final m in shops)
                Box(padding: const EdgeInsets.all(6), children: [
                  ListTile(
                    leading: const Icon(Icons.storefront_rounded, color: cOrange),
                    title: Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${m['phone'] ?? ''} · ${t('st_${m['status']}')}'),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(id: '${m['id']}'))),
                  ),
                ]),
            ],
            if (people.isNotEmpty) ...[
              SectionTitle(t('a_customers')),
              for (final c in people) _CustomerTile(c),
            ],
            if (prods.isNotEmpty) ...[
              SectionTitle(t('ax_products')),
              for (final p in prods) _ProductAdminTile(p),
            ],
            if (cos.isNotEmpty) ...[
              SectionTitle(t('a_companies')),
              for (final c in cos)
                Box(padding: const EdgeInsets.all(6), children: [
                  ListTile(leading: const Icon(Icons.local_shipping_rounded, color: cBlue), title: Text('${c['name']}'), subtitle: Text(t('st_${c['status']}'))),
                ]),
            ],
          ]);
        },
      );
}

// ================================================================ Produits (modération)
class AdminProducts extends StatefulWidget {
  const AdminProducts({super.key});
  @override
  State<AdminProducts> createState() => _AdminProductsState();
}

class _AdminProductsState extends State<AdminProducts> {
  int _shown = 20;
  final _q = TextEditingController();
  bool _hidden = false;
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() =>
      sb.rpc('mk_admin_products', params: {'p_q': _q.text.trim().isEmpty ? null : _q.text.trim(), 'p_hidden': _hidden}).then(asList);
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
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: t('m_product_name')),
            ),
            SwitchListTile(contentPadding: EdgeInsets.zero, value: _hidden, title: Text(t('ax_only_hidden')),
                onChanged: (v) => setState(() { _hidden = v; _f = _load(); })),
            if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
            if (s.connectionState == ConnectionState.done && l.isEmpty) EmptyState(t('empty')),
            for (final p in l.take(_shown)) _ProductAdminTile(p, onChanged: () => setState(() => _f = _load())),
            MoreButton(shown: _shown, total: l.length, onMore: () => setState(() => _shown += 20)),
          ]);
        },
      );
}

class _ProductAdminTile extends StatelessWidget {
  final Map<String, dynamic> p;
  final VoidCallback? onChanged;
  const _ProductAdminTile(this.p, {this.onChanged});
  @override
  Widget build(BuildContext context) {
    final hidden = p['hidden'] == true;
    return Box(padding: const EdgeInsets.all(8), children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: NetImage(p['image'] as String?, width: 52, height: 52),
        title: Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text('${p['merchant'] ?? ''} · ${money(p['price'])}${(p['reports'] as num? ?? 0) > 0 ? ' · ⚑ ${p['reports']}' : ''}'),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: '${p['id']}'))),
        trailing: hidden
            ? FilledButton.tonal(
                onPressed: () async {
                  if (await run(context, () => sb.rpc('mk_admin_product_hide', params: {'p_id': p['id'], 'p_hide': false, 'p_note': null}), done: t('saved'))) onChanged?.call();
                },
                child: Text(t('ax_restore')))
            : OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: cRed),
                onPressed: () async {
                  final why = await askText(context, t('ax_hide_why'), label: t('reason'));
                  if (why == null || !context.mounted) return;
                  if (await run(context, () => sb.rpc('mk_admin_product_hide', params: {'p_id': p['id'], 'p_hide': true, 'p_note': why}), done: t('saved'))) onChanged?.call();
                },
                child: Text(t('ax_hide'))),
      ),
    ]);
  }
}

// ================================================================ Client : fiche + blocage
class _CustomerTile extends StatelessWidget {
  final Map<String, dynamic> c;
  final VoidCallback? onChanged;
  const _CustomerTile(this.c, {this.onChanged});
  @override
  Widget build(BuildContext context) {
    final blocked = c['blocked'] == true;
    return Box(padding: const EdgeInsets.all(8), color: blocked ? const Color(0xFFFEF2F2) : null, children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(blocked ? Icons.block_rounded : c['verified'] == true ? Icons.verified_user_rounded : Icons.person_outline,
            color: blocked ? cRed : c['verified'] == true ? cGreen : cMuted),
        title: Text('${c['name'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text([
          '${c['phone'] ?? ''}',
          if (c['email'] != null) '${c['email']}',
          if (c['orders'] != null) '${c['orders']} ${t('a_k_orders')} · ${c['delivered']} ${t('a_k_delivered')} · ${c['refused']} ${t('a_k_refused')}',
          if (blocked && c['blocked_reason'] != null) '⛔ ${c['blocked_reason']}',
        ].where((x) => x.isNotEmpty).join('\n')),
        trailing: PopupMenuButton<String>(
          onSelected: (v) async {
            if (v == 'call') return callPhone('${c['phone']}');
            if (v == 'wa') return openWhatsApp('${c['phone']}');
            final block = v == 'block';
            String? why;
            if (block) {
              why = await askText(context, t('ax_block_why'), label: t('reason'));
              if (why == null) return;
            }
            if (!context.mounted) return;
            if (await run(context, () => sb.rpc('mk_admin_customer_block', params: {'p_user': c['user_id'], 'p_block': block, 'p_reason': why}), done: t('saved'))) {
              onChanged?.call();
            }
          },
          itemBuilder: (_) => [
            if ('${c['phone'] ?? ''}'.isNotEmpty) PopupMenuItem(value: 'call', child: Text(t('call'))),
            if ('${c['phone'] ?? ''}'.isNotEmpty) const PopupMenuItem(value: 'wa', child: Text('WhatsApp')),
            blocked
                ? PopupMenuItem(value: 'unblock', child: Text(t('ax_unblock')))
                : PopupMenuItem(value: 'block', child: Text(t('ax_block'), style: const TextStyle(color: cRed))),
          ],
        ),
      ),
    ]);
  }
}

// ================================================================ Livreurs (toutes sociétés)
class AdminDrivers extends StatefulWidget {
  const AdminDrivers({super.key});
  @override
  State<AdminDrivers> createState() => _AdminDriversState();
}

class _AdminDriversState extends State<AdminDrivers> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_admin_drivers').then(asList);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final l = s.data ?? [];
          if (l.isEmpty) return EmptyState(t('empty'), icon: Icons.two_wheeler_rounded);
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final d in l)
              Box(padding: const EdgeInsets.all(8), children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: d['active'] == true,
                  onChanged: (v) async {
                    if (await run(context, () => sb.rpc('mk_admin_driver_toggle', params: {'p_member': d['id'], 'p_active': v, 'p_note': 'admin'}), done: t('saved'))) {
                      setState(() => _f = sb.rpc('mk_admin_drivers').then(asList));
                    }
                  },
                  title: Text('${d['name'] ?? '—'} · ${d['company']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${d['phone'] ?? ''}${d['vehicle'] != null ? ' · ${d['vehicle']}' : ''}\n'
                      '${tf('ax_driver_stats', {'c': d['current'], 'd': d['delivered'], 'f': d['failed']})}'),
                ),
              ]),
          ]);
        },
      );
}

// ================================================================ Annonces
class AdminBroadcast extends StatefulWidget {
  const AdminBroadcast({super.key});
  @override
  State<AdminBroadcast> createState() => _AdminBroadcastState();
}

class _AdminBroadcastState extends State<AdminBroadcast> {
  final _title = TextEditingController(), _body = TextEditingController();
  String _seg = 'all';
  bool _busy = false;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Box(color: cSoft, children: [Text(t('ax_broadcast_sub'))]),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in const ['all', 'clients', 'merchants', 'companies', 'drivers'])
            ChoiceChip(label: Text(t('ax_seg_$s')), selected: _seg == s, onSelected: (_) => setState(() => _seg = s)),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _title, maxLength: 80, decoration: InputDecoration(labelText: t('ax_bc_title'))),
        TextField(controller: _body, maxLength: 300, maxLines: 4, decoration: InputDecoration(labelText: t('ax_bc_body'))),
        const SizedBox(height: 8),
        MainButton(t('ax_bc_send'), busy: _busy, color: cOrange, icon: Icons.campaign_rounded, onPressed: () async {
          if (!await confirmDialog(context, tf('ax_bc_confirm', {'who': t('ax_seg_$_seg')}))) return;
          if (!mounted) return;
          setState(() => _busy = true);
          num sent = 0;
          final ok = await run(context, () async {
            sent = (await sb.rpc('mk_admin_broadcast', params: {'p_segment': _seg, 'p_title': _title.text, 'p_body': _body.text})) as num? ?? 0;
          });
          if (!mounted) return;
          setState(() => _busy = false);
          if (ok) {
            toast(context, tf('ax_bc_done', {'n': sent}));
            _title.clear();
            _body.clear();
          }
        }),
      ]);
}

// ================================================================ Historique des actions admin
class AdminLog extends StatelessWidget {
  const AdminLog({super.key});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_admin_log:${{'p_limit': 200}}',
        load: () => sb.rpc('mk_admin_log', params: {'p_limit': 200}).then(asList),        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final l = s.data ?? [];
          if (l.isEmpty) return EmptyState(t('empty'), icon: Icons.history_rounded);
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final x in l)
              ListTile(
                dense: true,
                leading: const Icon(Icons.bolt_rounded, color: cOrange),
                title: Text('${x['action']} · ${x['target_id'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${x['note'] ?? ''}\n${x['admin'] ?? ''} · ${when(x['at'])}'),
              ),
          ]);
        },
      );
}

/// Actions admin sur une commande : annuler, changer le statut, confier à une autre société
Future<bool> adminOrderActions(BuildContext context, Map<String, dynamic> o) async {
  final act = await showModalBottomSheet<String>(
    context: context,
    builder: (b) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(title: Text('${t('order')} ${o['number']}', style: const TextStyle(fontWeight: FontWeight.w900))),
        ListTile(leading: const Icon(Icons.cancel_outlined, color: cRed), title: Text(t('ax_o_cancel')), onTap: () => Navigator.pop(b, 'cancel')),
        ListTile(leading: const Icon(Icons.swap_horiz_rounded), title: Text(t('ax_o_status')), onTap: () => Navigator.pop(b, 'status')),
        ListTile(leading: const Icon(Icons.local_shipping_outlined), title: Text(t('ax_o_reassign')), onTap: () => Navigator.pop(b, 'reassign')),
      ]),
    ),
  );
  if (act == null || !context.mounted) return false;
  String? status, company;
  if (act == 'status') {
    const all = ['pending_merchant', 'accepted', 'awaiting_assignment', 'assigned_company', 'assigned_driver', 'picked_up', 'in_transit',
      'out_for_delivery', 'delivered', 'refused', 'failed', 'returning', 'returned', 'cancelled'];
    status = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (b) => SafeArea(child: ListView(shrinkWrap: true, children: [for (final s in all) ListTile(title: Text(t('s_$s')), onTap: () => Navigator.pop(b, s))])),
    );
    if (status == null) return false;
  } else if (act == 'reassign') {
    final cos = asList(await sb.rpc('mk_admin_companies')).where((c) => c['status'] == 'approved').toList();
    if (!context.mounted) return false;
    company = await showModalBottomSheet<String>(
      context: context,
      builder: (b) => SafeArea(child: ListView(shrinkWrap: true, children: [
        for (final c in cos) ListTile(leading: const Icon(Icons.local_shipping_rounded), title: Text('${c['name']}'), onTap: () => Navigator.pop(b, '${c['id']}')),
      ])),
    );
    if (company == null) return false;
  }
  if (!context.mounted) return false;
  final why = await askText(context, t('ax_o_why'), label: t('reason'));
  if (why == null || !context.mounted) return false;
  return run(context, () => sb.rpc('mk_admin_order_action', params: {'p_id': o['id'], 'p_action': act, 'p_status': status, 'p_company': company, 'p_note': why}),
      done: t('saved'));
}


/// Protection automatique : pause des boutiques avec trop de colis refusés
class _GuardSettings extends StatefulWidget {
  const _GuardSettings();
  @override
  State<_GuardSettings> createState() => _GuardSettingsState();
}

class _GuardSettingsState extends State<_GuardSettings> {
  late final g = asMap(AppState.i.settings['guard']);
  late bool _on = g['enabled'] != false;
  late final _pct = TextEditingController(text: '${g['merchant_refusal_pct'] ?? 40}');
  late final _min = TextEditingController(text: '${g['merchant_min_orders'] ?? 10}');
  @override
  Widget build(BuildContext context) => Box(children: [
        Text(t('gd_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
        Text(t('gd_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
        SwitchListTile(contentPadding: EdgeInsets.zero, value: _on, onChanged: (v) => setState(() => _on = v), title: Text(t('gd_on'))),
        Row(children: [
          Expanded(child: TextField(controller: _pct, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('gd_pct'), suffixText: '%'))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: _min, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('gd_min')))),
        ]),
        const SizedBox(height: 10),
        FilledButton(
          onPressed: () async {
            final v = {'enabled': _on, 'merchant_refusal_pct': num.tryParse(_pct.text) ?? 40, 'merchant_min_orders': int.tryParse(_min.text) ?? 10, 'days': 30};
            if (await run(context, () => sb.rpc('mk_admin_settings_set', params: {'p_key': 'guard', 'p_value': v}), done: t('saved'))) {
              AppState.i.settings['guard'] = v;
            }
          },
          child: Text(t('save')),
        ),
      ]);
}
