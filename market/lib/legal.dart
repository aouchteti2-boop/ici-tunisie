// LENA — comité juridique : avocats (nom, e-mail, téléphone) alertés quand un litige passe au juridique.
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';

class AdminLegalCommittee extends StatefulWidget {
  const AdminLegalCommittee({super.key});
  @override
  State<AdminLegalCommittee> createState() => _AdminLegalCommitteeState();
}

class _AdminLegalCommitteeState extends State<AdminLegalCommittee> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() => sb.rpc('mk_admin_legal_members').then(asMap);
  void _reload() => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? m]) async {
    final name = TextEditingController(text: '${m?['name'] ?? ''}');
    final email = TextEditingController(text: '${m?['email'] ?? ''}');
    final phone = TextEditingController(text: '${m?['phone'] ?? ''}');
    final role = TextEditingController(text: '${m?['role'] ?? ''}');
    var active = m?['active'] != false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => StatefulBuilder(
        builder: (b, set) => AlertDialog(
          title: Text(m == null ? t('lg_add') : t('lg_edit')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: name, decoration: InputDecoration(labelText: t('lg_name'))),
              TextField(controller: role, decoration: InputDecoration(labelText: t('lg_role'))),
              TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: t('email'))),
              TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('phone'), prefixText: '+216 ')),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: active, onChanged: (v) => set(() => active = v), title: Text(t('lg_active'))),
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
    if (await run(context, () => sb.rpc('mk_admin_legal_member_save', params: {
          'p_id': m?['id'], 'p_name': name.text, 'p_email': email.text, 'p_phone': phone.text, 'p_role': role.text, 'p_active': active,
        }), done: t('saved'))) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(onPressed: () => _edit(), icon: const Icon(Icons.person_add_alt_rounded), label: Text(t('lg_add'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return EmptyState(errText(s.error!));
            final members = asList(s.data?['members']), alerts = asList(s.data?['alerts']);
            final noEmail = alerts.any((a) => a['status'] == 'not_configured' && a['channel'] == 'email');
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              Box(color: const Color(0xFFEFF6FF), children: [Text(t('lg_help'))]),
              if (noEmail) Box(color: const Color(0xFFFFF7F2), children: [Text(t('lg_email_off'), style: const TextStyle(color: cOrange, fontWeight: FontWeight.w700))]),
              SectionTitle('${t('lg_members')} (${members.where((m) => m['active'] == true).length})'),
              if (members.isEmpty) EmptyState(t('lg_empty'), icon: Icons.gavel_rounded),
              for (final m in members)
                Box(padding: const EdgeInsets.all(6), children: [
                  ListTile(
                    leading: CircleAvatar(backgroundColor: m['active'] == true ? cNavy : cSoft, child: const Icon(Icons.gavel_rounded, color: Colors.white, size: 20)),
                    title: Text('${m['name']}${'${m['role'] ?? ''}'.isNotEmpty ? ' · ${m['role']}' : ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text([if ('${m['email'] ?? ''}'.isNotEmpty) '${m['email']}', if ('${m['phone'] ?? ''}'.isNotEmpty) '${m['phone']}',
                      if (m['active'] != true) t('lg_inactive')].join('\n')),
                    trailing: IconButton(tooltip: t('tt_edit'), icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(m)),
                  ),
                ]),
              if (alerts.isNotEmpty) ...[
                SectionTitle(t('lg_log')),
                for (final a in alerts)
                  ListTile(
                    dense: true,
                    leading: Icon(a['channel'] == 'email' ? Icons.mail_outline_rounded : Icons.sms_outlined,
                        color: a['status'] == 'sent' ? cGreen : (a['status'] == 'failed' ? cRed : cOrange)),
                    title: Text('${a['number']} → ${a['member'] ?? ''} (${a['target'] ?? ''})'),
                    subtitle: Text('${t('lg_st_${a['status']}')} · ${when(a['at'])}${'${a['error'] ?? ''}'.isNotEmpty ? '\n${a['error']}' : ''}'),
                  ),
              ],
            ]);
          },
        ),
      );
}

// ================================================================ Pages légales publiques : CGU, confidentialité, mentions légales
Future<Map<String, dynamic>> _legalPages() async => asMap(asMap(await sb.rpc('mk_terms'))['legal']);

