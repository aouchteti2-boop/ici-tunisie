// Lot 3 : connexion réseaux sociaux, codes promo, suivre une boutique, alertes stock, signalements,
// règlements du cash, étiquette colis (PDF + QR), import de produits CSV.
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core.dart';
import 'more.dart' show kSiteUrl;
import 'i18n.dart';
import 'client.dart' show StoreScreen;
import 'orders.dart';

const kSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
String get _returnUrl => kIsWeb ? '${Uri.base.origin}$kAppBase' : 'tn.lena.lena_market://login-callback';

// ================================================================ Connexion Facebook / Instagram / TikTok
class SocialButtons extends StatefulWidget {
  const SocialButtons({super.key});
  @override
  State<SocialButtons> createState() => _SocialButtonsState();
}

class _SocialButtonsState extends State<SocialButtons> {
  String? _busy;

  Future<void> _go(String p) async {
    setState(() => _busy = p);
    try {
      if (p == 'facebook') {
        await sb.auth.signInWithOAuth(OAuthProvider.facebook, redirectTo: _returnUrl, scopes: 'email,public_profile',
            authScreenLaunchMode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication);
      } else {
        final u = Uri.parse('$kSupabaseUrl/functions/v1/mk-oauth').replace(queryParameters: {'provider': p, 'redirect': _returnUrl});
        await launchUrl(u, mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication, webOnlyWindowName: '_self');
      }
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      // sur le web la page part vers le réseau social ; sur Android on revient ici
      Future.delayed(const Duration(seconds: 3), () => mounted ? setState(() => _busy = null) : null);
    }
  }

  Widget _tile(String p, String name, Widget logo, Decoration deco) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: _busy == null ? () => _go(p) : null,
              child: Ink(
                height: 92,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppState.i.dark ? const Color(0xFF2A3F60) : cLine),
                  boxShadow: const [BoxShadow(color: Color(0x0D0B1F3A), blurRadius: 10, offset: Offset(0, 4))],
                ),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Container(
                    width: 42, height: 42, alignment: Alignment.center, decoration: deco,
                    child: _busy == p ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : logo,
                  ),
                  const SizedBox(height: 8),
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('quick_login'), textAlign: TextAlign.center, style: const TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        Row(children: [
          _tile('facebook', 'Facebook', const Text('f', style: TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900, height: 1.1)),
              const BoxDecoration(color: Color(0xFF1877F2), shape: BoxShape.circle)),
          _tile('instagram', 'Instagram', const Icon(Icons.camera_alt_outlined, color: Colors.white, size: 22),
              BoxDecoration(
                borderRadius: BorderRadius.circular(13),
                gradient: const LinearGradient(begin: Alignment.bottomLeft, end: Alignment.topRight,
                    colors: [Color(0xFFFEDA75), Color(0xFFFA7E1E), Color(0xFFD62976), Color(0xFF962FBF), Color(0xFF4F5BD5)]),
              )),
          _tile('tiktok', 'TikTok', const Text('♪', style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, height: 1.1,
                  shadows: [Shadow(color: Color(0xFF25F4EE), offset: Offset(-1.5, -1)), Shadow(color: Color(0xFFFE2C55), offset: Offset(1.5, 1))])),
              const BoxDecoration(color: Colors.black, shape: BoxShape.circle)),
        ]),
        const SizedBox(height: 18),
        Row(children: [
          const Expanded(child: Divider()),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 10), child: Text(t('or_email'), style: const TextStyle(color: cMuted))),
          const Expanded(child: Divider()),
        ]),
        const SizedBox(height: 14),
      ]);
}

