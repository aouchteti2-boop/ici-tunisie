// Équipe du commerçant : le propriétaire ajoute des personnes par leur numéro LENA vérifié,
// avec un rôle (gérant, commandes, stock). Argent, conditions, site et équipe restent au propriétaire.
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';

const teamRoles = ['manager', 'orders', 'stock'];

class MerchantTeamScreen extends StatefulWidget {
  const MerchantTeamScreen({super.key});
  @override
  State<MerchantTeamScreen> createState() => _MerchantTeamScreenState();
}

class _MerchantTeamScreenState extends State<MerchantTeamScreen> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() async => asList(await sb.rpc('mk_merchant_team'));
  void _reload() => setState(() => _f = _load());

  Future<void> _add() async {
    final phone = TextEditingController();
    var role = 'orders';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(t('tmm_add')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('tm_add_hint'), style: const TextStyle(color: Colors.black54, fontSize: 13)),
              const SizedBox(height: 12),
              TextField(controller: phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: t('tm_phone'), border: const OutlineInputBorder())),
              const SizedBox(height: 12),
              for (final r in teamRoles)
                RadioListTile<String>(
                  value: r, groupValue: role, onChanged: (v) => set(() => role = v!), contentPadding: EdgeInsets.zero,
                  title: Text(t('tm_r_$r'), style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(t('tm_rd_$r')),
                ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('tm_add_btn'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final done = await run(context, () => sb.rpc('mk_merchant_team_add', params: {'p_phone': phone.text.trim(), 'p_role': role}), done: t('tm_added'));
    if (done) _reload();
  }

  Future<void> _update(Map<String, dynamic> m, {String? role, bool? active}) async {
    final ok = await run(context, () => sb.rpc('mk_merchant_team_update', params: {'p_user': m['user_id'], 'p_role': role, 'p_active': active}));
    if (ok) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('tm_title'))),
        floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.person_add_alt_1_rounded), label: Text(t('tmm_add'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errText(s.error!))));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final l = s.data!;
            return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
              Card(
                color: const Color(0xFFF1F6FF),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(t('tmm_intro'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    for (final r in teamRoles) Text('• ${t('tm_r_$r')} : ${t('tm_rd_$r')}', style: const TextStyle(fontSize: 13, color: Colors.black87)),
                    const SizedBox(height: 6),
                    Text(t('tm_owner_only'), style: const TextStyle(fontSize: 12.5, color: Colors.black54)),
                  ]),
                ),
              ),
              if (l.isEmpty) Padding(padding: const EdgeInsets.all(32), child: Text(t('tm_empty'), textAlign: TextAlign.center)),
              for (final m in l)
                Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${m['name']}'.isEmpty ? '?' : '${m['name']}'.substring(0, 1).toUpperCase())),
                    title: Text('${m['name']}'.isEmpty ? '${m['phone'] ?? ''}' : '${m['name']}',
                        style: TextStyle(fontWeight: FontWeight.w800, decoration: m['active'] == true ? null : TextDecoration.lineThrough)),
                    subtitle: Text('${t('tm_r_${m['role']}')} · ${m['phone'] ?? ''}${m['active'] == true ? '' : ' · ${t('tm_inactive')}'}'),
                    trailing: PopupMenuButton<String>(
                      onSelected: (k) {
                        if (k == 'off') _update(m, active: false);
                        if (k == 'on') _update(m, active: true);
                        if (teamRoles.contains(k)) _update(m, role: k);
                      },
                      itemBuilder: (_) => [
                        for (final r in teamRoles) if (r != m['role']) PopupMenuItem(value: r, child: Text('${t('tm_make')} ${t('tm_r_$r')}')),
                        m['active'] == true
                            ? PopupMenuItem(value: 'off', child: Text(t('tm_remove'), style: const TextStyle(color: Colors.red)))
                            : PopupMenuItem(value: 'on', child: Text(t('tm_reactivate'))),
                      ],
                    ),
                  ),
                ),
            ]);
          },
        ),
      );
}

/// Accueil d'un membre de l'équipe : la boutique, son rôle, et la possibilité de quitter.
class MemberHomeCard extends StatelessWidget {
  const MemberHomeCard({super.key, required this.shop, required this.role, required this.counts});
  final String shop, role;
  final Map<String, dynamic> counts;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [Color(0xFF0B1F3A), Color(0xFF1565D8)])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('tm_you_work'), style: const TextStyle(color: Color(0xFFC9D7EC))),
            const SizedBox(height: 4),
            Text(shop, style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Chip(label: Text(t('tm_r_$role'))),
            Text(t('tm_rd_$role'), style: const TextStyle(color: Colors.white70)),
          ]),
        ),
        const SizedBox(height: 12),
        if (role != 'stock')
          Card(child: ListTile(leading: const Icon(Icons.pending_actions_rounded, color: cOrange), title: Text(t('tm_pending')),
              trailing: Text('${counts['pending'] ?? 0}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)))),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          icon: const Icon(Icons.logout_rounded),
          label: Text(t('tm_leave')),
          onPressed: () async {
            final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(content: Text(t('tm_leave_q')), actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('tm_leave'))),
                ]));
            if (yes != true || !context.mounted) return;
            if (await run(context, () => sb.rpc('mk_merchant_team_leave'))) await AppState.i.refresh();
          },
        ),
      ]);
}
