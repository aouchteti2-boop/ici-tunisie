// LENA – avant lancement : conditions commerçant, accord de vente, erreurs de l'app, alertes, code de sécurité admin,
// confidentialité (promos, taille du texte, supprimer mes données), boutique fermée, recherches récentes.
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core.dart';
import 'i18n.dart';
import 'sellers.dart';

const _build = String.fromEnvironment('BUILD', defaultValue: 'dev');

// ================================================================ Erreurs de l'application → journal (sans service payant)
DateTime _lastErr = DateTime(2000);
void reportError(Object e, StackTrace? s, {String page = ''}) {
  final now = DateTime.now();
  if (now.difference(_lastErr) < const Duration(seconds: 5)) return; // pas de rafale
  _lastErr = now;
  final msg = e.toString();
  if (msg.contains('SocketException') || msg.contains('Failed host lookup') || msg.contains('XMLHttpRequest')) return; // réseau = pas un bug
  unawaited(sb.rpc('mk_log_error', params: {
    'p_message': msg.length > 500 ? msg.substring(0, 500) : msg,
    'p_stack': s?.toString().split('\n').take(15).join('\n'),
    'p_build': _build.length > 12 ? _build.substring(0, 12) : _build,
    'p_page': page,
  }).then((_) {}, onError: (_) {}));
}

void installErrorReporting() {
  errorHook = (e, s, where) => reportError(e, s, page: where);
  final prev = FlutterError.onError;
  FlutterError.onError = (d) {
    prev?.call(d);
    reportError(d.exception, d.stack, page: d.library ?? '');
  };
  PlatformDispatcher.instance.onError = (e, s) {
    reportError(e, s, page: 'async');
    return true;
  };
}

/// L'app est visible ? (on n'interroge pas le serveur quand elle est en arrière-plan)
bool get appVisible {
  final s = WidgetsBinding.instance.lifecycleState;
  return s == null || s == AppLifecycleState.resumed;
}

// ================================================================ Conditions LENA (commerçant) + accord de vente (client)
Future<Map<String, dynamic>> loadTerms() async => asMap(await sb.rpc('mk_terms'));

class MerchantTermsBanner extends StatefulWidget {
  const MerchantTermsBanner({super.key});
  @override
  State<MerchantTermsBanner> createState() => _MerchantTermsBannerState();
}

class _MerchantTermsBannerState extends State<MerchantTermsBanner> {
  int? _current;
  @override
  void initState() {
    super.initState();
    loadTerms().then((t) {
      if (mounted) setState(() => _current = (asMap(t['merchant'])['version'] as num?)?.toInt());
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (isIndividualSeller) return const IndividualTermsBanner();
    final mine = (asMap(AppState.i.me['merchant'])['terms_version'] as num?)?.toInt();
    if (_current == null || mine == _current) return const SizedBox.shrink();
    return Box(color: const Color(0xFFFFF4EC), children: [
      Row(children: [
        const Icon(Icons.gavel_rounded, color: cOrange),
        const SizedBox(width: 10),
        Expanded(child: Text(t('tr_banner'), style: const TextStyle(fontWeight: FontWeight.w800))),
      ]),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const MerchantTermsScreen()));
          if (mounted) setState(() {});
        },
        child: Text(t('tr_read')),
      ),
    ]);
  }
}

class MerchantTermsScreen extends StatefulWidget {
  const MerchantTermsScreen({super.key});
  @override
  State<MerchantTermsScreen> createState() => _MerchantTermsScreenState();
}