bool get isSocialEmail => (sb.auth.currentUser?.email ?? '').endsWith('@social.lena.tn');
String get accountLabel {
  final u = sb.auth.currentUser;
  if (u == null) return '';
  final p = '${u.userMetadata?['provider_social'] ?? u.appMetadata['provider'] ?? ''}';
  if (isSocialEmail || p == 'facebook') {
    final n = '${u.userMetadata?['username'] ?? u.userMetadata?['full_name'] ?? u.userMetadata?['name'] ?? ''}';
    return '${p == 'tiktok' ? 'TikTok' : p == 'instagram' ? 'Instagram' : 'Facebook'}${n.isEmpty ? '' : ' · $n'}';
  }
  return u.email ?? '';
}

// ================================================================ Code promo (commande)
class PromoField extends StatefulWidget {
  final String merchantId;
  final double subtotal;
  final ValueChanged<Map<String, dynamic>?> onChanged;
  const PromoField({super.key, required this.merchantId, required this.subtotal, required this.onChanged});
  @override
  State<PromoField> createState() => _PromoFieldState();
}

class _PromoFieldState extends State<PromoField> {
  final _c = TextEditingController();
  Map<String, dynamic>? _ok;
  bool _busy = false;

  Future<void> _check() async {
    if (_c.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      final r = asMap(await sb.rpc('mk_promo_check', params: {'p_merchant': widget.merchantId, 'p_code': _c.text.trim(), 'p_subtotal': widget.subtotal}));
      if (r['error'] != null) throw '${r['error']}';
      setState(() => _ok = r);
      widget.onChanged(r);
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Box(children: [
        if (_ok != null)
          Row(children: [
            const Icon(Icons.local_offer_rounded, color: cGreen),
            const SizedBox(width: 8),
            Expanded(child: Text('${_ok!['code']} : -${money(_ok!['discount'])}', style: const TextStyle(fontWeight: FontWeight.w900, color: cGreen))),
            TextButton(
              onPressed: () {
                setState(() => _ok = null);
                widget.onChanged(null);
              },
              child: Text(t('delete')),
            ),
          ])
        else
          Row(children: [
            Expanded(
              child: TextField(
                controller: _c,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: t('promo_code'), prefixIcon: const Icon(Icons.local_offer_outlined), isDense: true),
                onSubmitted: (_) => _check(),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(onPressed: _busy ? null : _check, child: Text(t('apply'))),
          ]),
      ]);
}

// ================================================================ Gestion des codes promo (commerçant ou LENA)
class PromoManager extends StatefulWidget {
  final bool lena;
  const PromoManager({super.key, this.lena = false});
  @override
  State<PromoManager> createState() => _PromoManagerState();
}

class _PromoManagerState extends State<PromoManager> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_my_promos', params: {'p_lena': widget.lena}).then(asList);

  Future<void> _edit([Map<String, dynamic>? p]) async {
    final code = TextEditingController(text: '${p?['code'] ?? ''}');
    final val = TextEditingController(text: '${p?['value'] ?? '10'}');
    final min = TextEditingController(text: '${p?['min_subtotal'] ?? '0'}');
    final max = TextEditingController(text: '${p?['max_uses'] ?? ''}');
    final days = TextEditingController(text: '30');
    var kind = '${p?['kind'] ?? 'percent'}';
    var first = p?['first_order_only'] == true, active = p?['active'] != false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => StatefulBuilder(
        builder: (b, set) => AlertDialog(
          title: Text(t('promo_code')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: code, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Code (ex. BIENVENUE)')),
              const SizedBox(height: 8),
              SegmentedButton<String>(
                segments: [ButtonSegment(value: 'percent', label: const Text('%')), ButtonSegment(value: 'amount', label: Text(t('tnd')))],
                selected: {kind},
                onSelectionChanged: (s) => set(() => kind = s.first),
              ),
              TextField(controller: val, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('promo_value'))),
              TextField(controller: min, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('promo_min'))),
              TextField(controller: max, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('promo_max'))),
              TextField(controller: days, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('promo_days'))),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: first, onChanged: (v) => set(() => first = v), title: Text(t('promo_first'))),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: active, onChanged: (v) => set(() => active = v), title: Text(t('m_active'))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('save'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_promo_save', params: {
          'p_id': p?['id'], 'p_code': code.text.trim(), 'p_kind': kind, 'p_value': num.tryParse(val.text.replaceAll(',', '.')),
          'p_min': num.tryParse(min.text.replaceAll(',', '.')) ?? 0, 'p_max_uses': int.tryParse(max.text), 'p_first_only': first,
          'p_days': int.tryParse(days.text) ?? 0, 'p_active': active, 'p_lena': widget.lena,
        }), done: t('saved'))) {
      setState(() => _f = _load());
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle('🏷️ ${t('promo_codes')}', action: t('add'), onAction: _edit),
            if (s.hasError) Text(errText(s.error!), style: const TextStyle(color: cMuted)),
            if (l.isEmpty && !s.hasError) Box(children: [Text(t('empty'), style: const TextStyle(color: cMuted))]),
            for (final p in l.where((x) => x['owner_id'] == null))
              Box(padding: const EdgeInsets.all(6), children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(backgroundColor: p['active'] == true ? const Color(0xFFDCFCE7) : cLine, child: const Icon(Icons.local_offer_rounded, color: cGreen)),
                  title: Text('${p['code']}', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1)),
                  subtitle: Text('${p['kind'] == 'percent' ? '-${p['value']}%' : '-${money(p['value'])}'}'
                      '${(p['min_subtotal'] as num? ?? 0) > 0 ? ' · ≥ ${money(p['min_subtotal'])}' : ''}'
                      ' · ${p['used']}${p['max_uses'] != null ? '/${p['max_uses']}' : ''} ${t('promo_used')}'
                      '${p['ends_at'] != null ? ' · → ${when(p['ends_at']).split(' ').first}' : ''}'
                      '${p['governorate'] != null ? ' · 📍 ${p['governorate']}' : ''}'),
                  trailing: widget.lena
                      ? IconButton(
                          tooltip: t('promo_gov'),
                          icon: const Icon(Icons.place_outlined, color: cOrange),
                          onPressed: () async {
                            final g = await showModalBottomSheet<String>(
                              context: context,
                              isScrollControlled: true,
                              builder: (b) => SafeArea(child: ListView(shrinkWrap: true, children: [
                                ListTile(leading: const Icon(Icons.public_rounded), title: Text(t('promo_everywhere')), onTap: () => Navigator.pop(b, '')),
                                for (final x in AppState.i.governorates) ListTile(title: Text(x), onTap: () => Navigator.pop(b, x)),
                              ])),
                            );
                            if (g == null || !context.mounted) return;
                            if (await run(context, () => sb.rpc('mk_admin_promo_gov', params: {'p_id': p['id'], 'p_gov': g}), done: t('saved'))) {
                              setState(() => _f = _load());
                            }
                          },
                        )
                      : const Icon(Icons.edit_outlined),
                  onTap: () => _edit(p),
                ),
              ]),
          ]);
        },
      );
}