class LegalPagesScreen extends StatelessWidget {
  final int initial;
  const LegalPagesScreen({super.key, this.initial = 0});

  static void open(BuildContext context, [int tab = 0]) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => LegalPagesScreen(initial: tab)));

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        initialIndex: initial,
        child: Scaffold(
          appBar: AppBar(
            title: Text(t('lp_title')),
            bottom: TabBar(isScrollable: true, tabs: [Tab(text: t('lp_cgu')), Tab(text: t('lp_privacy')), Tab(text: t('lp_mentions'))]),
          ),
          body: FutureBuilder(
            future: _legalPages(),
            builder: (_, s) {
              if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
              if (s.hasError) return EmptyState(errText(s.error!));
              final d = s.data ?? {};
              final e = asMap(d['entity']);
              Widget page(List<Widget> c) => ListView(padding: const EdgeInsets.all(16), children: [
                    if (I18n.lang != 'fr') Box(color: cSoft, children: [Text(t('lp_fr_only'), style: const TextStyle(fontSize: 12.5))]),
                    ...c,
                    const SizedBox(height: 8),
                    Text('v${d['version'] ?? 1}', style: const TextStyle(color: cMuted, fontSize: 11)),
                  ]);
              Widget text(Object? v) => Box(children: [SelectableText('${v ?? ''}', style: const TextStyle(height: 1.5))]);
              String f(String k) => '${e[k] ?? ''}'.trim().isEmpty ? t('lp_missing') : '${e[k]}'.trim();
              return TabBarView(children: [
                page([text(d['cgu'])]),
                page([text(d['privacy'])]),
                page([
                  Box(children: [
                    for (final k in const ['name', 'form', 'capital', 'rne', 'tax_id', 'address', 'email', 'phone', 'director', 'inpdp', 'host'])
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          SizedBox(width: 130, child: Text(t('lp_e_$k'), style: const TextStyle(color: cMuted, fontSize: 12.5))),
                          Expanded(child: SelectableText(f(k), style: TextStyle(fontWeight: FontWeight.w700, color: '${e[k] ?? ''}'.trim().isEmpty ? cMuted : null))),
                        ]),
                      ),
                  ]),
                ]),
              ]);
            },
          ),
        ),
      );
}

/// Liens courts « CGU · Confidentialité · Mentions légales »
class LegalLinks extends StatelessWidget {
  const LegalLinks({super.key});
  @override
  Widget build(BuildContext context) => Wrap(alignment: WrapAlignment.center, children: [
        TextButton(onPressed: () => LegalPagesScreen.open(context, 0), child: Text(t('lp_cgu'), style: const TextStyle(fontSize: 12))),
        TextButton(onPressed: () => LegalPagesScreen.open(context, 1), child: Text(t('lp_privacy'), style: const TextStyle(fontSize: 12))),
        TextButton(onPressed: () => LegalPagesScreen.open(context, 2), child: Text(t('lp_mentions'), style: const TextStyle(fontSize: 12))),
      ]);
}

/// Admin : modifier les pages légales et l'identité de l'exploitant
class AdminLegalPagesEditor extends StatefulWidget {
  const AdminLegalPagesEditor({super.key});
  @override
  State<AdminLegalPagesEditor> createState() => _AdminLegalPagesEditorState();
}

