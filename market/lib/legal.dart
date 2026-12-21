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
                    trailing: IconButton(icon: const Icon(Icons.edit_outlined), onPressed: () => _edit(m)),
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