// ================================================================ Signaler
Future<void> reportDialog(BuildContext context, String type, String id) async {
  final reasons = [if (type == 'product') 'r_counterfeit', 'r_fake', 'r_scam', 'r_wrong_price', 'r_offensive', 'r_other'];
  var sel = reasons.first;
  final d = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (b) => StatefulBuilder(
      builder: (b, set) => AlertDialog(
        title: Text(t('report')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final r in reasons)
            RadioListTile<String>(contentPadding: EdgeInsets.zero, value: r, groupValue: sel, onChanged: (v) => set(() => sel = v!), title: Text(t(r))),
          if (sel == 'r_counterfeit') Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t('r_counterfeit_help'), style: const TextStyle(color: cMuted, fontSize: 12))),
          TextField(controller: d, maxLines: 2, decoration: InputDecoration(labelText: t(sel == 'r_counterfeit' ? 'r_counterfeit_why' : 'note_opt'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('report'))),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  if (!AppState.i.signedIn) return toast(context, t('login_to_order'), error: true);
  await run(context, () => sb.rpc('mk_report', params: {'p_type': type, 'p_id': id, 'p_reason': t(sel), 'p_details': d.text.trim(),
        'p_kind': sel == 'r_counterfeit' ? 'counterfeit' : null}), done: t(sel == 'r_counterfeit' ? 'r_counterfeit_sent' : 'report_sent'));
}

// ================================================================ Suivre une boutique / alerte stock
class FollowButton extends StatefulWidget {
  final String merchantId;
  const FollowButton({super.key, required this.merchantId});
  @override
  State<FollowButton> createState() => _FollowButtonState();
}

class _FollowButtonState extends State<FollowButton> {
  bool? _on;
  int _n = 0;
  @override
  void initState() {
    super.initState();
    sb.rpc('mk_store_social', params: {'p_merchant': widget.merchantId}).then((v) {
      final m = asMap(v);
      if (mounted) setState(() {
        _on = m['following'] == true;
        _n = (m['followers'] as num? ?? 0).toInt();
      });
    }).catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text('$_n ${t('followers')}', style: const TextStyle(color: cMuted, fontSize: 12.5)),
        const SizedBox(width: 8),
        _on == true
            ? OutlinedButton.icon(onPressed: _toggle, icon: const Icon(Icons.check_rounded, size: 18), label: Text(t('following')))
            : FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: cOrange), onPressed: _toggle, icon: const Icon(Icons.add_rounded, size: 18), label: Text(t('follow'))),
      ]);

  Future<void> _toggle() async {
    if (!AppState.i.signedIn) return toast(context, t('login_to_order'), error: true);
    try {
      final v = await sb.rpc('mk_follow_toggle', params: {'p_merchant': widget.merchantId}) == true;
      setState(() {
        _on = v;
        _n += v ? 1 : -1;
      });
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    }
  }
}

