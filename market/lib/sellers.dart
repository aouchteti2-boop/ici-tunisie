// LENA — vendeurs particuliers (objets d'occasion) : choix du type de vendeur, inscription, engagement, état de l'objet.
import 'package:flutter/material.dart';
import 'auth.dart' show PhoneVerifyScreen;
import 'core.dart';
import 'i18n.dart';
import 'launch.dart' show loadTerms;

bool get isIndividualSeller => asMap(AppState.i.me['merchant'])['kind'] == 'individual';

const kConditions = ['new', 'like_new', 'good', 'fair'];

// ================================================================ Choix : commerçant ou particulier
class SellerTypeChooser extends StatelessWidget {
  final Widget proForm;
  final Widget individualForm;
  const SellerTypeChooser({super.key, required this.proForm, required this.individualForm});

  Widget _card(BuildContext context, IconData i, Color c, String title, String sub, List<String> needs, Widget to) => InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => to)),
        child: Box(children: [
          Row(children: [
            CircleAvatar(radius: 24, backgroundColor: c.withValues(alpha: .12), child: Icon(i, color: c)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                Text(sub, style: const TextStyle(color: cMuted)),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded),
          ]),
          const SizedBox(height: 8),
          for (final n in needs)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(children: [Icon(Icons.check_rounded, size: 16, color: c), const SizedBox(width: 6), Expanded(child: Text(n, style: const TextStyle(fontSize: 13)))]),
            ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('sl_title'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(t('sl_sub'), style: const TextStyle(color: cMuted)),
          const SizedBox(height: 12),
          _card(context, Icons.storefront_rounded, cBlue, t('sl_pro'), t('sl_pro_sub'), [t('sl_pro_1'), t('sl_pro_2'), t('sl_pro_3')], proForm),
          _card(context, Icons.person_rounded, cOrange, t('sl_ind'), t('sl_ind_sub'), [t('sl_ind_1'), t('sl_ind_2'), t('sl_ind_3')], individualForm),
          Box(color: const Color(0xFFEFF6FF), children: [
            Text(t('sl_same'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(t('sl_same_sub'), style: const TextStyle(fontSize: 13)),
          ]),
        ]),
      );
}

// ================================================================ Inscription d'un particulier
class IndividualRegister extends StatefulWidget {
  final VoidCallback onDone;
  const IndividualRegister({super.key, required this.onDone});
  @override
  State<IndividualRegister> createState() => _IndividualRegisterState();
}

class _IndividualRegisterState extends State<IndividualRegister> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: '${AppState.i.account['full_name'] ?? ''}');
  late final _phone = TextEditingController(text: '${AppState.i.account['phone'] ?? ''}');
  final _addr = TextEditingController(), _desc = TextEditingController();
  String? _gov, _cin;
  bool _ok = false, _busy = false;
  late final Future<Map<String, dynamic>> _terms = loadTerms().then((x) => asMap(x['individual']));

  bool get _verified => AppState.i.account['phone_verified_at'] != null;

  Future<void> _submit(int version) async {
    if (!_form.currentState!.validate()) return;
    if (!_verified) return toast(context, t('sl_verify_first'), error: true);
    if (_cin == null) return toast(context, t('sl_cin_needed'), error: true);
    if (!_ok) return toast(context, t('sl_accept_needed'), error: true);
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_individual_register', params: {
          'p_name': _name.text.trim(), 'p_phone': _phone.text.trim(), 'p_governorate': _gov, 'p_address': _addr.text.trim(),
          'p_description': _desc.text.trim(), 'p_cin_path': _cin, 'p_version': version,
        }), done: t('m_status_pending'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      await AppState.i.refresh();
      widget.onDone();
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('sl_ind'))),
        body: FutureBuilder(
          future: _terms,
          builder: (_, s) {
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final terms = s.data!;
            return Form(
              key: _form,
              child: ListView(padding: const EdgeInsets.all(16), children: [
                Box(color: const Color(0xFFFFF7F2), children: [Text(t('sl_ind_intro'))]),
                TextFormField(controller: _name, decoration: InputDecoration(labelText: t('sl_name')), validator: vReq),
                const SizedBox(height: 12),
                TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('phone'), prefixText: '+216 '), validator: vPhone),
                ListenableBuilder(
                  listenable: AppState.i,
                  builder: (_, __) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(_verified ? Icons.verified_rounded : Icons.error_outline_rounded, color: _verified ? cGreen : cOrange),
                    title: Text(_verified ? t('phone_verified') : t('sl_verify_first')),
                    trailing: _verified
                        ? null
                        : TextButton(
                            onPressed: () async {
                              await Navigator.push(context, MaterialPageRoute(builder: (_) => const PhoneVerifyScreen()));
                              await AppState.i.refresh();
                              if (mounted) setState(() {});
                            },
                            child: Text(t('sl_verify_btn'))),
                  ),
                ),
                const SizedBox(height: 8),
                GovernorateField(value: _gov, onChanged: (v) => setState(() => _gov = v)),
                const SizedBox(height: 12),
                TextFormField(controller: _addr, decoration: InputDecoration(labelText: t('address')), validator: vReq),
                const SizedBox(height: 12),
                TextFormField(controller: _desc, maxLines: 2, decoration: InputDecoration(labelText: t('sl_what'))),
                const SizedBox(height: 12),
                Box(children: [
                  Text(t('sl_cin'), style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text(t('sl_cin_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final p = await pickAndUpload(context, bucket: 'mk-private');
                      if (p != null) setState(() => _cin = p);
                    },
                    icon: Icon(_cin == null ? Icons.badge_outlined : Icons.check_circle_rounded, color: _cin == null ? null : cGreen),
                    label: Text(_cin == null ? t('sl_cin_btn') : t('sl_cin_done')),
                  ),
                ]),
                Box(children: [
                  Text(t('sl_contract'), style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Text('${terms['text'] ?? ''}', style: const TextStyle(height: 1.45)),
                  for (final c in (terms['conditions'] as List? ?? const []))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [const Icon(Icons.check_circle_outline_rounded, size: 18, color: cGreen), const SizedBox(width: 8), Expanded(child: Text('$c'))]),
                    ),
                  CheckboxListTile(contentPadding: EdgeInsets.zero, value: _ok, onChanged: (v) => setState(() => _ok = v == true), title: Text(t('sl_accept'))),
                ]),
                MainButton(t('sl_send'), busy: _busy, onPressed: () => _submit((terms['version'] as num? ?? 1).toInt())),
              ]),
            );
          },
        ),
      );
}

