// LENA — ce que LENA apporte au commerçant et à la société de livraison, engagement des sociétés,
// lien de confiance du commerçant et invitation d'un commerçant par un client.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core.dart';
import 'i18n.dart';
import 'launch.dart' show loadTerms;
import 'more.dart' show kSiteUrl;

/// Code d'invitation ouvert depuis un lien (?invite=CODE), à rattacher après la création de la boutique.
String? pendingInvite;

Future<void> claimPendingInvite(BuildContext context) async {
  final c = pendingInvite;
  if (c == null) return;
  try {
    await sb.rpc('mk_invite_claim', params: {'p_code': c});
    pendingInvite = null;
    if (context.mounted) toast(context, t('iv_claimed'));
  } catch (e, st) { logError(e, 'bridge', st); }
}

void _share(BuildContext context, String msg) => showModalBottomSheet(
      context: context,
      builder: (b) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(16)),
              child: SelectableText(msg),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: cGreen, minimumSize: const Size.fromHeight(48)),
              onPressed: () => openUrl('https://wa.me/?text=${Uri.encodeComponent(msg)}'),
              icon: const Icon(Icons.chat_rounded),
              label: const Text('WhatsApp'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: msg));
                Navigator.pop(b);
                toast(context, t('copied'));
              },
              icon: const Icon(Icons.copy_rounded),
              label: Text(t('iv_copy')),
            ),
          ]),
        ),
      ),
    );

Widget _row(IconData i, Color c, String text) => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(i, color: c, size: 20),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
      ]),
    );

// ================================================================ Commerçant : ce que LENA vous apporte
class MerchantBenefitsCard extends StatelessWidget {
  const MerchantBenefitsCard({super.key});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_merchant_benefits',
        load: () => sb.rpc('mk_merchant_benefits').then(asMap),        builder: (_, s) {
          final d = s.data;
          if (d == null) return const SizedBox.shrink();
          final mine = d['refused_pct'] as num?, plat = d['platform_refused_pct'] as num?;
          return Box(children: [
            Row(children: [
              const Icon(Icons.shield_rounded, color: cGreen),
              const SizedBox(width: 8),
              Expanded(child: Text(t('bn_m_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            ]),
            Text(t('bn_90'), style: const TextStyle(color: cMuted, fontSize: 12)),
            const SizedBox(height: 8),
            KpiGrid([
              Kpi('${d['reliable_clients']}', t('bn_reliable'), color: cGreen),
              Kpi('${d['returning_clients']}', t('bn_returning'), color: cBlue),
              Kpi(mine == null ? '—' : '$mine %', t('bn_refused_pct'),
                  color: (mine ?? 0) >= 20 ? cRed : ((mine ?? 0) > (plat ?? 100) ? cOrange : cGreen)),
              Kpi(money(d['collected']), t('bn_collected'), color: cOrange),
            ]),
            _row(Icons.verified_user_rounded, cGreen, t('bn_m_1')),
            _row(Icons.block_rounded, cRed, tf('bn_m_2', {'n': d['risky_blocked']})),
            _row(Icons.local_offer_rounded, cOrange, tf('bn_m_3', {'n': d['rescued']})),
            _row(Icons.local_shipping_rounded, cBlue, tf('bn_m_4', {'n': d['companies']})),
            _row(Icons.balance_rounded, cNavy, tf('bn_m_5', {'n': d['disputes_solved']})),
            if (plat != null) _row(Icons.insights_rounded, cMuted, tf('bn_platform', {'p': plat})),
          ]);
        },
      );
}

// ================================================================ Commerçant : lien de confiance à mettre dans ses posts
class MerchantTrustLink extends StatelessWidget {
  const MerchantTrustLink({super.key});
  @override
  Widget build(BuildContext context) {
    final m = asMap(AppState.i.me['merchant']);
    if (m['id'] == null || m['status'] != 'approved') return const SizedBox.shrink();
    final link = '$kSiteUrl/?s=${m['id']}';
    final msg = tf('tl_msg', {'shop': m['name'], 'link': link});
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [cNavy, cBlue]),
        borderRadius: BorderRadius.circular(26),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.verified_rounded, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(child: Text(t('tl_title'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16))),
        ]),
        const SizedBox(height: 6),
        Text(t('tl_sub'), style: const TextStyle(color: Color(0xFFC9D7EC))),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            Expanded(child: Text(link, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: cNavy, fontWeight: FontWeight.w700))),
            IconButton(tooltip: t('tt_copy'), 
              icon: const Icon(Icons.copy_rounded, color: cNavy),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: link));
                toast(context, t('copied'));
              },
            ),
          ]),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: cOrange),
          onPressed: () => _share(context, msg),
          icon: const Icon(Icons.share_rounded),
          label: Text(t('tl_share')),
        ),
      ]),
    );
  }
}