class StockAlertButton extends StatefulWidget {
  final String productId;
  const StockAlertButton({super.key, required this.productId});
  @override
  State<StockAlertButton> createState() => _StockAlertButtonState();
}

class _StockAlertButtonState extends State<StockAlertButton> {
  bool _on = false;
  @override
  void initState() {
    super.initState();
    if (AppState.i.signedIn) {
      sb.rpc('mk_has_stock_alert', params: {'p_product': widget.productId}).then((v) => mounted ? setState(() => _on = v == true) : null).catchError((_) => null);
    }
  }

  @override
  Widget build(BuildContext context) => Box(color: const Color(0xFFFFF3EC), children: [
        Row(children: [
          const Icon(Icons.notifications_active_outlined, color: cOrange),
          const SizedBox(width: 8),
          Expanded(child: Text(_on ? t('stock_alert_on') : t('stock_alert_ask'), style: const TextStyle(fontWeight: FontWeight.w700))),
          TextButton(
            onPressed: () async {
              if (!AppState.i.signedIn) return toast(context, t('login_to_order'), error: true);
              try {
                final v = await sb.rpc('mk_stock_alert', params: {'p_product': widget.productId}) == true;
                setState(() => _on = v);
              } catch (e) {
                if (context.mounted) toast(context, errText(e), error: true);
              }
            },
            child: Text(_on ? t('cancel') : t('notify_me')),
          ),
        ]),
      ]);
}

class FollowsScreen extends StatelessWidget {
  const FollowsScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('followed_stores'))),
        body: Fetch(
          id: 'mk_my_follows',
          load: () => sb.rpc('mk_my_follows').then(asList),          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final l = s.data ?? [];
            if (l.isEmpty) return EmptyState(t('empty'), icon: Icons.storefront_outlined);
            return ListView(padding: const EdgeInsets.all(16), children: [
              for (final m in l)
                Box(padding: const EdgeInsets.all(8), children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: NetImage(m['logo'] as String?, width: 48, height: 48, radius: 24),
                    title: Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${m['products']} ${t('products_n')}'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => StoreScreen(id: '${m['id']}'))),
                  ),
                ]),
            ]);
          },
        ),
      );
}