// ================================================================ Engagement du particulier (si les conditions changent)
class IndividualTermsBanner extends StatefulWidget {
  const IndividualTermsBanner({super.key});
  @override
  State<IndividualTermsBanner> createState() => _IndividualTermsBannerState();
}

class _IndividualTermsBannerState extends State<IndividualTermsBanner> {
  Map<String, dynamic>? _t;
  @override
  void initState() {
    super.initState();
    loadTerms().then((x) {
      if (mounted) setState(() => _t = asMap(x['individual']));
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final cur = (_t?['version'] as num?)?.toInt();
    final mine = (asMap(AppState.i.me['merchant'])['individual_terms_version'] as num?)?.toInt();
    if (cur == null || mine == cur) return const SizedBox.shrink();
    return Box(color: const Color(0xFFFFF4EC), children: [
      Text(t('sl_terms_changed'), style: const TextStyle(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text('${_t!['text'] ?? ''}', style: const TextStyle(fontSize: 13, height: 1.4)),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: () async {
          if (await run(context, () => sb.rpc('mk_individual_accept_terms', params: {'p_version': cur}), done: t('tr_accepted'))) {
            await AppState.i.refresh();
            if (mounted) setState(() {});
          }
        },
        child: Text(t('sl_accept')),
      ),
    ]);
  }
}

// ================================================================ État de l'objet (éditeur + fiche)
class ConditionPicker extends StatelessWidget {
  final String? value;
  final TextEditingController defects;
  final ValueChanged<String> onChanged;
  const ConditionPicker({super.key, required this.value, required this.defects, required this.onChanged});
  @override
  Widget build(BuildContext context) => Box(children: [
        Text(t('cd_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
        Text(t('cd_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in kConditions) ChoiceChip(label: Text(t('cd_$c')), selected: (value ?? 'good') == c, onSelected: (_) => onChanged(c)),
        ]),
        const SizedBox(height: 10),
        TextField(controller: defects, maxLines: 2, maxLength: 500, decoration: InputDecoration(labelText: t('cd_defects'), helperText: t('cd_defects_hint'))),
      ]);
}

class ConditionBadge extends StatelessWidget {
  final Map<String, dynamic> product;
  final Map<String, dynamic> merchant;
  const ConditionBadge({super.key, required this.product, required this.merchant});
  @override
  Widget build(BuildContext context) {
    final ind = merchant['kind'] == 'individual';
    final c = product['condition'] as String?;
    if (!ind && (c == null || c == 'new')) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          if (ind) Pill(t('sl_badge'), fg: Colors.white, bg: cOrange, icon: Icons.person_rounded),
          if (c != null) Pill(t('cd_$c'), fg: c == 'new' || c == 'like_new' ? cGreen : cNavy),
        ]),
        if ('${product['defects'] ?? ''}'.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 6), child: Text('${t('cd_defects')} : ${product['defects']}', style: const TextStyle(color: cMuted))),
        if (ind)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFFFF7F2), borderRadius: BorderRadius.circular(14)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.shield_rounded, color: cOrange, size: 20),
              const SizedBox(width: 8),
              Expanded(child: Text(t('sl_buyer_note'), style: const TextStyle(fontSize: 13))),
            ]),
          ),
      ]),
    );
  }
}

