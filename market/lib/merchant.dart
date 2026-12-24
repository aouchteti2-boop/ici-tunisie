// Espace commerçant : inscription + documents, tableau de bord, produits, commandes, boutique et conditions.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'client.dart' show catName, lbl, ProductScreen, StoreScreen;
import 'auth.dart';
import 'legal.dart' show MerchantLegalForm;
import 'core.dart';
import 'offers.dart';
import 'launch.dart';
import 'ops.dart';
import 'grow2.dart';
import 'grow.dart';
import 'i18n.dart';
import 'orders.dart';
import 'trust.dart';
import 'more.dart';
import 'batch.dart';
import 'feat4.dart';
import 'justice.dart';
import 'bridge.dart';
import 'sellers.dart';
import 'site_editor.dart' show MerchantSiteEditor, siteBase;
import 'merchant_insights.dart';
import 'collections.dart' show MerchantCollectionsScreen;
import 'studio.dart' show MerchantStudioScreen, openVisualStudio;
import 'team.dart' show MerchantTeamScreen, MemberHomeCard;
import 'automations.dart' show MerchantAutomationsScreen;
import 'developer.dart' show MerchantDeveloperScreen;
import 'lena_ai.dart' show MerchantAiScreen;
import 'actions_log.dart' show MerchantActionsScreen;
import 'questions.dart' show MerchantQuestionsScreen;

class MerchantHome extends StatefulWidget {
  const MerchantHome({super.key});
  @override
  State<MerchantHome> createState() => _MerchantHomeState();
}

class _MerchantHomeState extends State<MerchantHome> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) => _reload();

  // ?ptab=N : onglet de départ (captures automatiques)
  int _tab = (int.tryParse(Uri.base.queryParameters['ptab'] ?? '') ?? 0).clamp(0, 1);

  @override
  void initState() {
    super.initState();
    // Aperçu : ?screen=… ouvre une page de l'espace commerçant (captures automatiques)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final w = switch (Uri.base.queryParameters['screen']) {
        'product-new' => const ProductEditor() as Widget,
        'import' => const ImportPostsScreen(),
        'merchant-terms' => const MerchantTermsScreen(),
        'sms' => const SmsInboxSettings(),
        'site' => const MerchantSiteEditor(),
        'collections' => const MerchantCollectionsScreen(),
        'studio' => const MerchantStudioScreen(),
        'team' => const MerchantTeamScreen(),
        'automations' => const MerchantAutomationsScreen(),
        'developer' => const MerchantDeveloperScreen(),
        'ai' => const MerchantAiScreen(),
        'journal' => const MerchantActionsScreen(),
        'customers' => const MerchantCustomersScreen(),
        'product-stats' => const MerchantProductStatsScreen(),
        _ => null,
      };
      if (w != null && mounted) Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    });
  }
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async => asMap(await sb.rpc('mk_merchant_dashboard'));
  void _reload() => setState(() => _f = _load());

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done && s.data == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
          final d = s.data ?? {};
          final m = asMap(d['merchant']);
          if (m.isEmpty) {
            Future<void> done() async {
              await AppState.i.refresh();
              _reload();
            }
            return SellerTypeChooser(proForm: MerchantRegister(onDone: done), individualForm: IndividualRegister(onDone: done));
          }
          // Membre de l'équipe : seulement les onglets de son rôle
          final role = asMap(AppState.i.me['merchant'])['member_role'] as String?;
          if (role != null) {
            final mp = <(Widget, NavigationDestination)>[
              (MemberHomeCard(shop: '${m['name']}', role: role, counts: asMap(d['counts'])),
                  NavigationDestination(icon: const Icon(Icons.home_outlined), label: t('m_dashboard'))),
              if (role != 'orders') (const _Products(), NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), label: t('m_products'))),
              if (role != 'stock') (const _MerchantOrders(), NavigationDestination(icon: const Icon(Icons.receipt_long_outlined), label: t('m_orders'))),
            ];
            final mt = _tab.clamp(0, mp.length - 1);
            return Scaffold(
              appBar: AppBar(title: Text('${m['name']}'), actions: const [RoleSwitcher(light: true), AccountButton(light: true)]),
              body: mp[mt].$1,
              bottomNavigationBar: floatingNav(context, NavigationBar(
                selectedIndex: mt, onDestinationSelected: (i) => setState(() => _tab = i),
                backgroundColor: Colors.transparent, elevation: 0, height: 68, indicatorColor: cSoft,
                labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
                destinations: [for (final x in mp) x.$2],
              )),
            );
          }
          // Commerçant : deux choses seulement, sa page et ses produits. Les commandes à confirmer sont en haut
          // (pastille), et tous les autres outils restent rangés dans « Tous les outils ».
          final pending = (asMap(d['counts'])['pending'] as num? ?? 0).toInt();
          void openOrders() => Navigator.push(context, MaterialPageRoute(builder: (_) => Scaffold(appBar: AppBar(title: Text(t('m_orders'))), body: const _MerchantOrders())))
              .then((_) => _reload());
          void openTools() => Navigator.push(context, MaterialPageRoute(builder: (_) => _AllTools(d: d, m: m, onReload: _reload))).then((_) => _reload());
          final pages = [
            _MyPage(m: m, pending: pending, onReload: _reload, onOrders: openOrders, onTools: openTools),
            const _Products(),
          ];
          final tab = _tab.clamp(0, pages.length - 1);
          return Scaffold(
            appBar: AppBar(title: Text('${m['name']}'), actions: [
              IconButton(
                tooltip: t('m_orders'),
                onPressed: openOrders,
                icon: Badge(isLabelVisible: pending > 0, label: Text('$pending'), backgroundColor: cOrange, child: const Icon(Icons.receipt_long_outlined)),
              ),
              IconButton(tooltip: t('mp_tools'), onPressed: openTools, icon: const Icon(Icons.apps_rounded)),
              const RoleSwitcher(light: true),
              const AccountButton(light: true),
            ]),
            body: pages[tab],
            bottomNavigationBar: floatingNav(context, NavigationBar(
              selectedIndex: tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              backgroundColor: Colors.transparent,
              elevation: 0,
              height: 68,
              indicatorColor: cSoft,
              destinations: [
                NavigationDestination(icon: const Icon(Icons.web_rounded), label: t('mp_page')),
                NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), label: t('m_products')),
              ],
            )),
          );
        },
      );
}