class _MerchantTermsScreenState extends State<MerchantTermsScreen> {
  late final Future<Map<String, dynamic>> _f = loadTerms();
  bool _ok = false;
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('tr_title'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final m = asMap(s.data!['merchant']);
            final mine = (asMap(AppState.i.me['merchant'])['terms_version'] as num?)?.toInt();
            final accepted = mine != null && mine == (m['version'] as num?)?.toInt();
            return ListView(padding: const EdgeInsets.all(16), children: [
              Box(children: [Text('${m['text'] ?? ''}', style: const TextStyle(height: 1.5))]),
              Box(children: [
                Text(t('tr_conditions'), style: const TextStyle(fontWeight: FontWeight.w900)),
                const SizedBox(height: 6),
                Text(t('tr_conditions_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
                for (final c in asList(m['conditions']).isEmpty ? const [] : (m['conditions'] as List))
                  Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [
                    const Icon(Icons.check_circle_outline_rounded, size: 18, color: cGreen),
                    const SizedBox(width: 8),
                    Expanded(child: Text('$c')),
                  ])),
              ]),
              Text(tf('tr_version', {'v': m['version']}), style: const TextStyle(color: cMuted, fontSize: 12)),
              const SizedBox(height: 10),
              if (accepted)
                Box(color: const Color(0xFFEAF7EF), children: [Text('✅ ${t('tr_accepted')}', style: const TextStyle(fontWeight: FontWeight.w800))])
              else ...[
                CheckboxListTile(contentPadding: EdgeInsets.zero, value: _ok, onChanged: (v) => setState(() => _ok = v == true), title: Text(t('tr_accept_box'))),
                MainButton(t('tr_accept'), onPressed: !_ok
                    ? null
                    : () async {
                        if (await run(context, () => sb.rpc('mk_merchant_accept_terms', params: {'p_version': m['version']}), done: t('tr_accepted'))) {
                          await AppState.i.refresh();
                          if (context.mounted) Navigator.pop(context);
                        }
                      }),
              ],
            ]);
          },
        ),
      );
}

/// Liste des conditions vérifiées par l'admin (dans la fiche du commerçant)
class MerchantChecklist extends StatefulWidget {
  final String merchantId;
  const MerchantChecklist({super.key, required this.merchantId});
  @override
  State<MerchantChecklist> createState() => _MerchantChecklistState();
}

class _MerchantChecklistState extends State<MerchantChecklist> {
  Map<String, dynamic>? _d;
  Map<String, dynamic> _checks = {};
  @override
  void initState() {
    super.initState();
    sb.rpc('mk_admin_merchant_terms', params: {'p_id': widget.merchantId}).then((r) {
      if (!mounted) return;
      setState(() {
        _d = asMap(r);
        _checks = Map<String, dynamic>.from(asMap(_d!['checks']));
      });
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const LinearProgressIndicator();
    final cur = asMap(d['current']);
    final accepted = d['terms_version'] != null && d['terms_version'] == cur['version'];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(t('tr_admin_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
      Text(accepted ? '✅ ${tf('tr_admin_accepted', {'d': when(d['terms_accepted_at'])})}' : '⏳ ${t('tr_admin_not_accepted')}',
          style: TextStyle(color: accepted ? cGreen : cOrange, fontWeight: FontWeight.w700, fontSize: 12.5)),
      for (final c in (cur['conditions'] as List? ?? const []))
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          value: _checks['$c'] == true,
          title: Text('$c'),
          onChanged: (v) async {
            setState(() => _checks['$c'] = v == true);
            await run(context, () => sb.rpc('mk_admin_merchant_checks', params: {'p_id': widget.merchantId, 'p_checks': _checks}));
          },
        ),
      Text(t('tr_admin_hint'), style: const TextStyle(color: cMuted, fontSize: 11.5)),
    ]);
  }
}

/// Admin : texte des conditions commerçant + accord de vente client
class AdminTermsEditor extends StatefulWidget {
  const AdminTermsEditor({super.key});
  @override
  State<AdminTermsEditor> createState() => _AdminTermsEditorState();
}

class _AdminTermsEditorState extends State<AdminTermsEditor> {
  final _mText = TextEditingController(), _mCond = TextEditingController();
  final _ret = TextEditingController(), _del = TextEditingController(), _war = TextEditingController();
  int? _mv, _sv;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    loadTerms().then((d) {
      final m = asMap(d['merchant']), s = asMap(d['sale']);
      if (!mounted) return;
      setState(() {
        _mText.text = '${m['text'] ?? ''}';
        _mCond.text = [for (final c in (m['conditions'] as List? ?? const [])) '$c'].join('\n');
        _ret.text = '${s['returns'] ?? ''}';
        _del.text = '${s['delivery'] ?? ''}';
        _war.text = '${s['warranty'] ?? ''}';
        _mv = (m['version'] as num?)?.toInt();
        _sv = (s['version'] as num?)?.toInt();
        _loaded = true;
      });
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Box(color: cSoft, children: [Text(t('te_intro'))]),
      SectionTitle('${t('te_merchant')} · v${_mv ?? 0}'),
      TextField(controller: _mText, minLines: 5, maxLines: 12, decoration: InputDecoration(labelText: t('te_text'))),
      const SizedBox(height: 10),
      TextField(controller: _mCond, minLines: 4, maxLines: 10, decoration: InputDecoration(labelText: t('te_conditions'), helperText: t('te_conditions_hint'))),
      const SizedBox(height: 10),
      MainButton(t('te_publish'), onPressed: () async {
        final conds = _mCond.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        await run(context, () async {
          final v = await sb.rpc('mk_admin_terms_save', params: {'p_kind': 'merchant', 'p_value': {'text': _mText.text.trim(), 'conditions': conds}});
          if (mounted) setState(() => _mv = (v as num?)?.toInt());
        }, done: t('te_published'));
      }),
      const SizedBox(height: 20),
      SectionTitle('${t('te_sale')} · v${_sv ?? 0}'),
      TextField(controller: _ret, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: t('te_returns'))),
      const SizedBox(height: 8),
      TextField(controller: _del, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: t('te_delivery'))),
      const SizedBox(height: 8),
      TextField(controller: _war, minLines: 2, maxLines: 5, decoration: InputDecoration(labelText: t('te_warranty'))),
      const SizedBox(height: 10),
      MainButton(t('te_publish'), onPressed: () async {
        await run(context, () async {
          final v = await sb.rpc('mk_admin_terms_save', params: {'p_kind': 'sale', 'p_value': {'returns': _ret.text.trim(), 'delivery': _del.text.trim(), 'warranty': _war.text.trim()}});
          if (mounted) setState(() => _sv = (v as num?)?.toInt());
        }, done: t('te_published'));
      }),
      const SizedBox(height: 8),
      Text(t('te_versions'), style: const TextStyle(color: cMuted, fontSize: 12)),
    ]);
  }
}