// ================================================================ Règlements du cash
class CompanyBalances extends StatefulWidget {
  const CompanyBalances({super.key});
  @override
  State<CompanyBalances> createState() => _CompanyBalancesState();
}

class _CompanyBalancesState extends State<CompanyBalances> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_company_balances').then(asList);

  Future<void> _pay(Map<String, dynamic> m) async {
    final a = TextEditingController(text: '${m['due']}');
    final n = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => AlertDialog(
        title: Text('${t('pay_merchant')} · ${m['merchant']}'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: a, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('amount'))),
          TextField(controller: n, decoration: InputDecoration(labelText: t('note_opt'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('confirm'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_settlement_add', params: {'p_merchant': m['merchant_id'], 'p_amount': num.tryParse(a.text.replaceAll(',', '.')), 'p_note': n.text.trim()}),
        done: t('saved'))) {
      setState(() => _f = sb.rpc('mk_company_balances').then(asList));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle(t('cash_to_merchants')),
            if (s.hasError) Text(errText(s.error!), style: const TextStyle(color: cMuted)),
            if (l.isEmpty && !s.hasError) Box(children: [Text(t('empty'), style: const TextStyle(color: cMuted))]),
            for (final m in l)
              Box(padding: const EdgeInsets.all(8), children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${m['merchant']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${t('c_cod_collected')} ${money(m['collected'])} − ${t('delivery_fee')} ${money(m['fees'])} − ${t('paid')} ${money(m['paid'])}'
                      '${(m['pending'] as num? ?? 0) > 0 ? ' (${money(m['pending'])} ${t('to_confirm')})' : ''}'),
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(money(m['due']), style: TextStyle(fontWeight: FontWeight.w900, color: (m['due'] as num? ?? 0) > 0 ? cOrange : cGreen)),
                    if ((m['due'] as num? ?? 0) > 0) InkWell(onTap: () => _pay(m), child: Text(t('pay_merchant'), style: const TextStyle(color: cBlue, fontWeight: FontWeight.w800))),
                  ]),
                ),
              ]),
          ]);
        },
      );
}

class MerchantBalances extends StatefulWidget {
  const MerchantBalances({super.key});
  @override
  State<MerchantBalances> createState() => _MerchantBalancesState();
}

class _MerchantBalancesState extends State<MerchantBalances> {
  late Future<Map<String, dynamic>> _f = sb.rpc('mk_merchant_balances').then(asMap);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final d = s.data ?? {};
          final cos = asList(d['companies']), set = asList(d['settlements']);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SectionTitle('💵 ${t('cash_from_companies')}'),
            if (s.hasError) Text(errText(s.error!), style: const TextStyle(color: cMuted)),
            if (cos.isEmpty && !s.hasError) Box(children: [Text(t('empty'), style: const TextStyle(color: cMuted))]),
            for (final c in cos)
              Box(padding: const EdgeInsets.all(8), children: [
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${c['company']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${t('c_cod_collected')} ${money(c['collected'])} − ${t('delivery_fee')} ${money(c['fees'])} − ${t('paid')} ${money(c['paid'])}'),
                  trailing: Text(money(c['due']), style: TextStyle(fontWeight: FontWeight.w900, color: (c['due'] as num? ?? 0) > 0 ? cOrange : cGreen)),
                ),
              ]),
            for (final x in set)
              ListTile(
                dense: true,
                leading: Icon(x['confirmed_at'] == null ? Icons.hourglass_top_rounded : Icons.check_circle_rounded, color: x['confirmed_at'] == null ? cOrange : cGreen),
                title: Text('${x['company']} · ${money(x['amount'])}'),
                subtitle: Text('${when(x['at'])}${'${x['note'] ?? ''}'.isEmpty ? '' : ' · ${x['note']}'}'),
                trailing: x['confirmed_at'] != null
                    ? null
                    : FilledButton.tonal(
                        onPressed: () async {
                          if (await run(context, () => sb.rpc('mk_settlement_confirm', params: {'p_id': x['id']}), done: t('saved'))) {
                            setState(() => _f = sb.rpc('mk_merchant_balances').then(asMap));
                          }
                        },
                        child: Text(t('received'))),
              ),
          ]);
        },
      );
}