// ================================================================ Commerçant : clients qui l'ont invité
class InvitedRequests extends StatefulWidget {
  const InvitedRequests({super.key});
  @override
  State<InvitedRequests> createState() => _InvitedRequestsState();
}

class _InvitedRequestsState extends State<InvitedRequests> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_merchant_invited_requests').then(asList);
  void _reload() => setState(() => _f = sb.rpc('mk_merchant_invited_requests').then(asList));

  Future<void> _confirm(Map<String, dynamic> r) async {
    final qty = (r['qty'] as num? ?? 1).toInt();
    final guess = r['price'] == null ? '' : '${(r['price'] as num) * qty}';
    final v = await askText(context, t('iv_confirm'), label: t('po_items_price'), initial: guess);
    if (v == null || !mounted) return;
    try {
      final x = asMap(await sb.rpc('mk_merchant_request_confirm', params: {'p_id': r['id'], 'p_total': num.tryParse(v.replaceAll(',', '.'))}));
      if (mounted) toast(context, t(x['status'] == 'ordered' ? 'po_ordered_m' : 'po_quoted_m'));
      _reload();
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          if (l.isEmpty) return const SizedBox.shrink();
          return Box(color: const Color(0xFFFFF7F2), children: [
            Text(t('iv_m_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            Text(t('iv_m_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
            for (final r in l)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(children: [
                  if ('${r['image'] ?? ''}'.isNotEmpty) ...[NetImage('${r['image']}', width: 52, height: 52, radius: 12), const SizedBox(width: 10)],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r['title'] ?? r['link'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text([
                        '× ${r['qty'] ?? 1}',
                        if ('${r['options'] ?? ''}'.isNotEmpty) '${r['options']}',
                        if ('${r['governorate'] ?? ''}'.isNotEmpty) '${r['governorate']}',
                        if (r['final_total'] != null) money(r['final_total']),
                      ].join(' · '), style: const TextStyle(color: cMuted, fontSize: 12.5)),
                    ]),
                  ),
                  if (r['status'] == 'open' || r['status'] == 'found')
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      FilledButton(onPressed: () => _confirm(r), child: Text(t('iv_confirm_btn'))),
                      if (r['expires_at'] != null) Text('⏱ ${leftWait(r['expires_at'])}', style: const TextStyle(color: cOrange, fontSize: 11.5)),
                    ])
                  else
                    Pill(t('req_s_${r['status']}')),
                ]),
              ),
          ]);
        },
      );
}

String leftWait(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  if (d == null) return '';
  final x = d.difference(DateTime.now());
  if (x.isNegative) return '0 h';
  return x.inHours >= 24 ? '${x.inDays} j ${x.inHours % 24} h' : '${x.inHours} h ${x.inMinutes % 60} min';
}

/// Message prêt à envoyer à la boutique du post (WhatsApp, Messenger…)
void shareInvite(BuildContext context, String code, String title) =>
    _share(context, tf('iv_msg', {'title': title, 'link': '$kSiteUrl/?invite=$code'}));