/// Onglet « Ma page » : modifier et partager son site, les commandes à confirmer, les questions des clients.
class _MyPage extends StatelessWidget {
  final Map<String, dynamic> m;
  final int pending;
  final VoidCallback onReload, onOrders, onTools;
  const _MyPage({required this.m, required this.pending, required this.onReload, required this.onOrders, required this.onTools});

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: () async => onReload(),
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 100), children: [
          _SiteCard(m: m, onReload: onReload),
          const SizedBox(height: 12),
          if (pending > 0)
            Material(
              color: const Color(0xFFFFF1E8),
              borderRadius: BorderRadius.circular(18),
              child: ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                leading: const CircleAvatar(backgroundColor: cOrange, child: Icon(Icons.receipt_long_rounded, color: Colors.white)),
                title: Text(tf('mp_orders_wait', {'n': pending}), style: const TextStyle(fontWeight: FontWeight.w900)),
                subtitle: Text(t('mp_orders_sub')),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: onOrders,
              ),
            ),
          if (pending > 0) const SizedBox(height: 12),
          Box(padding: const EdgeInsets.symmetric(horizontal: 4), children: [
            ListTile(
              leading: const Icon(Icons.forum_rounded, color: cOrange),
              title: Text(t('sq_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(t('sq_entry_sub')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantQuestionsScreen())),
            ),
            ListTile(
              leading: const Icon(Icons.apps_rounded, color: cNavy),
              title: Text(t('mp_tools'), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(t('mp_tools_sub')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: onTools,
            ),
          ]),
        ]),
      );
}

/// « Tous les outils » : l'ancien espace complet (tableau de bord, commandes, réglages, plus), rien n'est supprimé.
class _AllTools extends StatefulWidget {
  final Map<String, dynamic> d, m;
  final VoidCallback onReload;
  const _AllTools({required this.d, required this.m, required this.onReload});
  @override
  State<_AllTools> createState() => _AllToolsState();
}

class _AllToolsState extends State<_AllTools> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    final simple = widget.m['mode'] == 'simple';
    final pages = [
      _Dashboard(d: widget.d, onReload: widget.onReload, onTab: (i) => setState(() => _tab = i)),
      const _Products(),
      const _MerchantOrders(),
      _StoreSettings(m: widget.m, onSaved: widget.onReload),
      if (!simple) const MerchantMore(),
    ];
    final tab = _tab.clamp(0, pages.length - 1);
    return Scaffold(
      appBar: AppBar(title: Text(t('mp_tools')), actions: const [HelpButton(role: 'merchant')]),
      body: pages[tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.dashboard_outlined), label: t('m_dashboard')),
          NavigationDestination(icon: const Icon(Icons.inventory_2_outlined), label: t('m_products')),
          NavigationDestination(icon: const Icon(Icons.receipt_long_outlined), label: t('m_orders')),
          NavigationDestination(icon: const Icon(Icons.storefront_outlined), label: t('m_settings')),
          if (!simple) NavigationDestination(icon: const Icon(Icons.bolt_outlined), label: t('more')),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ Inscription
class MerchantRegister extends StatefulWidget {
  final VoidCallback onDone;
  const MerchantRegister({super.key, required this.onDone});
  @override
  State<MerchantRegister> createState() => _MerchantRegisterState();
}

class _MerchantRegisterState extends State<MerchantRegister> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _phone = TextEditingController(), _email = TextEditingController(text: sb.auth.currentUser?.email ?? '');
  final _addr = TextEditingController(), _desc = TextEditingController(), _rne = TextEditingController(), _tax = TextEditingController();
  final _fb = TextEditingController(), _ig = TextEditingController(), _tk = TextEditingController(), _web = TextEditingController();
  String? _gov;
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_merchant_register', params: {
          'p_name': _name.text.trim(), 'p_phone': _phone.text.trim(), 'p_email': _email.text.trim(), 'p_address': _addr.text.trim(),
          'p_governorate': _gov, 'p_description': _desc.text.trim(),
          'p_legal': {'rne': _rne.text.trim(), 'tax_id': _tax.text.trim()},
          'p_socials': {'facebook': _fb.text.trim(), 'instagram': _ig.text.trim(), 'tiktok': _tk.text.trim(), 'website': _web.text.trim()},
        }), done: t('m_status_pending'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      await AppState.i.refresh();
      if (mounted) await claimPendingInvite(context);
      widget.onDone();
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('m_register_title'))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            Box(color: cSoft, children: [Text(t('m_register_sub'))]),
            TextFormField(controller: _name, decoration: InputDecoration(labelText: t('m_business_name')), validator: vReq),
            const SizedBox(height: 12),
            TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('phone'), prefixText: '+216 '), validator: vPhone),
            const SizedBox(height: 12),
            TextFormField(controller: _email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: t('email'))),
            const SizedBox(height: 12),
            TextFormField(controller: _addr, decoration: InputDecoration(labelText: t('address')), validator: vReq),
            const SizedBox(height: 12),
            GovernorateField(value: _gov, onChanged: (v) => setState(() => _gov = v)),
            const SizedBox(height: 12),
            TextFormField(controller: _desc, maxLines: 3, decoration: InputDecoration(labelText: t('description'))),
            const SizedBox(height: 12),
            TextFormField(controller: _rne, decoration: InputDecoration(labelText: t('m_rne'))),
            const SizedBox(height: 12),
            TextFormField(controller: _tax, decoration: InputDecoration(labelText: t('m_tax'))),
            SectionTitle(t('m_socials')),
            TextFormField(controller: _fb, decoration: const InputDecoration(labelText: 'Facebook', prefixIcon: Icon(Icons.facebook))),
            const SizedBox(height: 10),
            TextFormField(controller: _ig, decoration: const InputDecoration(labelText: 'Instagram', prefixIcon: Icon(Icons.camera_alt_outlined))),
            const SizedBox(height: 10),
            TextFormField(controller: _tk, decoration: const InputDecoration(labelText: 'TikTok', prefixIcon: Icon(Icons.music_note_outlined))),
            const SizedBox(height: 10),
            TextFormField(controller: _web, decoration: const InputDecoration(labelText: 'Site web', prefixIcon: Icon(Icons.language))),
            const SizedBox(height: 20),
            MainButton(t('m_submit'), busy: _busy, color: cOrange, onPressed: _submit, icon: Icons.send_rounded),
          ]),
        ),
      );
}