// ================================================================ Étiquette colis (PDF + QR)
Future<void> parcelLabel(BuildContext context, Map<String, dynamic> o) async {
  try {
    final base = await PdfGoogleFonts.notoSansRegular();
    final bold = await PdfGoogleFonts.notoSansBold();
    final ar = await PdfGoogleFonts.notoSansArabicRegular();
    final m = asMap(o['merchant']), c = asMap(o['company']);
    final doc = pw.Document(theme: pw.ThemeData.withFont(base: base, bold: bold, fontFallback: [ar]));
    doc.addPage(pw.Page(
      pageFormat: const PdfPageFormat(100 * PdfPageFormat.mm, 150 * PdfPageFormat.mm, marginAll: 6 * PdfPageFormat.mm),
      build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Row(children: [
          pw.Text('LENA', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColor.fromInt(0xFF1565D8))),
          pw.Spacer(),
          pw.Text('${o['number']}', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
        ]),
        pw.Divider(),
        pw.Center(child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: '$kSiteUrl/?o=${o['id']}', width: 110, height: 110)),
        pw.SizedBox(height: 8),
        pw.Text('À : ${o['customer_name']}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
        pw.Text('${o['phone']}'),
        pw.Text('${o['address']}, ${o['city'] ?? ''}'),
        pw.Text('${o['governorate'] ?? ''}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
        if ('${o['instructions'] ?? ''}'.isNotEmpty) pw.Text('${o['instructions']}', style: const pw.TextStyle(fontSize: 9)),
        pw.Divider(),
        pw.Text('De : ${m['name']} · ${m['phone'] ?? ''}'),
        if (c.isNotEmpty) pw.Text('Livraison : ${c['name']}'),
        pw.Spacer(),
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(6),
          decoration: pw.BoxDecoration(border: pw.Border.all(width: 2)),
          child: pw.Text('À ENCAISSER : ${money(o['cod_expected'] ?? o['total'])}', textAlign: pw.TextAlign.center,
              style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
        ),
        pw.SizedBox(height: 4),
        pw.Text('${asList(o['items']).map((i) => '${i['qty']}× ${i['name']}').join(' · ')}', style: const pw.TextStyle(fontSize: 8), maxLines: 3),
      ]),
    ));
    await Printing.sharePdf(bytes: await doc.save(), filename: 'etiquette-${o['number']}.pdf');
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

// ================================================================ Import de produits (fichier CSV)
Future<void> importCsv(BuildContext context, VoidCallback onDone) async {
  final r = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['csv', 'txt'], withData: true);
  final f = r?.files.firstOrNull;
  if (f?.bytes == null || !context.mounted) return;
  final text = utf8.decode(f!.bytes!, allowMalformed: true).replaceAll('\r', '');
  final lines = text.split('\n').where((l) => l.trim().isNotEmpty).toList();
  if (lines.length < 2) return toast(context, t('csv_help'), error: true);
  final sep = lines.first.contains(';') ? ';' : ',';
  List<String> cells(String l) => l.split(sep).map((c) => c.trim().replaceAll(RegExp(r'^"|"$'), '')).toList();
  final head = cells(lines.first).map((h) => h.toLowerCase()).toList();
  int col(List<String> names) => head.indexWhere((h) => names.any((n) => h.contains(n)));
  final iName = col(['nom', 'name', 'produit', 'اسم']), iPrice = col(['prix', 'price', 'سوم']), iStock = col(['stock', 'qte', 'quant']),
      iDesc = col(['desc']), iOld = col(['ancien', 'old']);
  if (iName < 0 || iPrice < 0) return toast(context, t('csv_help'), error: true);
  var ok = 0, ko = 0;
  for (final l in lines.skip(1).take(500)) {
    final c = cells(l);
    String at(int i) => i >= 0 && i < c.length ? c[i] : '';
    try {
      await sb.rpc('mk_product_save', params: {
        'p_id': null, 'p_name': at(iName), 'p_description': at(iDesc), 'p_category': null,
        'p_price': num.parse(at(iPrice).replaceAll(',', '.')), 'p_old_price': num.tryParse(at(iOld).replaceAll(',', '.')),
        'p_stock': int.tryParse(at(iStock)) ?? 1, 'p_images': <String>[], 'p_specs': [], 'p_variants': [], 'p_active': false,
      });
      ok++;
    } catch (_) {
      ko++;
    }
  }
  if (context.mounted) toast(context, tf('csv_done', {'ok': ok, 'ko': ko}));
  onDone();
}