// ================================================================ Client : inviter la boutique d'un post
Future<void> inviteMerchant(BuildContext context, Map<String, dynamic> r) async {
  try {
    final x = asMap(await sb.rpc('mk_request_invite', params: {'p_request': r['id']}));
    if (!context.mounted) return;
    final link = '$kSiteUrl/?invite=${x['code']}';
    _share(context, tf('iv_msg', {'title': x['title'] ?? r['title'] ?? '', 'link': link}));
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

class InviteHint extends StatelessWidget {
  final Map<String, dynamic> r;
  const InviteHint(this.r, {super.key});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(t('iv_hint'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          OutlinedButton.icon(onPressed: () => inviteMerchant(context, r), icon: const Icon(Icons.storefront_rounded), label: Text(t('iv_btn'))),
        ]),
      );
}

// ================================================================ Lien reçu par le commerçant (?invite=CODE)
class InviteScreen extends StatefulWidget {
  final String code;
  final Future<void> Function(BuildContext) openMerchantSpace;
  const InviteScreen({super.key, required this.code, required this.openMerchantSpace});
  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  late final Future<Map<String, dynamic>?> _f = sb.rpc('mk_invite_info', params: {'p_code': widget.code}).then((v) => v == null ? null : asMap(v));

  Future<void> _go() async {
    pendingInvite = widget.code;
    if (AppState.i.me['merchant'] != null) {
      await claimPendingInvite(context);
    }
    if (mounted) await widget.openMerchantSpace(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('iv_title'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final d = s.data;
            if (d == null) return EmptyState(t('iv_unknown'));
            return ListView(padding: const EdgeInsets.all(16), children: [
              Box(color: const Color(0xFFFFF7F2), children: [
                const Icon(Icons.shopping_bag_rounded, color: cOrange, size: 40),
                const SizedBox(height: 8),
                Text(tf('iv_head', {'shop': d['shop'] ?? ''}), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
                const SizedBox(height: 10),
                Row(children: [
                  if ('${d['image'] ?? ''}'.isNotEmpty) ...[NetImage('${d['image']}', width: 64, height: 64, radius: 12), const SizedBox(width: 10)],
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${d['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(['× ${d['qty'] ?? 1}', if (d['price'] != null) money(d['price']), if ('${d['governorate'] ?? ''}'.isNotEmpty) '${d['governorate']}'].join(' · '),
                          style: const TextStyle(color: cMuted)),
                    ]),
                  ),
                ]),
              ]),
              Box(children: [
                Text(t('iv_why'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                _row(Icons.verified_user_rounded, cGreen, t('iv_w1')),
                _row(Icons.block_rounded, cRed, t('iv_w2')),
                _row(Icons.local_shipping_rounded, cBlue, tf('iv_w3', {'n': d['companies']})),
                _row(Icons.payments_rounded, cOrange, t('iv_w4')),
                _row(Icons.balance_rounded, cNavy, t('iv_w5')),
                _row(Icons.storefront_rounded, cOrange, tf('iv_w6', {'n': d['shops']})),
              ]),
              if (d['joined'] == true)
                Box(color: const Color(0xFFEAF7EF), children: [Text('✅ ${t('iv_done')}', style: const TextStyle(fontWeight: FontWeight.w800))])
              else
                MainButton(t('iv_join'), onPressed: _go),
              const SizedBox(height: 8),
              Text(t('iv_free'), textAlign: TextAlign.center, style: const TextStyle(color: cMuted, fontSize: 12.5)),
            ]);
          },
        ),
      );
}

// ================================================================ Société : engagement + ce que LENA apporte
class CompanyTermsBanner extends StatefulWidget {
  const CompanyTermsBanner({super.key});
  @override
  State<CompanyTermsBanner> createState() => _CompanyTermsBannerState();
}

class _CompanyTermsBannerState extends State<CompanyTermsBanner> {
  Map<String, dynamic>? _terms;
  @override
  void initState() {
    super.initState();
    loadTerms().then((t) {
      if (mounted) setState(() => _terms = asMap(t['company']));
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final cur = (_terms?['version'] as num?)?.toInt();
    final mine = (asMap(AppState.i.me['company'])['terms_version'] as num?)?.toInt();
    if (cur == null || mine == cur) return const SizedBox.shrink();
    return Box(color: const Color(0xFFFFF4EC), children: [
      Row(children: [
        const Icon(Icons.handshake_rounded, color: cOrange),
        const SizedBox(width: 10),
        Expanded(child: Text(t('ct_banner'), style: const TextStyle(fontWeight: FontWeight.w800))),
      ]),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => CompanyTermsScreen(terms: _terms!)));
          if (mounted) setState(() {});
        },
        child: Text(t('tr_read')),
      ),
    ]);
  }
}