// ------------------------------------------------------------------ Tableau de bord
// Simple et clair : 1) mon site, 2) ce qui attend, 3) aujourd'hui, 4) outils rangés par thème,
// puis les chiffres détaillés et les réglages repliés (toutes les fonctions restent là).
class _Dashboard extends StatelessWidget {
  final Map<String, dynamic> d;
  final VoidCallback onReload;
  final ValueChanged<int>? onTab;
  const _Dashboard({required this.d, required this.onReload, this.onTab});

  @override
  Widget build(BuildContext context) {
    final m = asMap(d['merchant']), c = asMap(d['counts']);
    final status = '${m['status']}';
    final (fg, bg) = switch (status) {
      'approved' => (cGreen, const Color(0xFFEFFAF3)),
      'rejected' || 'suspended' => (cRed, const Color(0xFFFEF2F2)),
      _ => (const Color(0xFFC2410C), const Color(0xFFFFF3EC)),
    };
    final docs = asList(d['documents']);
    void push(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    final statusBox = Box(color: bg, children: [
      Row(children: [
        Icon(status == 'approved' ? Icons.check_circle_rounded : Icons.hourglass_top_rounded, color: fg),
        const SizedBox(width: 8),
        Expanded(child: Text(t('m_status_$status'), style: TextStyle(fontWeight: FontWeight.w900, color: fg))),
      ]),
      if ('${m['review_note'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 6), Text('${m['review_note']}')],
      const SizedBox(height: 8),
      Wrap(spacing: 6, runSpacing: 6, children: [
        Pill('${t('a_badge')} : ${t('st_${m['verification']}')}', fg: m['verification'] == 'approved' ? cGreen : cNavy),
        if (m['subscribed_until'] != null) Pill('${t('a_k_subscribed')} → ${m['subscribed_until']}'),
      ]),
    ]);
    final pending = (c['pending'] as num?) ?? 0;
    return RefreshIndicator(
      onRefresh: () async => onReload(),
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
        _SiteCard(m: m, onReload: onReload),
        const SizedBox(height: 12),
        // Ce qui demande une action (ne s'affiche que si besoin)
        const MerchantTermsBanner(),
        const MerchantCharges(),
        const InvitedRequests(),
        if (status != 'approved') statusBox,
        // Aujourd'hui : 4 chiffres, touchables
        _DashTitle(t('db_today')),
        Row(children: [
          _Stat(value: '$pending', label: t('db_to_accept'), color: pending > 0 ? cOrange : cMuted, icon: Icons.notifications_active_rounded, onTap: () => onTab?.call(2)),
          _Stat(value: '${c['delivered'] ?? 0}', label: t('m_k_delivered'), color: cGreen, icon: Icons.check_circle_rounded, onTap: () => onTab?.call(2)),
          _Stat(value: money(c['sales_30d']), label: t('db_sales30'), color: cBlue, icon: Icons.payments_rounded, small: true),
          _Stat(value: '${d['products'] ?? 0}', label: t('m_products'), color: cNavy, icon: Icons.inventory_2_rounded, onTap: () => onTab?.call(1)),
        ]),
        _DashTitle(t('db_sell')),
        _Grid([
          _Tool(Icons.add_box_rounded, cOrange, t('qa_add_product'), t('db_add_product_d'), () => push(const ProductEditor())),
          _Tool(Icons.inventory_2_rounded, cNavy, t('db_my_products'), t('db_my_products_d'), () => onTab?.call(1)),
          _Tool(Icons.receipt_long_rounded, cBlue, t('m_orders'), pending > 0 ? t('db_orders_wait').replaceAll('{n}', '$pending') : t('db_orders_d'), () => onTab?.call(2)),
          _Tool(Icons.download_rounded, const Color(0xFF7C3AED), t('db_import'), t('db_import_d'), () => push(const ImportPostsScreen())),
        ]),
        _DashTitle(t('db_site')),
        _Grid([
          _Tool(Icons.dashboard_customize_rounded, cOrange, 'LENA Studio', t('db_studio_d'), () => openVisualStudio(context)),
          _Tool(Icons.collections_bookmark_rounded, cBlue, t('co_title'), t('db_collections_d'), () => push(const MerchantCollectionsScreen())),
          _Tool(Icons.ios_share_rounded, cGreen, t('qa_share_shop'), t('db_share_d'), () => shareLink(context, 's', '${m['id']}', '${m['name']} – LENA')),
          _Tool(Icons.visibility_rounded, cNavy, t('qa_see_shop'), t('db_see_d'), () => push(StoreScreen(id: '${m['id']}'))),
        ]),
        _DashTitle(t('db_clients')),
        _Grid([
          _Tool(Icons.people_alt_rounded, cBlue, t('cu_short'), t('db_customers_d'), () => push(const MerchantCustomersScreen())),
          _Tool(Icons.query_stats_rounded, cGreen, t('ps_short'), t('db_pstats_d'), () => push(const MerchantProductStatsScreen())),
          _Tool(Icons.local_offer_rounded, cOrange, t('db_promos'), t('db_promos_d'), () => push(Scaffold(appBar: AppBar(title: Text(t('more'))), body: const MerchantMore()))),
          _Tool(Icons.sms_rounded, const Color(0xFF0E7490), t('db_sms'), t('db_sms_d'), () => push(const SmsInboxSettings())),
        ]),
        _DashTitle(t('db_tools')),
        _Grid([
          _Tool(Icons.auto_awesome_rounded, const Color(0xFF6D3BD8), 'LENA IA', t('ai_entry_sub'), () => push(const MerchantAiScreen())),
          _Tool(Icons.auto_mode_rounded, cOrange, t('au_title'), t('db_auto_d'), () => push(const MerchantAutomationsScreen())),
          _Tool(Icons.groups_rounded, cBlue, t('tm_title'), t('db_team_d'), () => push(const MerchantTeamScreen())),
          _Tool(Icons.history_rounded, cNavy, t('al_title'), t('db_journal_d'), () => push(const MerchantActionsScreen())),
          _Tool(Icons.code_rounded, cMuted, t('dv_title'), t('db_api_d'), () => push(const MerchantDeveloperScreen())),
          _Tool(Icons.apps_rounded, cMuted, t('db_all_tools'), t('db_all_tools_d'), () => push(Scaffold(appBar: AppBar(title: Text(t('more'))), body: const MerchantMore()))),
        ]),
        const SizedBox(height: 8),
        // Chiffres détaillés (repliés)
        _Fold(icon: Icons.bar_chart_rounded, title: t('db_numbers'), subtitle: t('db_numbers_d'), children: [
          KpiGrid([
            Kpi('${c['pending'] ?? 0}', t('m_k_pending'), color: cOrange),
            Kpi('${c['total'] ?? 0}', t('m_k_total')),
            Kpi('${c['delivered'] ?? 0}', t('m_k_delivered'), color: cGreen),
            Kpi('${c['returned'] ?? 0}', t('m_k_returned'), color: const Color(0xFF7C3AED)),
            Kpi('${c['rejected'] ?? 0}', t('m_k_rejected'), color: cRed),
            Kpi('${d['products'] ?? 0}', t('m_products')),
            Kpi(money(c['sales']), t('m_k_sales'), color: cBlue),
            Kpi(money(c['sales_30d']), t('m_k_sales30'), color: cBlue),
          ]),
          const SizedBox(height: 12),
          Fetch(
            id: 'mk_merchant_stats',
            load: () => sb.rpc('mk_merchant_stats').then(asMap),          builder: (_, st) {
              final x = st.data ?? {};
              if (x.isEmpty) return const Skeleton(height: 170);
              final low = asList(x['low_stock']), top = asList(x['top']);
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SalesBars(asList(x['days'])),
                if (x['acceptance'] != null)
                  Box(children: [
                    Row(children: [
                      Text(t('acceptance'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      const Spacer(),
                      Text('${x['acceptance']}%', style: TextStyle(fontWeight: FontWeight.w900, color: (x['acceptance'] as num) >= 80 ? cGreen : cOrange)),
                    ]),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: (x['acceptance'] as num) / 100, minHeight: 8, borderRadius: BorderRadius.circular(9),
                        color: (x['acceptance'] as num) >= 80 ? cGreen : cOrange, backgroundColor: cLine),
                  ]),
                if (low.isNotEmpty)
                  Box(color: const Color(0xFFFFF3EC), children: [
                    Row(children: [
                      const Icon(Icons.warning_amber_rounded, color: cOrange),
                      const SizedBox(width: 6),
                      Text(t('low_stock'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    ]),
                    for (final p in low)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: NetImage(p['image'] as String?, width: 36, height: 36, radius: 8),
                        title: Text('${p['name']}'),
                        trailing: Pill('${p['stock']}', fg: (p['stock'] as num) <= 0 ? cRed : cOrange, bg: Colors.white),
                      ),
                  ]),
                if (top.isNotEmpty)
                  Box(children: [
                    Text(t('top_products'), style: const TextStyle(fontWeight: FontWeight.w900)),
                    for (var i = 0; i < top.length; i++)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(radius: 14, backgroundColor: i == 0 ? cOrange : cSoft,
                            child: Text('${i + 1}', style: TextStyle(color: i == 0 ? Colors.white : cBlue, fontWeight: FontWeight.w900, fontSize: 12))),
                        title: Text('${top[i]['name']}'),
                        trailing: Text('${top[i]['sold']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                      ),
                  ]),
              ]);
            },
          ),
          const MerchantStatsCard(),
          const MerchantBenefitsCard(),
          const MerchantWeekly(),
          const ExportButton(),
        ]),
        // Réglages de la boutique (repliés)
        _Fold(icon: Icons.tune_rounded, title: t('db_settings'), subtitle: t('db_settings_d'), children: [
          _ModeSwitch(mode: '${m['mode'] ?? 'pro'}', onChanged: onReload),
          const SizedBox(height: 8),
          const ShopClosedBox(),
          const MerchantCompanyPref(),
          const MerchantTrustLink(),
          const UpgradeCard(),
          if (status == 'approved') statusBox,
          Box(children: [
            Text(t('m_docs'), style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            for (final x in docs) ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.description_outlined), title: Text('${x['kind']}'), subtitle: Text(when(x['at']))),
            OutlinedButton.icon(
              onPressed: () async {
                final kind = await askText(context, t('m_add_doc'), label: 'RNE, CIN, patente…');
                if (kind == null || !context.mounted) return;
                final path = await pickAndUpload(context, bucket: 'mk-private', anyFile: true);
                if (path == null || !context.mounted) return;
                if (await run(context, () => sb.rpc('mk_merchant_add_document', params: {'p_kind': kind, 'p_path': path}), done: t('saved'))) onReload();
              },
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(t('m_add_doc')),
            ),
          ]),
        ]),
      ]),
    );
  }
}