// ================================================================ Admin : signalements
class AdminReports extends StatefulWidget {
  const AdminReports({super.key});
  @override
  State<AdminReports> createState() => _AdminReportsState();
}

class _AdminReportsState extends State<AdminReports> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_admin_reports').then(asList);

  Future<void> _close(Map<String, dynamic> r, String action) async {
    final note = await askText(context, t('a_note'), required: action == 'suspend_merchant');
    if (note == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_report_close', params: {'p_id': r['id'], 'p_action': action, 'p_note': note}), done: t('saved'))) {
      setState(() => _f = sb.rpc('mk_admin_reports').then(asList));
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) return EmptyState(errText(s.error!));
          final l = s.data ?? [];
          if (l.isEmpty) return EmptyState(t('empty'), icon: Icons.flag_outlined);
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final r in l)
              Box(children: [
                Row(children: [
                  Icon(r['target_type'] == 'product' ? Icons.inventory_2_outlined : Icons.storefront_outlined, color: cRed),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${r['title'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w900))),
                  Pill('×${r['count']}', fg: cRed, bg: const Color(0xFFFEE2E2)),
                ]),
                if (r['kind'] == 'counterfeit')
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Wrap(spacing: 6, children: [
                      Pill(t('r_counterfeit'), fg: cRed, bg: const Color(0xFFFEE2E2)),
                      if (r['auto_hidden'] == true) Pill(t('r_auto_hidden'), fg: cOrange, bg: const Color(0xFFFFF3EC)),
                    ]),
                  ),
                Text('${r['reason']}${'${r['details'] ?? ''}'.isEmpty ? '' : ' · ${r['details']}'}'),
                Text(when(r['created_at']), style: const TextStyle(color: cMuted, fontSize: 12)),
                Wrap(alignment: WrapAlignment.end, spacing: 4, children: [
                  TextButton(onPressed: () => _close(r, 'none'), child: Text(t(r['auto_hidden'] == true ? 'r_genuine' : 'r_ignore'))),
                  if (r['target_type'] == 'product') TextButton(onPressed: () => _close(r, 'hide_product'), child: Text(t('r_hide'))),
                  TextButton(onPressed: () => _close(r, 'suspend_merchant'), child: Text(t('r_suspend'), style: const TextStyle(color: cRed))),
                ]),
              ]),
          ]);
        },
      );
}

/// Bouton « étiquette » pour commerçant et société
class LabelButton extends StatelessWidget {
  final Map<String, dynamic> order;
  const LabelButton(this.order, {super.key});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: () => parcelLabel(context, order),
        icon: const Icon(Icons.qr_code_2_rounded),
        label: Text(t('label')),
      );
}

/// Ouvre une commande depuis n'importe où
void openOrder(BuildContext context, String id) => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: id)));