class CompanyTermsScreen extends StatefulWidget {
  final Map<String, dynamic> terms;
  const CompanyTermsScreen({super.key, required this.terms});
  @override
  State<CompanyTermsScreen> createState() => _CompanyTermsScreenState();
}

class _CompanyTermsScreenState extends State<CompanyTermsScreen> {
  bool _ok = false;
  @override
  Widget build(BuildContext context) {
    final m = widget.terms;
    final accepted = (asMap(AppState.i.me['company'])['terms_version'] as num?)?.toInt() == (m['version'] as num?)?.toInt();
    return Scaffold(
      appBar: AppBar(title: Text(t('ct_title'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Box(children: [Text('${m['text'] ?? ''}', style: const TextStyle(height: 1.5))]),
        Box(children: [
          Text(t('tr_conditions'), style: const TextStyle(fontWeight: FontWeight.w900)),
          for (final c in asList(m['conditions']).isEmpty ? const [] : (m['conditions'] as List)) _row(Icons.check_circle_outline_rounded, cGreen, '$c'),
        ]),
        Text(tf('tr_version', {'v': m['version']}), style: const TextStyle(color: cMuted, fontSize: 12)),
        const SizedBox(height: 10),
        if (accepted)
          Box(color: const Color(0xFFEAF7EF), children: [Text('✅ ${t('tr_accepted')}', style: const TextStyle(fontWeight: FontWeight.w800))])
        else ...[
          CheckboxListTile(contentPadding: EdgeInsets.zero, value: _ok, onChanged: (v) => setState(() => _ok = v == true), title: Text(t('ct_accept_box'))),
          MainButton(t('tr_accept'), onPressed: !_ok
              ? null
              : () async {
                  if (await run(context, () => sb.rpc('mk_company_accept_terms', params: {'p_version': m['version']}), done: t('tr_accepted'))) {
                    await AppState.i.refresh();
                    if (context.mounted) Navigator.pop(context);
                  }
                }),
        ],
      ]),
    );
  }
}

class CompanyBenefitsCard extends StatelessWidget {
  const CompanyBenefitsCard({super.key});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_company_benefits',
        load: () => sb.rpc('mk_company_benefits').then(asMap),        builder: (_, s) {
          final d = s.data;
          if (d == null) return const SizedBox.shrink();
          return Box(children: [
            Row(children: [
              const Icon(Icons.trending_up_rounded, color: cGreen),
              const SizedBox(width: 8),
              Expanded(child: Text(t('bn_c_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            ]),
            Text(t('bn_90'), style: const TextStyle(color: cMuted, fontSize: 12)),
            const SizedBox(height: 8),
            KpiGrid([
              Kpi('${d['delivered']}', t('c_k_delivered'), color: cGreen),
              Kpi(money(d['fees']), t('c_fees'), color: cBlue),
              Kpi('${d['merchants']}', t('bn_c_merchants'), color: cOrange),
              Kpi('${d['governorates']}', t('bn_c_govs'), color: cNavy),
            ]),
            _row(Icons.storefront_rounded, cOrange, tf('bn_c_1', {'n': d['shops_on_lena']})),
            _row(Icons.verified_user_rounded, cGreen, t('bn_c_2')),
            _row(Icons.local_offer_rounded, cOrange, tf('bn_c_3', {'n': d['rescued']})),
            _row(Icons.receipt_long_rounded, cBlue, t('bn_c_4')),
          ]);
        },
      );
}