class _DashTitle extends StatelessWidget {
  final String text;
  const _DashTitle(this.text);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
      );
}

class _Stat extends StatelessWidget {
  final String value, label;
  final Color color;
  final IconData icon;
  final VoidCallback? onTap;
  final bool small;
  const _Stat({required this.value, required this.label, required this.color, required this.icon, this.onTap, this.small = false});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: Material(
            color: Theme.of(context).colorScheme.surface.withValues(alpha: .95),
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                child: Column(children: [
                  Icon(icon, color: color, size: 20),
                  const SizedBox(height: 4),
                  FittedBox(child: Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: small ? 15 : 20, color: color))),
                  const SizedBox(height: 2),
                  Text(label, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cMuted, height: 1.1)),
                ]),
              ),
            ),
          ),
        ),
      );
}

class _Tool {
  final IconData icon;
  final Color color;
  final String title, sub;
  final VoidCallback onTap;
  const _Tool(this.icon, this.color, this.title, this.sub, this.onTap);
}

/// Grille de 2 colonnes : icône, titre clair et une ligne d'explication.
class _Grid extends StatelessWidget {
  final List<_Tool> tools;
  const _Grid(this.tools);
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final cols = box.maxWidth > 640 ? 3 : 2;
        final w = (box.maxWidth - (cols - 1) * 8) / cols;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final x in tools)
            SizedBox(
              width: w,
              child: Material(
                color: Theme.of(context).colorScheme.surface.withValues(alpha: .95),
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: x.onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(width: 38, height: 38, decoration: BoxDecoration(color: x.color.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
                          child: Icon(x.icon, color: x.color, size: 21)),
                      const SizedBox(width: 10),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(x.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13.5, height: 1.15)),
                        const SizedBox(height: 3),
                        Text(x.sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: cMuted, height: 1.2)),
                      ])),
                    ]),
                  ),
                ),
              ),
            ),
        ]);
      });
}