/// Case « J'accepte l'accord de vente LENA » + lecture du texte
class SaleTermsBox extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const SaleTermsBox({super.key, required this.value, required this.onChanged});

  static Future<void> show(BuildContext context) async {
    final d = await loadTerms().catchError((_) => <String, dynamic>{});
    final s = asMap(d['sale']);
    if (!context.mounted) return;
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (b) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(t('st_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              const SizedBox(height: 12),
              for (final k in const ['delivery', 'returns', 'warranty'])
                if ('${s[k] ?? ''}'.isNotEmpty) ...[
                  Text(t('te_$k'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  Padding(padding: const EdgeInsets.only(bottom: 10, top: 2), child: Text('${s[k]}', style: const TextStyle(height: 1.45))),
                ],
              Text(t('st_kept'), style: const TextStyle(color: cMuted, fontSize: 12)),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Checkbox(value: value, onChanged: (v) => onChanged(v == true)),
        Expanded(
          child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(t('st_accept')),
            TextButton(onPressed: () => show(context), child: Text(t('st_read'))),
          ]),
        ),
      ]);
}

/// Accord gardé avec une commande depuis un lien
class RequestAgreementTile extends StatelessWidget {
  final Map<String, dynamic> agreement;
  const RequestAgreementTile(this.agreement, {super.key});
  @override
  Widget build(BuildContext context) {
    if (agreement.isEmpty) return const SizedBox.shrink();
    final terms = asMap(agreement['terms']);
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      leading: const Icon(Icons.handshake_outlined, color: cGreen),
      title: Text(t('st_kept_title'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
      subtitle: Text(when(agreement['accepted_at']), style: const TextStyle(fontSize: 12)),
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${agreement['item'] ?? ''} × ${agreement['qty'] ?? 1}${'${agreement['options'] ?? ''}'.isNotEmpty ? ' · ${agreement['options']}' : ''}'),
        if (agreement['final_total'] != null) Text('${t('total')} : ${money(agreement['final_total'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
        for (final k in const ['delivery', 'returns', 'warranty'])
          if ('${terms[k] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${t('te_$k')} : ${terms[k]}', style: const TextStyle(fontSize: 12.5, color: cMuted))),
      ],
    );
  }
}

