// API et webhooks du commerçant (pour un développeur, un logiciel de caisse, Google Sheets…).
// La clé complète et le secret du webhook ne sont affichés qu'une seule fois.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core.dart';
import 'i18n.dart';

const apiScopes = ['orders:read', 'products:read', 'products:write'];
const hookEvents = ['order.created', 'order.status_changed'];

const _sbUrl = String.fromEnvironment('SUPABASE_URL');
String get apiBase => '$_sbUrl/functions/v1/mk-api/v1';

class MerchantDeveloperScreen extends StatefulWidget {
  const MerchantDeveloperScreen({super.key});
  @override
  State<MerchantDeveloperScreen> createState() => _MerchantDeveloperScreenState();
}

class _MerchantDeveloperScreenState extends State<MerchantDeveloperScreen> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async => asMap(await sb.rpc('mk_merchant_api_keys'));
  void _reload() => setState(() => _f = _load());

  Future<void> _showOnce(String title, String value) => showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: Text(title),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t('dv_once'), style: const TextStyle(color: Color(0xFFB45309))),
            const SizedBox(height: 10),
            SelectableText(value, style: const TextStyle(fontFamily: 'monospace', fontSize: 13)),
          ]),
          actions: [
            TextButton.icon(
              icon: const Icon(Icons.copy_rounded),
              label: Text(t('dv_copy')),
              onPressed: () { Clipboard.setData(ClipboardData(text: value)); toast(c, t('dv_copied')); },
            ),
            FilledButton(onPressed: () => Navigator.pop(c), child: Text(t('dv_saved_it'))),
          ],
        ),
      );

  Future<void> _newKey() async {
    final name = TextEditingController();
    final sel = {'orders:read'};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(t('dv_new_key')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: t('dv_key_name'), hintText: t('dv_key_name_hint'))),
            const SizedBox(height: 8),
            for (final s in apiScopes)
              CheckboxListTile(
                value: sel.contains(s), contentPadding: EdgeInsets.zero, dense: true,
                title: Text(t('dv_s_${s.replaceAll(':', '_')}')), subtitle: Text(s, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
                onChanged: (v) => set(() => v == true ? sel.add(s) : sel.remove(s)),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('dv_create'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    Map<String, dynamic>? r;
    final done = await run(context, () async => r = asMap(await sb.rpc('mk_merchant_api_key_create', params: {'p_name': name.text.trim(), 'p_scopes': sel.toList()})));
    if (!done || r == null || !mounted) return;
    await _showOnce(t('dv_key_ready'), '${r!['key']}');
    _reload();
  }

  Future<void> _revoke(Map<String, dynamic> k) async {
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(content: Text(t('dv_revoke_q')), actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('dv_revoke'))),
        ]));
    if (yes != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_merchant_api_key_revoke', params: {'p_id': k['id']}))) _reload();
  }

  Future<void> _hook([Map<String, dynamic>? w]) async {
    final url = TextEditingController(text: '${w?['url'] ?? 'https://'}');
    final ev = {...(w == null ? hookEvents : asList(w['events']).map((e) => '$e'))};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text(w == null ? t('dv_new_hook') : t('dv_edit_hook')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: url, keyboardType: TextInputType.url, decoration: InputDecoration(labelText: t('dv_hook_url'))),
            const SizedBox(height: 8),
            for (final e in hookEvents)
              CheckboxListTile(
                value: ev.contains(e), contentPadding: EdgeInsets.zero, dense: true,
                title: Text(t('dv_e_${e.replaceAll('.', '_')}')), subtitle: Text(e, style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
                onChanged: (v) => set(() => v == true ? ev.add(e) : ev.remove(e)),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('dv_save'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    Map<String, dynamic>? r;
    final done = await run(context, () async => r = asMap(await sb.rpc('mk_merchant_webhook_save',
        params: {'p_id': w?['id'], 'p_url': url.text.trim(), 'p_events': ev.toList(), 'p_active': true})));
    if (!done || !mounted) return;
    if (r?['secret'] != null) await _showOnce(t('dv_hook_secret'), '${r!['secret']}');
    _reload();
  }

  Widget _code(String s) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(top: 6),
        decoration: BoxDecoration(color: const Color(0xFF0B1F3A), borderRadius: BorderRadius.circular(10)),
        child: SelectableText(s, style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Color(0xFFDCE7F7))),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('dv_title'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errText(s.error!))));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final keys = asList(s.data!['keys']), hooks = asList(s.data!['webhooks']);
            return ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 40), children: [
              Text(t('dv_intro'), style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: Text(t('dv_keys'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                TextButton.icon(onPressed: _newKey, icon: const Icon(Icons.add_rounded), label: Text(t('dv_new_key'))),
              ]),
              if (keys.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(t('dv_no_keys'), style: const TextStyle(color: Colors.black54))),
              for (final k in keys)
                Card(
                  child: ListTile(
                    leading: Icon(Icons.key_rounded, color: k['revoked'] == true ? Colors.black26 : cOrange),
                    title: Text('${k['name']}', style: TextStyle(fontWeight: FontWeight.w800, decoration: k['revoked'] == true ? TextDecoration.lineThrough : null)),
                    subtitle: Text('${k['prefix']}… · ${asList(k['scopes']).join(', ')}\n'
                        '${k['revoked'] == true ? t('dv_revoked') : k['last_used_at'] == null ? t('dv_never_used') : '${t('dv_last_used')} ${when(k['last_used_at'])}'}'),
                    isThreeLine: true,
                    trailing: k['revoked'] == true ? null : IconButton(tooltip: t('dv_revoke'), onPressed: () => _revoke(k), icon: const Icon(Icons.block_rounded, color: Colors.red)),
                  ),
                ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(t('dv_howto'), style: const TextStyle(fontWeight: FontWeight.w700)),
                children: [
                  Align(alignment: AlignmentDirectional.centerStart, child: Text(t('dv_base'))),
                  _code(apiBase),
                  _code('curl -H "Authorization: Bearer lena_…" \\\n  $apiBase/orders?status=pending_merchant'),
                  _code('GET   /v1/me\nGET   /v1/orders?status=&since=&limit=\nGET   /v1/orders/{id}\nGET   /v1/products\nPATCH /v1/products/{id}  {"price": 25, "stock": 10, "active": true}'),
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('dv_limit'), style: const TextStyle(fontSize: 12.5, color: Colors.black54))),
                ],
              ),
              const Divider(height: 32),
              Row(children: [
                Expanded(child: Text(t('dv_hooks'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                if (hooks.length < 3) TextButton.icon(onPressed: () => _hook(), icon: const Icon(Icons.add_rounded), label: Text(t('dv_new_hook'))),
              ]),
              Text(t('dv_hooks_intro'), style: const TextStyle(color: Colors.black54, fontSize: 13)),
              const SizedBox(height: 6),
              for (final w in hooks)
                Card(
                  child: ListTile(
                    onTap: () => _hook(w),
                    leading: Icon(Icons.webhook_rounded, color: w['active'] == true ? cBlue : Colors.black26),
                    title: Text('${w['url']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(w['active'] != true
                        ? t('dv_hook_off')
                        : w['last_status'] == null ? t('dv_hook_waiting') : '${t('dv_hook_last')} ${w['last_status']} · ${when(w['last_at'])}'),
                    trailing: PopupMenuButton<String>(
                      onSelected: (k) async {
                        if (k == 'test' && await run(context, () => sb.rpc('mk_merchant_webhook_test', params: {'p_id': w['id']}), done: t('dv_test_sent'))) _reload();
                        if (k == 'del' && await run(context, () => sb.rpc('mk_merchant_webhook_delete', params: {'p_id': w['id']}))) _reload();
                      },
                      itemBuilder: (_) => [
                        PopupMenuItem(value: 'test', child: Text(t('dv_test'))),
                        PopupMenuItem(value: 'del', child: Text(t('dv_delete'), style: const TextStyle(color: Colors.red))),
                      ],
                    ),
                  ),
                ),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(t('dv_verify'), style: const TextStyle(fontWeight: FontWeight.w700)),
                children: [
                  Align(alignment: AlignmentDirectional.centerStart, child: Text(t('dv_verify_text'), style: const TextStyle(fontSize: 13))),
                  _code('X-Lena-Signature: sha256=HMAC_SHA256(secret, X-Lena-Timestamp + "." + body)'),
                ],
              ),
            ]);
          },
        ),
      );
}