class _Fold extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final List<Widget> children;
  const _Fold({required this.icon, required this.title, required this.subtitle, required this.children});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Material(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .95),
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            leading: Icon(icon, color: cNavy),
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
            subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
            shape: const Border(),
            collapsedShape: const Border(),
            childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      );
}

// ------------------------------------------------------------------ Produits
class _Products extends StatefulWidget {
  const _Products();
  @override
  State<_Products> createState() => _ProductsState();
}

class _ProductsState extends State<_Products> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_merchant_products').then(asList);
  void _reload() => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => ProductEditor(product: p)));
    if (ok == true) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
          FloatingActionButton.small(
            heroTag: 'csv',
            tooltip: t('csv_import'),
            backgroundColor: Theme.of(context).colorScheme.surface,
            onPressed: () => showDialog(
              context: context,
              builder: (b) => AlertDialog(
                title: Text(t('csv_import')),
                content: Text(t('csv_help')),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(b), child: Text(t('cancel'))),
                  FilledButton(onPressed: () {
                    Navigator.pop(b);
                    importCsv(context, _reload);
                  }, child: Text(t('choose_file'))),
                ],
              ),
            ),
            child: const Icon(Icons.upload_file_rounded, color: cBlue),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.small(
            heroTag: 'posts',
            tooltip: t('ip_title'),
            backgroundColor: Theme.of(context).colorScheme.surface,
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const ImportPostsScreen()));
              _reload();
            },
            child: const Icon(Icons.dynamic_feed_rounded, color: cOrange),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(heroTag: 'new', onPressed: _edit, icon: const Icon(Icons.add), label: Text(t('m_new_product'))),
        ]),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final l = s.data ?? [];
            if (l.isEmpty) return EmptyState(t('empty'), icon: Icons.inventory_2_outlined);
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              for (final p in l)
                Box(padding: const EdgeInsets.all(8), children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: NetImage((p['images'] as List?)?.firstOrNull as String?, width: 56, height: 56),
                    title: Text('${p['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${money(p['price'])} · ${t('m_stock')} ${p['stock']}${p['active'] == true ? '' : ' · ⏸'}'),
                    onTap: () => _edit(p),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(
                      tooltip: t('quick_edit'),
                      icon: const Icon(Icons.price_change_outlined, color: cOrange),
                      onPressed: () async { if (await quickEditProduct(context, p)) _reload(); },
                    ),
                    PopupMenuButton<String>(
                      onSelected: (v) async {
                        if (v == 'view') {
                          Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: '${p['id']}')));
                        } else if (v == 'del') {
                          if (await run(context, () => sb.rpc('mk_product_delete', params: {'p_id': p['id']}), done: t('saved'))) _reload();
                        }
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'view', child: Text(t('see_all'))),
                        PopupMenuItem(value: 'del', child: Text(t('delete'), style: const TextStyle(color: cRed))),
                      ],
                    ),
                    ]),
                  ),
                ]),
            ]);
          },
        ),
      );
}