// ================================================================ Admin : erreurs de l'app + alertes et limites
class AdminErrors extends StatefulWidget {
  const AdminErrors({super.key});
  @override
  State<AdminErrors> createState() => _AdminErrorsState();
}

class _AdminErrorsState extends State<AdminErrors> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_admin_errors').then(asList);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return RefreshIndicator(
            onRefresh: () async => setState(() => _f = sb.rpc('mk_admin_errors').then(asList)),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              Box(color: cSoft, children: [Text(t('er_intro'))]),
              if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
              if (s.connectionState == ConnectionState.done && l.isEmpty) EmptyState(t('er_none'), icon: Icons.check_circle_outline_rounded),
              for (final e in l)
                Box(children: [
                  Row(children: [
                    Pill('×${e['count']}', fg: Colors.white, bg: (e['count'] as num? ?? 0) >= 10 ? cRed : cOrange),
                    const SizedBox(width: 8),
                    Expanded(child: Text(tf('er_users', {'n': e['users']}), style: const TextStyle(color: cMuted, fontSize: 12))),
                    Text(when(e['last']), style: const TextStyle(color: cMuted, fontSize: 12)),
                  ]),
                  const SizedBox(height: 6),
                  SelectableText('${e['message']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  Text('build ${e['build'] ?? '?'} · ${e['page'] ?? ''}', style: const TextStyle(color: cMuted, fontSize: 11)),
                  if ('${e['stack'] ?? ''}'.isNotEmpty)
                    TextButton.icon(
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: '${e['message']}\n${e['stack']}'));
                        toast(context, t('copied'));
                      },
                      icon: const Icon(Icons.copy_rounded, size: 16),
                      label: Text(t('er_copy')),
                    ),
                ]),
            ]),
          );
        },
      );
}

class AdminLimits extends StatefulWidget {
  const AdminLimits({super.key});
  @override
  State<AdminLimits> createState() => _AdminLimitsState();
}

class _AdminLimitsState extends State<AdminLimits> {
  Map<String, dynamic> _prot = {}, _health = {};
  bool _loaded = false;
  final _c = <String, TextEditingController>{};

  static const _protKeys = ['max_orders_per_day', 'new_shop_open_max', 'refusal_limit', 'return_days'];
  static const _healthKeys = ['cash_limit', 'company_hours', 'stuck_hours', 'no_orders_hours', 'errors_per_hour'];

  @override
  void initState() {
    super.initState();
    sb.rpc('mk_admin_settings').then((r) {
      final d = asMap(r);
      if (!mounted) return;
      setState(() {
        _prot = asMap(d['protection']);
        _health = asMap(d['health']);
        for (final k in _protKeys) _c[k] = TextEditingController(text: '${_prot[k] ?? ''}');
        for (final k in _healthKeys) _c[k] = TextEditingController(text: '${_health[k] ?? ''}');
        _loaded = true;
      });
    }, onError: (e) {
      if (mounted) toast(context, errText(e), error: true);
    });
  }

  Map<String, dynamic> _values(Map<String, dynamic> base, List<String> keys) => {
        ...base,
        for (final k in keys)
          if (num.tryParse(_c[k]!.text.trim()) != null) k: num.parse(_c[k]!.text.trim()),
      };