class _AdminLegalPagesEditorState extends State<AdminLegalPagesEditor> {
  static const _keys = ['name', 'form', 'capital', 'rne', 'tax_id', 'address', 'email', 'phone', 'director', 'inpdp', 'host'];
  final _e = {for (final k in _keys) k: TextEditingController()};
  final _cgu = TextEditingController(), _pv = TextEditingController();
  int? _v;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _legalPages().then((d) {
      if (!mounted) return;
      final e = asMap(d['entity']);
      setState(() {
        for (final k in _keys) {
          _e[k]!.text = '${e[k] ?? ''}';
        }
        _cgu.text = '${d['cgu'] ?? ''}';
        _pv.text = '${d['privacy'] ?? ''}';
        _v = (d['version'] as num?)?.toInt();
        _loaded = true;
      });
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('lp_admin'))),
        body: !_loaded
            ? const Center(child: CircularProgressIndicator())
            : ListView(padding: const EdgeInsets.all(16), children: [
                Box(color: cSoft, children: [Text(t('lp_admin_help'))]),
                SectionTitle('${t('lp_mentions')} · v${_v ?? 0}'),
                for (final k in _keys)
                  Padding(padding: const EdgeInsets.only(bottom: 8), child: TextField(controller: _e[k], decoration: InputDecoration(labelText: t('lp_e_$k')))),
                SectionTitle(t('lp_cgu')),
                TextField(controller: _cgu, minLines: 6, maxLines: 20),
                SectionTitle(t('lp_privacy')),
                TextField(controller: _pv, minLines: 6, maxLines: 20),
                const SizedBox(height: 12),
                MainButton(t('te_publish'), onPressed: () async {
                  await run(context, () async {
                    final v = await sb.rpc('mk_admin_terms_save', params: {'p_kind': 'legal', 'p_value': {
                      'entity': {for (final k in _keys) k: _e[k]!.text.trim()},
                      'cgu': _cgu.text.trim(),
                      'privacy': _pv.text.trim(),
                    }});
                    if (mounted) setState(() => _v = (v as num?)?.toInt());
                  }, done: t('te_published'));
                }),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: () => LegalPagesScreen.open(context, 2), child: Text(t('lp_preview'))),
              ]),
      );
}

// ================================================================ Identité légale du vendeur
class SellerLegalBox extends StatelessWidget {
  final Map<String, dynamic> legal;
  final String name;
  const SellerLegalBox(this.legal, {super.key, required this.name});
  @override
  Widget build(BuildContext context) {
    final rows = <(String, String)>[
      (t('sl_legal_name'), '${legal['legal_name'] ?? (legal['individual'] == true ? name : '')}'),
      if (legal['individual'] == true) (t('sl_kind'), t('sl_individual')),
      (t('m_rne'), '${legal['rne'] ?? ''}'),
      (t('m_tax'), '${legal['tax_id'] ?? ''}'),
      (t('address'), '${legal['address'] ?? ''}'),
    ].where((r) => r.$2.trim().isNotEmpty).toList();
    return Box(children: [
      Row(children: [
        const Icon(Icons.badge_outlined, color: cNavy, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(t('sl_seller_id'), style: const TextStyle(fontWeight: FontWeight.w900))),
      ]),
      const SizedBox(height: 6),
      if (rows.isEmpty) Text(t('sl_seller_missing'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 120, child: Text(r.$1, style: const TextStyle(color: cMuted, fontSize: 12.5))),
            Expanded(child: Text(r.$2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13))),
          ]),
        ),
    ]);
  }
}

/// Commerçant : nom légal, RNE, matricule fiscal
class MerchantLegalForm extends StatefulWidget {
  final Map<String, dynamic> m;
  final VoidCallback onSaved;
  const MerchantLegalForm({super.key, required this.m, required this.onSaved});
  @override
  State<MerchantLegalForm> createState() => _MerchantLegalFormState();
}

class _MerchantLegalFormState extends State<MerchantLegalForm> {
  late final l = asMap(widget.m['legal']);
  late final _name = TextEditingController(text: '${l['legal_name'] ?? ''}');
  late final _rne = TextEditingController(text: '${l['rne'] ?? ''}');
  late final _tax = TextEditingController(text: '${l['tax_id'] ?? ''}');
  bool _busy = false;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SectionTitle(t('sl_seller_id')),
        Text(t('sl_why'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
        const SizedBox(height: 8),
        TextField(controller: _name, decoration: InputDecoration(labelText: t('sl_legal_name'), helperText: t('sl_legal_name_hint'))),
        const SizedBox(height: 10),
        TextField(controller: _rne, decoration: InputDecoration(labelText: t('m_rne'))),
        const SizedBox(height: 10),
        TextField(controller: _tax, decoration: InputDecoration(labelText: t('m_tax'))),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  final ok = await run(context, () => sb.rpc('mk_merchant_legal_save', params: {'p_legal_name': _name.text.trim(), 'p_rne': _rne.text.trim(), 'p_tax_id': _tax.text.trim()}), done: t('saved'));
                  if (!mounted) return;
                  setState(() => _busy = false);
                  if (ok) widget.onSaved();
                },
          icon: const Icon(Icons.save_outlined),
          label: Text(t('save')),
        ),
      ]);
}