class ProductEditor extends StatefulWidget {
  final Map<String, dynamic>? product;
  const ProductEditor({super.key, this.product});
  @override
  State<ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<ProductEditor> {
  final _form = GlobalKey<FormState>();
  late final p = widget.product ?? {};
  late final _name = TextEditingController(text: '${p['name'] ?? ''}');
  late final _desc = TextEditingController(text: '${p['description'] ?? ''}');
  late final _price = TextEditingController(text: '${p['price'] ?? ''}');
  late final _old = TextEditingController(text: '${p['old_price'] ?? ''}');
  late final _stock = TextEditingController(text: '${p['stock'] ?? 1}');
  late final _guide = TextEditingController(text: '${p['size_guide'] ?? ''}');
  late String _cond = '${p['condition'] ?? (isIndividualSeller ? 'good' : 'new')}';
  late final _defects = TextEditingController(text: '${p['defects'] ?? ''}');
  late final _specs = TextEditingController(text: [for (final s in asList(p['specs'])) if (s['id'] == null) '${s['k']}: ${s['v']}'].join('\n'));
  // Champs de la fiche (selon la catégorie)
  final Map<String, TextEditingController> _fv = {};
  TextEditingController _field(Map f) => _fv.putIfAbsent('${f['k']}', () {
        final s = asList(p['specs']).where((s) => s['id'] == f['k'] || '${s['k']}'.trim().toLowerCase() == '${f['fr']}'.toLowerCase()).firstOrNull;
        return TextEditingController(text: '${s?['v'] ?? ''}');
      });
  Map<String, dynamic> get _catRow => _cats.where((c) => c['id'] == _cat).firstOrNull ?? const {};
  List<Map<String, dynamic>> get _fields => asList(_catRow['fields']);
  late final _vars = TextEditingController(
      text: [for (final v in asList(p['variants'])) '${v['label']}${v['price'] != null ? ' = ${v['price']}' : ''}'].join('\n'));
  late final List<String> _imgs = [for (final x in (p['images'] as List? ?? const [])) '$x'];
  // Stock et photo par variante (facultatif)
  late final Map<String, TextEditingController> _vStock = {
    for (final v in asList(p['variants'])) '${v['label']}': TextEditingController(text: v['stock'] == null ? '' : '${v['stock']}')
  };
  late final Map<String, String> _vImg = {
    for (final v in asList(p['variants'])) if ('${v['image'] ?? ''}'.isNotEmpty) '${v['label']}': '${v['image']}'
  };
  List<String> get _labels => [
        for (final line in _vars.text.split('\n'))
          if (line.trim().isNotEmpty) (line.contains('=') ? line.substring(0, line.indexOf('=')) : line).trim()
      ];
  late int? _cat = p['category_id'] as int?;
  late bool _active = p['active'] != false;
  List<Map<String, dynamic>> _cats = [];
  bool _busy = false;
  List<String> _colors = const [];

  @override
  void initState() {
    super.initState();
    sb.rpc('mk_home').then((d) => mounted ? setState(() => _cats = asList(asMap(d)['categories'])) : null).catchError((_) => null);
  }

  num? _num(String s) => num.tryParse(s.trim().replaceAll(',', '.'));

  /// Remplit le formulaire depuis un post Facebook / Instagram / TikTok ou une page produit
  Future<void> _import() async {
    final url = await askText(context, t('import_link'), label: 'https://…');
    if (url == null || !mounted) return;
    setState(() => _busy = true);
    final d = await readLink(context, url);
    if (d != null) {
      final img = await uploadDataImage(d['image'] as String?);
      final cur = '${d['currency'] ?? ''}'.toUpperCase();
      List<String> strs(Object? v) => v is List ? [for (final x in v) '$x'.trim()].where((x) => x.isNotEmpty).toList() : const [];
      final sizes = strs(d['sizes']), colors = [...strs(d['colors']), ...strs(d['other_colors'])];
      setState(() {
        final title = '${d['title'] ?? ''}'.trim();
        if (title.isNotEmpty) _name.text = title.length > 120 ? title.substring(0, 120) : title;
        if (d['price'] is num && (cur.isEmpty || cur == 'TND' || cur == 'DT')) _price.text = '${d['price']}';
        final text = '${d['text'] ?? ''}'.trim();
        if (text.isNotEmpty && _desc.text.isEmpty) _desc.text = text.length > 1500 ? text.substring(0, 1500) : text;
        if (_vars.text.trim().isEmpty && (sizes.isNotEmpty || colors.isNotEmpty)) {
          _vars.text = [
            for (final s in sizes.isEmpty ? [''] : sizes)
              for (final c in colors.isEmpty ? [''] : colors) [s, c].where((x) => x.isNotEmpty).join(' / ')
          ].take(30).join('\n');
        }
        if (img != null && _imgs.length < 8) _imgs.add(img);
      });
      if (mounted) toast(context, t('import_done'));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final specs = [
      for (final f in _fields)
        if (_field(f).text.trim().isNotEmpty) {'id': '${f['k']}', 'k': '${f['fr']}', 'v': _field(f).text.trim()},
      for (final line in _specs.text.split('\n'))
        if (line.contains(':')) {'k': line.substring(0, line.indexOf(':')).trim(), 'v': line.substring(line.indexOf(':') + 1).trim()}
    ];
    final minPhotos = (_catRow['min_photos'] as num?)?.toInt() ?? 2;
    if (_active && _imgs.length < minPhotos) {
      toast(context, tf('ps_photos', {'n': minPhotos}), error: true);
      return;
    }
    final variants = [
      for (final line in _vars.text.split('\n'))
        if (line.trim().isNotEmpty)
          () {
            final label = (line.contains('=') ? line.substring(0, line.indexOf('=')) : line).trim();
            final st = int.tryParse(_vStock[label]?.text.trim() ?? '');
            return {
              'label': label,
              'price': line.contains('=') ? _num(line.substring(line.indexOf('=') + 1)) : null,
              if (st != null) 'stock': st,
              if (_vImg[label] != null) 'image': _vImg[label],
            };
          }()
    ];
    setState(() => _busy = true);
    final ok = await run(context, () async {
      final pid = await sb.rpc('mk_product_save', params: {
          'p_id': p['id'], 'p_name': _name.text.trim(), 'p_description': _desc.text.trim(), 'p_category': _cat,
          'p_price': _num(_price.text), 'p_old_price': _old.text.trim().isEmpty ? null : _num(_old.text),
          'p_stock': int.tryParse(_stock.text.trim()) ?? 0, 'p_images': _imgs,
          'p_specs': jsonDecode(jsonEncode(specs)), 'p_variants': jsonDecode(jsonEncode(variants)), 'p_active': _active,
        });
      if (_cond != '${p['condition'] ?? ''}' || _defects.text.trim() != '${p['defects'] ?? ''}'.trim()) {
        await sb.rpc('mk_product_condition', params: {'p_id': pid, 'p_condition': _cond, 'p_defects': _defects.text});
      }
      if (_guide.text.trim() != '${p['size_guide'] ?? ''}'.trim()) {
        try {
          await sb.rpc('mk_product_size_guide', params: {'p_id': pid, 'p_guide': _guide.text});
        } catch (e, st) { logError(e, 'merchant', st); }
      }
    }, done: t('saved'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(p.isEmpty ? t('m_new_product') : t('edit'))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (p.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  onPressed: _busy ? null : _import,
                  icon: const Icon(Icons.download_rounded),
                  label: Text(t('import_link')),
                ),
              ),
            Text('${t('m_photos')} (${_imgs.length} / ${tf('ps_min', {'n': (_catRow['min_photos'] as num?)?.toInt() ?? 2})})', style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            SizedBox(
              height: 92,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                for (final x in _imgs)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Stack(children: [
                      NetImage(x, width: 92, height: 92),
                      PositionedDirectional(
                        top: 2, end: 2,
                        child: InkWell(
                          onTap: () => setState(() => _imgs.remove(x)),
                          child: const CircleAvatar(radius: 12, backgroundColor: Colors.white, child: Icon(Icons.close, size: 14, color: cRed)),
                        ),
                      ),
                    ]),
                  ),
                if (_imgs.length < 8)
                  InkWell(
                    onTap: () async {
                      final path = await pickAndUpload(context);
                      if (path != null) setState(() => _imgs.add(path));
                      final bytes = lastPickedImage;
                      if (path != null && bytes != null) {
                        final cs = await guessColors(bytes);
                        if (mounted && cs.isNotEmpty) setState(() => _colors = cs);
                      }
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      width: 92, height: 92,
                      decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(14), border: Border.all(color: cBlue)),
                      child: const Icon(Icons.add_a_photo_outlined, color: cBlue),
                    ),
                  ),
              ]),
            ),
            if (_colors.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(18)),
                child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  Text(t('color_detected'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  for (final c in _colors)
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 16),
                      label: Text(c),
                      onPressed: () => setState(() {
                        final lines = _vars.text.split('\n').where((x) => x.trim().isNotEmpty).toList();
                        if (!lines.contains(c)) lines.add(c);
                        _vars.text = lines.join('\n');
                        _colors = _colors.where((x) => x != c).toList();
                      }),
                    ),
                ]),
              ),
            const SizedBox(height: 16),
            TextFormField(controller: _name, decoration: InputDecoration(labelText: t('m_product_name')), validator: vReq),
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _cats.any((c) => c['id'] == _cat) ? _cat : null,
              isExpanded: true,
              decoration: InputDecoration(labelText: t('m_category')),
              items: [for (final c in _cats) DropdownMenuItem(value: c['id'] as int, child: Text(catName(c)))],
              onChanged: (v) => setState(() => _cat = v),
            ),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: TextFormField(
                  controller: _price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: t('m_price'), suffixText: t('tnd')),
                  validator: (v) => (_num(v ?? '') ?? 0) > 0 ? null : t('required'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(
                  controller: _old,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: t('m_old_price'), suffixText: t('tnd')),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            TextFormField(controller: _stock, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('m_stock'))),
            const SizedBox(height: 12),
            TextFormField(
              controller: _desc,
              maxLines: 5,
              decoration: InputDecoration(labelText: '${t('description')} *', helperText: t('ps_desc_hint'), helperMaxLines: 3),
              validator: (v) {
                final min = (_catRow['min_desc'] as num?)?.toInt() ?? 30;
                return !_active || (v ?? '').trim().length >= min ? null : tf('ps_desc_min', {'n': min});
              },
            ),
            if (_fields.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(t('ps_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text(t('ps_sub'), style: const TextStyle(color: cMuted, fontSize: 12)),
                  const SizedBox(height: 8),
                  for (final f in _fields)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextFormField(
                        controller: _field(f),
                        decoration: InputDecoration(labelText: '${lbl(f)}${f['req'] == true ? ' *' : ''}', isDense: true),
                        validator: (v) => !_active || f['req'] != true || (v ?? '').trim().isNotEmpty ? null : t('required'),
                      ),
                    ),
                  if (asList(_catRow['checks']).isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(t('ps_checks'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                    for (final c in asList(_catRow['checks'])) Text('• ${lbl(asMap(c))}', style: const TextStyle(color: cMuted, fontSize: 12.5)),
                  ],
                ]),
              ),
            ],
            const SizedBox(height: 12),
            TextFormField(controller: _vars, maxLines: 4, onChanged: (_) => setState(() {}),
                decoration: InputDecoration(labelText: t('variants'), helperText: t('m_variants_hint'), helperMaxLines: 2)),
            if (_labels.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(18)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(t('vs_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text(t('vs_sub'), style: const TextStyle(color: cMuted, fontSize: 12)),
                  const SizedBox(height: 8),
                  for (final l in _labels)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () async {
                            final path = await pickAndUpload(context);
                            if (path != null) setState(() => _vImg[l] = path);
                          },
                          child: _vImg[l] != null
                              ? NetImage(_vImg[l], width: 46, height: 46)
                              : Container(width: 46, height: 46,
                                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: cLine)),
                                  child: const Icon(Icons.add_a_photo_outlined, size: 20, color: cBlue)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(l, style: const TextStyle(fontWeight: FontWeight.w800))),
                        SizedBox(
                          width: 92,
                          child: TextField(
                            controller: _vStock.putIfAbsent(l, () => TextEditingController()),
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: t('m_stock'), isDense: true),
                          ),
                        ),
                      ]),
                    ),
                ]),
              ),
            const SizedBox(height: 12),
            TextFormField(controller: _specs, maxLines: 4, decoration: InputDecoration(labelText: t('ps_more'), helperText: t('m_specs_hint'), helperMaxLines: 2)),
            const SizedBox(height: 12),
            ConditionPicker(value: _cond, defects: _defects, onChanged: (v) => setState(() => _cond = v)),
            TextFormField(controller: _guide, maxLines: 5, decoration: InputDecoration(labelText: t('size_guide'), helperText: t('size_guide_hint'), helperMaxLines: 3)),
            SwitchListTile(value: _active, onChanged: (v) => setState(() => _active = v), title: Text(t('m_active'))),
            const SizedBox(height: 8),
            MainButton(t('save'), busy: _busy, onPressed: _save),
          ]),
        ),
      );
}