  Widget _field(String k) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(controller: _c[k], keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('lm_$k'), helperText: t('lm_${k}_hint'), helperMaxLines: 2)),
      );

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const Center(child: CircularProgressIndicator());
    return ListView(padding: const EdgeInsets.all(16), children: [
      Box(color: cSoft, children: [Text(t('lm_intro'))]),
      SectionTitle(t('lm_protection')),
      for (final k in _protKeys) _field(k),
      MainButton(t('save'), onPressed: () => run(context, () => sb.rpc('mk_admin_settings_set', params: {'p_key': 'protection', 'p_value': _values(_prot, _protKeys)}), done: t('saved'))),
      const SizedBox(height: 20),
      SectionTitle(t('lm_health')),
      for (final k in _healthKeys) _field(k),
      MainButton(t('save'), onPressed: () => run(context, () => sb.rpc('mk_admin_settings_set', params: {'p_key': 'health', 'p_value': _values(_health, _healthKeys)}), done: t('saved'))),
    ]);
  }
}

// ================================================================ Code de sécurité (2 étapes) pour l'admin et l'équipe
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});
  @override
  State<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends State<SecurityScreen> {
  List<Factor> _factors = [];
  AuthMFAEnrollResponse? _enroll;
  final _code = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await sb.auth.mfa.listFactors();
      if (mounted) setState(() => _factors = r.totp);
    } catch (e, st) { logError(e, 'launch', st); }
  }

  bool get _on => _factors.any((f) => f.status == FactorStatus.verified);

  Future<void> _start() async {
    setState(() => _busy = true);
    await run(context, () async {
      for (final f in _factors.where((f) => f.status != FactorStatus.verified)) {
        await sb.auth.mfa.unenroll(f.id);
      }
      _enroll = await sb.auth.mfa.enroll(factorType: FactorType.totp, issuer: 'LENA', friendlyName: 'LENA ${DateTime.now().millisecondsSinceEpoch}');
    });
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _verify() async {
    final e = _enroll;
    if (e == null) return;
    setState(() => _busy = true);
    final ok = await run(context, () => sb.auth.mfa.challengeAndVerify(factorId: e.id, code: _code.text.trim()), done: t('mfa_on'));
    if (ok) {
      _enroll = null;
      _code.clear();
      await _load();
      await AppState.i.refresh();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final e = _enroll;
    return Scaffold(
      appBar: AppBar(title: Text(t('mfa_title'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Box(color: cSoft, children: [Text(t('mfa_intro'))]),
        if (_on && e == null) ...[
          Box(color: const Color(0xFFEAF7EF), children: [Text('✅ ${t('mfa_on')}', style: const TextStyle(fontWeight: FontWeight.w800))]),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: cRed),
            onPressed: _busy
                ? null
                : () async {
                    final yes = await confirmDialog(context, t('mfa_off_confirm'));
                    if (!yes || !context.mounted) return;
                    await run(context, () async {
                      for (final f in _factors) {
                        await sb.auth.mfa.unenroll(f.id);
                      }
                    }, done: t('mfa_off'));
                    await _load();
                    await AppState.i.refresh();
                  },
            icon: const Icon(Icons.lock_open_rounded),
            label: Text(t('mfa_turn_off')),
          ),
        ] else if (e == null)
          MainButton(t('mfa_turn_on'), onPressed: _busy ? null : _start)
        else ...[
          Text(t('mfa_step1'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Box(children: [
            SelectableText(e.totp?.secret ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, letterSpacing: 1.5)),
            Row(children: [
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: e.totp?.secret ?? ''));
                  toast(context, t('copied'));
                },
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: Text(t('mfa_copy')),
              ),
              TextButton.icon(onPressed: () => openUrl(e.totp?.uri ?? ''), icon: const Icon(Icons.open_in_new_rounded, size: 16), label: Text(t('mfa_open_app'))),
            ]),
          ]),
          Text(t('mfa_step2'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          TextField(controller: _code, keyboardType: TextInputType.number, maxLength: 6, decoration: InputDecoration(labelText: t('mfa_code'))),
          MainButton(t('mfa_confirm'), onPressed: _busy ? null : _verify),
        ],
      ]),
    );
  }
}

/// Avant le centre de contrôle : demander le code quand il est activé
class AdminCodeGate extends StatefulWidget {
  const AdminCodeGate({super.key});
  @override
  State<AdminCodeGate> createState() => _AdminCodeGateState();
}