// ================================================================ Particulier → commerçant
class UpgradeCard extends StatelessWidget {
  const UpgradeCard({super.key});
  @override
  Widget build(BuildContext context) {
    if (!isIndividualSeller) return const SizedBox.shrink();
    final req = asMap(asMap(AppState.i.me['merchant'])['upgrade_request']);
    final st = req['status'];
    return Box(color: st == 'rejected' ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF), children: [
      Row(children: [
        const Icon(Icons.storefront_rounded, color: cBlue),
        const SizedBox(width: 8),
        Expanded(child: Text(t('up_title'), style: const TextStyle(fontWeight: FontWeight.w900))),
        if (st != null) Pill(t('up_st_$st'), fg: st == 'rejected' ? cRed : cOrange),
      ]),
      const SizedBox(height: 4),
      Text(st == 'pending' ? t('up_pending') : t('up_sub'), style: const TextStyle(fontSize: 13)),
      if (st == 'rejected' && '${req['note'] ?? ''}'.isNotEmpty) Text('LENA : ${req['note']}', style: const TextStyle(color: cRed)),
      if (st != 'pending')
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UpgradeScreen())),
            child: Text(st == 'rejected' ? t('up_retry') : t('up_btn')),
          ),
        ),
    ]);
  }
}

class UpgradeScreen extends StatefulWidget {
  const UpgradeScreen({super.key});
  @override
  State<UpgradeScreen> createState() => _UpgradeScreenState();
}

class _UpgradeScreenState extends State<UpgradeScreen> {
  final _rne = TextEditingController(), _tax = TextEditingController();
  late final _name = TextEditingController(text: '${asMap(AppState.i.me['merchant'])['name'] ?? ''}');
  String? _doc;
  bool _busy = false;

  Future<void> _send() async {
    if (_rne.text.trim().length < 3 && _tax.text.trim().length < 3) return toast(context, t('up_need_id'), error: true);
    if (_doc == null) return toast(context, t('up_need_doc'), error: true);
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_individual_upgrade_request', params: {
          'p_rne': _rne.text.trim(), 'p_tax': _tax.text.trim(), 'p_doc_path': _doc, 'p_name': _name.text.trim()}), done: t('up_sent'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      await AppState.i.refresh();
      if (mounted) Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('up_title'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Box(color: const Color(0xFFEFF6FF), children: [
            Text(t('up_keep'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(t('up_gain'), style: const TextStyle(fontSize: 13)),
          ]),
          TextField(controller: _name, decoration: InputDecoration(labelText: t('m_business_name'))),
          const SizedBox(height: 12),
          TextField(controller: _rne, decoration: InputDecoration(labelText: t('m_rne'))),
          const SizedBox(height: 12),
          TextField(controller: _tax, decoration: InputDecoration(labelText: t('m_tax'))),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final p = await pickAndUpload(context, bucket: 'mk-private');
              if (p != null) setState(() => _doc = p);
            },
            icon: Icon(_doc == null ? Icons.description_outlined : Icons.check_circle_rounded, color: _doc == null ? null : cGreen),
            label: Text(_doc == null ? t('up_doc') : t('up_doc_done')),
          ),
          const SizedBox(height: 16),
          MainButton(t('up_send'), busy: _busy, onPressed: _send),
        ]),
      );
}

class AdminUpgrades extends StatefulWidget {
  const AdminUpgrades({super.key});
  @override
  State<AdminUpgrades> createState() => _AdminUpgradesState();
}

class _AdminUpgradesState extends State<AdminUpgrades> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_admin_upgrades').then(asList);
  void _reload() => setState(() => _f = sb.rpc('mk_admin_upgrades').then(asList));

  Future<void> _decide(Map<String, dynamic> m, bool ok) async {
    final note = await askText(context, ok ? t('up_accept') : t('reject'), label: t('a_note'), required: !ok);
    if (note == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_upgrade_decide', params: {'p_merchant': m['id'], 'p_accept': ok, 'p_note': note}), done: t('saved'))) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) return EmptyState(errText(s.error!));
          final l = s.data ?? [];
          if (l.isEmpty) return EmptyState(t('empty'));
          return ListView(padding: const EdgeInsets.all(16), children: [
            for (final m in l)
              Box(children: [
                Text('${m['name']}', style: const TextStyle(fontWeight: FontWeight.w900)),
                Text('${m['phone'] ?? ''} · ${m['governorate'] ?? ''} · ${m['delivered'] ?? 0} ${t('c_k_delivered')}', style: const TextStyle(color: cMuted)),
                const SizedBox(height: 6),
                Text('${t('m_rne')} : ${asMap(m['request'])['rne'] ?? '—'}\n${t('m_tax')} : ${asMap(m['request'])['tax_id'] ?? '—'}'
                    '${asMap(m['request'])['name'] != null ? '\n${t('m_business_name')} : ${asMap(m['request'])['name']}' : ''}'),
                Wrap(alignment: WrapAlignment.end, spacing: 6, children: [
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await openUrl(await sb.storage.from('mk-private').createSignedUrl('${asMap(m['request'])['doc_path']}', 600));
                      } catch (e) {
                        if (context.mounted) toast(context, errText(e), error: true);
                      }
                    },
                    icon: const Icon(Icons.description_outlined),
                    label: Text(t('up_see_doc')),
                  ),
                  TextButton(onPressed: () => _decide(m, false), child: Text(t('reject'), style: const TextStyle(color: cRed))),
                  FilledButton(onPressed: () => _decide(m, true), child: Text(t('up_accept'))),
                ]),
              ]),
          ]);
        },
      );
}