// ------------------------------------------------------------------ Commandes reçues
class _MerchantOrders extends StatefulWidget {
  const _MerchantOrders();
  @override
  State<_MerchantOrders> createState() => _MerchantOrdersState();
}

class _MerchantOrdersState extends State<_MerchantOrders> with AutoReload {
  int _shown = 20;
  @override
  void onEvent(Map<String, dynamic> n) => _reload();

  String _filter = 'pending';
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_merchant_orders', params: {'p_filter': _filter}).then(asList);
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
                for (final f in const [('pending', 'm_k_pending'), ('active', 'f_current'), ('done', 'f_done'), ('returns', 'f_returns'), ('all', 'see_all')])
                  ChoiceChip(label: Text(t(f.$2)), selected: _filter == f.$1, onSelected: (_) {
                    _filter = f.$1;
                    _reload();
                  }),
              ]),
              const SizedBox(height: 12),
              if (_filter == 'active' && l.any((o) => const ['awaiting_assignment', 'assigned_company', 'assigned_driver'].contains('${o['status']}')))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                    onPressed: () => parcelLabelsPdf(context, [
                      for (final o in l)
                        if (const ['awaiting_assignment', 'assigned_company', 'assigned_driver'].contains('${o['status']}')) '${o['id']}'
                    ]),
                    icon: const Icon(Icons.print_rounded),
                    label: Text(t('lb_print_all')),
                  ),
                ),
              if (s.connectionState != ConnectionState.done)
                const Center(child: CircularProgressIndicator())
              else if (l.isEmpty)
                EmptyState(t('empty'), icon: Icons.receipt_long_outlined)
              else
                for (final o in l.take(_shown))
                  Box(padding: const EdgeInsets.all(10), children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${o['number']} · ${o['customer']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${o['first'] ?? ''}${(o['items'] as num? ?? 1) > 1 ? ' +${(o['items'] as num) - 1}' : ''} · ${o['governorate'] ?? ''}'),
                        Text(when(o['created_at']), style: const TextStyle(color: cMuted, fontSize: 12)),
                        const SizedBox(height: 4),
                        StatusPill('${o['status']}'),
                      ]),
                      trailing: Text(money(o['total']), style: const TextStyle(fontWeight: FontWeight.w900, color: cBlue)),
                      onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}')));
                        _reload();
                      },
                    ),
                  ]),
            MoreButton(shown: _shown, total: l.length, onMore: () => setState(() => _shown += 20)),
            ]);
          },
        ),
      );
}