class _AdminCodeGateState extends State<AdminCodeGate> {
  final _code = TextEditingController();
  bool _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    await run(context, () async {
      final f = (await sb.auth.mfa.listFactors()).totp.firstWhere((x) => x.status == FactorStatus.verified);
      await sb.auth.mfa.challengeAndVerify(factorId: f.id, code: _code.text.trim());
      await AppState.i.refresh();
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(24), children: [
        const SizedBox(height: 40),
        const Icon(Icons.shield_rounded, size: 64, color: cNavy),
        const SizedBox(height: 12),
        Text(t('mfa_gate'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        const SizedBox(height: 6),
        Text(t('mfa_gate_sub'), textAlign: TextAlign.center, style: const TextStyle(color: cMuted)),
        const SizedBox(height: 20),
        TextField(controller: _code, autofocus: true, keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, letterSpacing: 6, fontWeight: FontWeight.w900), onSubmitted: (_) => _go()),
        MainButton(t('mfa_confirm'), onPressed: _busy ? null : _go),
      ]);
}

// ================================================================ Confidentialité et confort (Profil)
class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});
  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  @override
  Widget build(BuildContext context) {
    final acc = AppState.i.account;
    final promo = acc['notif_promo'] != false;
    final isAdmin = AppState.i.me['admin'] == true || (AppState.i.me['staff'] as List? ?? const []).isNotEmpty || AppState.i.me['admin_needs_code'] == true;
    return Scaffold(
      appBar: AppBar(title: Text(t('pv_title'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Box(children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: promo,
            title: Text(t('pv_promo')),
            subtitle: Text(t('pv_promo_sub')),
            onChanged: (v) async {
              if (await run(context, () => sb.rpc('mk_save_prefs', params: {'p_promo': v}))) {
                await AppState.i.refresh();
                if (mounted) setState(() {});
              }
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: AppState.i.bigText,
            title: Text(t('pv_big')),
            subtitle: Text(t('pv_big_sub')),
            onChanged: (v) async {
              await AppState.i.setBigText(v);
              if (mounted) setState(() {});
            },
          ),
        ]),
        if (isAdmin)
          Box(padding: const EdgeInsets.all(6), children: [
            ListTile(
              leading: const Icon(Icons.shield_rounded, color: cNavy),
              title: Text(t('mfa_title')),
              subtitle: Text(t('mfa_short')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SecurityScreen())),
            ),
          ]),
        Box(color: const Color(0xFFFEF2F2), children: [
          Text(t('pv_delete'), style: const TextStyle(fontWeight: FontWeight.w900, color: cRed)),
          const SizedBox(height: 4),
          Text(t('pv_delete_sub'), style: const TextStyle(fontSize: 12.5)),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: cRed),
            onPressed: () async {
              final yes = await confirmDialog(context, t('pv_delete_confirm'));
              if (!yes || !context.mounted) return;
              if (await run(context, () => sb.rpc('mk_delete_my_account'), done: t('pv_deleted'))) {
                await sb.auth.signOut();
                await AppState.i.refresh();
                if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
              }
            },
            icon: const Icon(Icons.delete_forever_rounded),
            label: Text(t('pv_delete_btn')),
          ),
        ]),
      ]),
    );
  }
}

Future<bool> confirmDialog(BuildContext context, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('confirm'))),
        ],
      ),
    ) ==
    true;

// ================================================================ Boutique fermée (vacances)
class ShopClosedBox extends StatefulWidget {
  const ShopClosedBox({super.key});
  @override
  State<ShopClosedBox> createState() => _ShopClosedBoxState();
}