// ------------------------------------------------------------------ Boutique et conditions
class _StoreSettings extends StatefulWidget {
  final Map<String, dynamic> m;
  final VoidCallback onSaved;
  const _StoreSettings({required this.m, required this.onSaved});
  @override
  State<_StoreSettings> createState() => _StoreSettingsState();
}

class _StoreSettingsState extends State<_StoreSettings> {
  late final pol = asMap(widget.m['policies']), soc = asMap(widget.m['socials']);
  late final _desc = TextEditingController(text: '${widget.m['description'] ?? ''}');
  late final _del = TextEditingController(text: '${pol['delivery'] ?? ''}');
  late final _ret = TextEditingController(text: '${pol['returns'] ?? ''}');
  late final _war = TextEditingController(text: '${pol['warranty'] ?? ''}');
  late final _fb = TextEditingController(text: '${soc['facebook'] ?? ''}');
  late final _ig = TextEditingController(text: '${soc['instagram'] ?? ''}');
  late final _tk = TextEditingController(text: '${soc['tiktok'] ?? ''}');
  late final _web = TextEditingController(text: '${soc['website'] ?? ''}');
  late String? _logo = widget.m['logo_path'] as String?, _cover = widget.m['cover_path'] as String?;
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    await run(context, () => sb.rpc('mk_merchant_update', params: {
          'p_description': _desc.text.trim(), 'p_logo': _logo, 'p_cover': _cover,
          'p_policies': {'delivery': _del.text.trim(), 'returns': _ret.text.trim(), 'warranty': _war.text.trim()},
          'p_socials': {'facebook': _fb.text.trim(), 'instagram': _ig.text.trim(), 'tiktok': _tk.text.trim(), 'website': _web.text.trim()},
          'p_preferred_company': widget.m['preferred_company'],
        }), done: t('saved'));
    if (!mounted) return;
    setState(() => _busy = false);
    widget.onSaved();
  }

  Widget _imgPick(String label, String? path, ValueChanged<String> set, {double w = 90, double h = 90}) => Column(children: [
        InkWell(
          onTap: () async {
            final p = await pickAndUpload(context);
            if (p != null) setState(() => set(p));
          },
          child: NetImage(path, width: w, height: h),
        ),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: cMuted, fontSize: 12)),
      ]);

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          _imgPick(t('m_logo'), _logo, (p) => _logo = p),
          const SizedBox(width: 12),
          Expanded(child: _imgPick(t('m_cover'), _cover, (p) => _cover = p, w: double.infinity)),
        ]),
        const SizedBox(height: 16),
        TextField(controller: _desc, maxLines: 3, decoration: InputDecoration(labelText: t('description'))),
        SectionTitle(t('store_policies')),
        TextField(controller: _del, maxLines: 2, decoration: InputDecoration(labelText: t('m_policy_delivery'))),
        const SizedBox(height: 10),
        TextField(controller: _ret, maxLines: 2, decoration: InputDecoration(labelText: t('m_policy_returns'))),
        const SizedBox(height: 10),
        TextField(controller: _war, maxLines: 2, decoration: InputDecoration(labelText: t('m_policy_warranty'))),
        SectionTitle(t('m_socials')),
        TextField(controller: _fb, decoration: const InputDecoration(labelText: 'Facebook')),
        const SizedBox(height: 10),
        TextField(controller: _ig, decoration: const InputDecoration(labelText: 'Instagram')),
        const SizedBox(height: 10),
        TextField(controller: _tk, decoration: const InputDecoration(labelText: 'TikTok')),
        const SizedBox(height: 10),
        TextField(controller: _web, decoration: const InputDecoration(labelText: 'Site web')),
        const SizedBox(height: 16),
        MainButton(t('save'), busy: _busy, onPressed: _save),
        const SizedBox(height: 8),
        MerchantLegalForm(m: widget.m, onSaved: widget.onSaved),
        const SizedBox(height: 24),
      ]);
}


/// Grande carte en haut du tableau de bord : voir le site du commerçant, ou le créer.
class _SiteCard extends StatelessWidget {
  final Map<String, dynamic> m;
  final VoidCallback onReload;
  const _SiteCard({required this.m, required this.onReload});
  @override
  Widget build(BuildContext context) {
    final slug = '${m['slug'] ?? ''}';
    final has = slug.isNotEmpty;
    Future<void> edit() async {
      await openVisualStudio(context);
      onReload();
    }
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(colors: [Color(0xFF0B1F3A), Color(0xFF1565D8)]),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.language_rounded, color: Colors.white, size: 30),
          const SizedBox(width: 10),
          Expanded(child: Text(t('ws_title'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17))),
        ]),
        const SizedBox(height: 4),
        Text(has ? '$siteBase/b/$slug' : t('md_site_none'), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 13)),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: cOrange, foregroundColor: Colors.white, padding: const EdgeInsets.symmetric(vertical: 14)),
              onPressed: has ? () => openUrl('$siteBase/b/$slug') : edit,
              icon: Icon(has ? Icons.open_in_new_rounded : Icons.add_rounded),
              label: Text(has ? t('md_see_site') : t('md_create_site'), style: const TextStyle(fontWeight: FontWeight.w900)),
            ),
          ),
          if (has) ...[
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54), padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 14)),
              onPressed: edit,
              child: Text(t('md_edit_site')),
            ),
          ],
        ]),
      ]),
    );
  }
}

/// Choix du mode : Simple (4 onglets) ou Pro (tous les outils).
class _ModeSwitch extends StatelessWidget {
  final String mode;
  final VoidCallback onChanged;
  const _ModeSwitch({required this.mode, required this.onChanged});
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(mode == 'simple' ? t('md_simple_hint') : t('md_pro_hint'), style: const TextStyle(color: cMuted, fontSize: 12.5))),
        const SizedBox(width: 8),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'simple', label: Text(t('md_simple'))),
            ButtonSegment(value: 'pro', label: Text(t('md_pro'))),
          ],
          selected: {mode},
          showSelectedIcon: false,
          onSelectionChanged: (v) async {
            if (await run(context, () => sb.rpc('mk_merchant_mode_set', params: {'p_mode': v.first}))) onChanged();
          },
        ),
      ]);
}