class _ShopClosedBoxState extends State<ShopClosedBox> {
  @override
  Widget build(BuildContext context) {
    final m = asMap(AppState.i.me['merchant']);
    final until = DateTime.tryParse('${m['closed_until'] ?? ''}');
    final closed = until != null && !until.isBefore(DateUtils.dateOnly(DateTime.now()));
    return Box(color: closed ? const Color(0xFFFFF4EC) : null, children: [
      Row(children: [
        Icon(closed ? Icons.store_mall_directory_outlined : Icons.storefront_rounded, color: closed ? cOrange : cGreen),
        const SizedBox(width: 10),
        Expanded(
          child: Text(closed ? tf('cl_closed_until', {'d': '${until.day}/${until.month}'}) : t('cl_open'), style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        if (closed)
          TextButton(
            onPressed: () async {
              if (await run(context, () => sb.rpc('mk_merchant_vacation', params: {'p_until': null, 'p_note': null}), done: t('cl_reopened'))) {
                await AppState.i.refresh();
                if (mounted) setState(() {});
              }
            },
            child: Text(t('cl_reopen')),
          )
        else
          TextButton(
            onPressed: () async {
              final d = await showDatePicker(context: context, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 90)), initialDate: DateTime.now().add(const Duration(days: 1)));
              if (d == null || !context.mounted) return;
              final note = await askText(context, t('cl_note'), label: t('cl_note_hint'));
              if (!context.mounted) return;
              final iso = '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
              if (await run(context, () => sb.rpc('mk_merchant_vacation', params: {'p_until': iso, 'p_note': note ?? ''}), done: t('cl_closed_ok'))) {
                await AppState.i.refresh();
                if (mounted) setState(() {});
              }
            },
            child: Text(t('cl_close')),
          ),
      ]),
      if (!closed) Text(t('cl_sub'), style: const TextStyle(color: cMuted, fontSize: 12)),
    ]);
  }
}

/// Bandeau pour le client : boutique fermée jusqu'au …
class ClosedBanner extends StatelessWidget {
  final Map<String, dynamic> merchant;
  const ClosedBanner(this.merchant, {super.key});
  @override
  Widget build(BuildContext context) {
    final until = DateTime.tryParse('${merchant['closed_until'] ?? ''}');
    if (until == null) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: const Color(0xFFFFF4EC), borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        const Icon(Icons.event_busy_rounded, color: cOrange),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '${tf('cl_client', {'d': '${until.day}/${until.month}'})}${'${merchant['closed_note'] ?? ''}'.isNotEmpty ? ' · ${merchant['closed_note']}' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ]),
    );
  }
}

// ================================================================ Recherches récentes
class RecentSearches {
  static const _k = 'mk_recent_searches';
  static Future<List<String>> load() async => (await SharedPreferences.getInstance()).getStringList(_k) ?? const [];
  static Future<void> add(String q) async {
    q = q.trim();
    if (q.length < 2) return;
    final p = await SharedPreferences.getInstance();
    final l = [q, ...(p.getStringList(_k) ?? const <String>[]).where((x) => x.toLowerCase() != q.toLowerCase())].take(8).toList();
    await p.setStringList(_k, l);
  }

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_k);
}

/// Merchant : taux de refus et produits épuisés (stats 30 jours)
class MerchantStatsCard extends StatelessWidget {
  const MerchantStatsCard({super.key});
  @override
  Widget build(BuildContext context) => Fetch(
        id: 'mk_merchant_health:${{'p_days': 30}}',
        load: () => sb.rpc('mk_merchant_health', params: {'p_days': 30}).then(asMap),        builder: (_, s) {
          final d = s.data;
          if (d == null) return const SizedBox.shrink();
          final orders = (d['orders'] as num? ?? 0).toInt();
          final rej = (d['rejected'] as num? ?? 0).toInt(), ref = (d['refused'] as num? ?? 0).toInt();
          final pct = orders == 0 ? 0 : ((rej + ref) * 100 / orders).round();
          return Box(children: [
            Text(t('ms_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Kpi('$orders', t('ms_orders'))),
              const SizedBox(width: 8),
              Expanded(child: Kpi('$pct%', t('ms_refusals'), color: pct >= 30 ? cRed : cGreen)),
              const SizedBox(width: 8),
              Expanded(child: Kpi(d['accept_minutes'] == null ? '—' : '${d['accept_minutes']} min', t('ms_accept'))),
            ]),
            if (pct >= 30) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('ms_warn'), style: const TextStyle(color: cRed, fontSize: 12.5))),
          ]);
        },
      );
}
