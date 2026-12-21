// LENA – exploitation : SMS envoyé par le client, aide en direct, catégories, avis, équipe.
import 'dart:async';
import 'package:flutter/material.dart';
import 'core.dart';
import 'launch.dart' show appVisible;
import 'i18n.dart';
import 'client.dart' show catIcon, catName;

// ================================================================ Vérification par SMS envoyé par le client
class SmsReplyBox extends StatefulWidget {
  final String Function() phone;
  final Future<void> Function() saveProfile;
  const SmsReplyBox({super.key, required this.phone, required this.saveProfile});
  @override
  State<SmsReplyBox> createState() => _SmsReplyBoxState();
}

class _SmsReplyBoxState extends State<SmsReplyBox> {
  Map<String, dynamic>? _claim;
  bool _busy = false;
  Timer? _poll;

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    setState(() => _busy = true);
    final ok = await run(context, () async {
      await widget.saveProfile();
      _claim = asMap(await sb.rpc('mk_phone_claim_start', params: {'p_phone': '+216${widget.phone()}'}));
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (!ok) return;
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) async {
      await AppState.i.refresh();
      if (AppState.i.phoneVerified && mounted) {
        _poll?.cancel();
        toast(context, t('phone_verified'));
        Navigator.pop(context, true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _claim;
    return Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: cSoft, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('sr_title'), style: const TextStyle(fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(t('sr_sub'), style: const TextStyle(color: cMuted, fontSize: 12.5)),
        const SizedBox(height: 10),
        if (c == null)
          OutlinedButton.icon(
            onPressed: _busy ? null : _start,
            icon: const Icon(Icons.outgoing_mail),
            label: Text(t('sr_button')),
          )
        else ...[
          Text(tf('sr_send', {'to': c['to']}), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
            child: Text('${c['text']}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 2, color: cNavy)),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: cOrange, minimumSize: const Size.fromHeight(48)),
            onPressed: () => openUrl('sms:+216${'${c['to']}'.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^216'), '')}?body=${Uri.encodeComponent('${c['text']}')}'),
            icon: const Icon(Icons.sms_rounded),
            label: Text(t('sr_open')),
          ),
          const SizedBox(height: 10),
          Row(children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Expanded(child: Text(t('sr_waiting'), style: const TextStyle(color: cMuted, fontSize: 12.5))),
          ]),
        ],
      ]),
    );
  }
}

// ================================================================ Aide en direct avec LENA
class SupportChatScreen extends StatefulWidget {
  final String role;
  const SupportChatScreen({super.key, this.role = 'client'});
  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) {
    if ('${n['kind']}'.contains('support')) _load();
  }

  List<Map<String, dynamic>> _msgs = [];
  final _c = TextEditingController();
  final _scroll = ScrollController();
  Timer? _t;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 60), (_) { if (appVisible) _load(); }); // secours : les nouveaux messages arrivent par notification
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = asMap(await sb.rpc('mk_support_my'));
      final l = asList(d['messages']);
      if (!mounted) return;
      final grew = l.length != _msgs.length;
      setState(() => _msgs = l);
      if (grew) WidgetsBinding.instance.addPostFrameCallback((_) => _scroll.hasClients ? _scroll.jumpTo(_scroll.position.maxScrollExtent) : null);
    } catch (e, st) { logError(e, 'ops', st); }
  }

  Future<void> _send({String? image}) async {
    final b = _c.text.trim();
    if (b.isEmpty && image == null) return;
    setState(() => _busy = true);
    if (await run(context, () => sb.rpc('mk_support_send', params: {'p_body': b, 'p_image': image, 'p_role': widget.role}))) {
      _c.clear();
      await _load();
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('sp_title'))),
        body: Column(children: [
          Expanded(
            child: ListView(controller: _scroll, padding: const EdgeInsets.all(16), children: [
              Box(color: cSoft, children: [Text(t('sp_intro'))]),
              for (final m in _msgs) ChatBubble(m, mine: m['from_admin'] != true),
            ]),
          ),
          ChatInput(controller: _c, busy: _busy, onSend: () => _send(), onPhoto: () async {
            final p = await pickAndUpload(context, bucket: 'mk-private');
            if (p != null) _send(image: p);
          }),
        ]),
      );
}

class ChatBubble extends StatelessWidget {
  final Map<String, dynamic> m;
  final bool mine;
  const ChatBubble(this.m, {super.key, required this.mine});
  @override
  Widget build(BuildContext context) => Align(
        alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          constraints: const BoxConstraints(maxWidth: 300),
          decoration: BoxDecoration(
            color: mine ? cNavy : Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (!mine) const Text('LENA', style: TextStyle(color: cOrange, fontWeight: FontWeight.w900, fontSize: 11)),
            if ('${m['image'] ?? ''}'.isNotEmpty)
              TextButton.icon(
                onPressed: () async {
                  try { await openUrl(await sb.storage.from('mk-private').createSignedUrl('${m['image']}', 600)); } catch (e, st) { logError(e, 'ops', st); }
                },
                icon: const Icon(Icons.photo_rounded, size: 18),
                label: Text(t('sp_photo')),
              ),
            if ('${m['body'] ?? ''}'.isNotEmpty) Text('${m['body']}', style: TextStyle(color: mine ? Colors.white : null)),
            Text(when(m['at']), style: TextStyle(color: mine ? const Color(0xFFC9D7EC) : cMuted, fontSize: 10.5)),
          ]),
        ),
      );
}

class ChatInput extends StatelessWidget {
  final TextEditingController controller;
  final bool busy;
  final VoidCallback onSend, onPhoto;
  const ChatInput({super.key, required this.controller, required this.busy, required this.onSend, required this.onPhoto});
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
          color: Theme.of(context).colorScheme.surface,
          child: Row(children: [
            IconButton(tooltip: t('tt_photo'), onPressed: busy ? null : onPhoto, icon: const Icon(Icons.add_photo_alternate_outlined)),
            Expanded(child: TextField(controller: controller, minLines: 1, maxLines: 4, decoration: InputDecoration(hintText: t('sp_type'), isDense: true))),
            const SizedBox(width: 6),
            IconButton.filled(style: IconButton.styleFrom(backgroundColor: cOrange), onPressed: busy ? null : onSend, icon: const Icon(Icons.send_rounded, color: Colors.white)),
          ]),
        ),
      );
}

class AdminSupport extends StatefulWidget {
  const AdminSupport({super.key});
  @override
  State<AdminSupport> createState() => _AdminSupportState();
}

class _AdminSupportState extends State<AdminSupport> {
  String _st = 'open';
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_admin_support', params: {'p_status': _st}).then(asList);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return RefreshIndicator(
            onRefresh: () async => setState(() => _f = _load()),
            child: ListView(padding: const EdgeInsets.all(16), children: [
              SegmentedButton<String>(
                segments: [ButtonSegment(value: 'open', label: Text(t('sp_open'))), ButtonSegment(value: 'closed', label: Text(t('sp_closed')))],
                selected: {_st},
                onSelectionChanged: (v) => setState(() { _st = v.first; _f = _load(); }),
              ),
              const SizedBox(height: 12),
              if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
              if (s.connectionState == ConnectionState.done && l.isEmpty) EmptyState(t('empty'), icon: Icons.support_agent_rounded),
              for (final th in l)
                Box(padding: const EdgeInsets.all(6), children: [
                  ListTile(
                    leading: CircleAvatar(backgroundColor: cSoft, child: Icon(th['role'] == 'merchant' ? Icons.storefront_rounded : th['role'] == 'driver' ? Icons.two_wheeler_rounded : Icons.person_rounded, color: cNavy)),
                    title: Text('${th['name'] ?? '—'} · ${th['phone'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${th['last'] ?? ''}\n${when(th['last_at'])}', maxLines: 3),
                    trailing: (th['unread'] as num? ?? 0) > 0 ? Badge(label: Text('${th['unread']}'), backgroundColor: cOrange) : null,
                    onTap: () async {
                      await Navigator.push(context, MaterialPageRoute(builder: (_) => _AdminThread(id: '${th['id']}')));
                      if (mounted) setState(() => _f = _load());
                    },
                  ),
                ]),
            ]),
          );
        },
      );
}

class _AdminThread extends StatefulWidget {
  final String id;
  const _AdminThread({required this.id});
  @override
  State<_AdminThread> createState() => _AdminThreadState();
}

class _AdminThreadState extends State<_AdminThread> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) {
    if ('${n['kind']}'.contains('support')) _load();
  }

  Map<String, dynamic> _d = {};
  final _c = TextEditingController();
  bool _busy = false;
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _load();
    _t = Timer.periodic(const Duration(seconds: 60), (_) { if (appVisible) _load(); }); // secours : les nouveaux messages arrivent par notification
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = asMap(await sb.rpc('mk_admin_support_thread', params: {'p_id': widget.id}));
      if (mounted) setState(() => _d = d);
    } catch (e, st) { logError(e, 'ops', st); }
  }

  Future<void> _reply({bool close = false}) async {
    setState(() => _busy = true);
    if (await run(context, () => sb.rpc('mk_admin_support_reply', params: {'p_id': widget.id, 'p_body': _c.text, 'p_close': close}))) {
      _c.clear();
      await _load();
      if (close && mounted) Navigator.pop(context);
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final th = asMap(_d['thread']);
    return Scaffold(
      appBar: AppBar(title: Text('${th['name'] ?? t('sp_title')}'), actions: [
        if ('${th['phone'] ?? ''}'.isNotEmpty) IconButton(tooltip: t('tt_call'), onPressed: () => callPhone('${th['phone']}'), icon: const Icon(Icons.call_rounded)),
        TextButton(onPressed: _busy ? null : () => _reply(close: true), child: Text(t('sp_close'), style: const TextStyle(color: Colors.white))),
      ]),
      body: Column(children: [
        Expanded(
          child: ListView(padding: const EdgeInsets.all(16), children: [
            if (th.isNotEmpty) Text('${th['email'] ?? ''} · ${th['role']}', style: const TextStyle(color: cMuted, fontSize: 12)),
            const SizedBox(height: 8),
            for (final m in asList(_d['messages'])) ChatBubble(m, mine: m['from_admin'] == true),
          ]),
        ),
        ChatInput(controller: _c, busy: _busy, onSend: () => _reply(), onPhoto: () {}),
      ]),
    );
  }
}

// ================================================================ Catégories (admin)
const kCatIcons = ['checkroom', 'ice_skating', 'spa', 'devices', 'chair', 'child_care', 'local_grocery_store'];

class AdminCategories extends StatefulWidget {
  const AdminCategories({super.key});
  @override
  State<AdminCategories> createState() => _AdminCategoriesState();
}

class _AdminCategoriesState extends State<AdminCategories> {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_home').then((d) => asList(asMap(d)['categories']));
  void _reload() => setState(() => _f = _load());

  Future<void> _edit([Map<String, dynamic>? c]) async {
    final fr = TextEditingController(text: '${c?['name_fr'] ?? ''}');
    final ar = TextEditingController(text: '${c?['name_ar'] ?? ''}');
    final en = TextEditingController(text: '${c?['name_en'] ?? ''}');
    var icon = '${c?['icon'] ?? 'checkroom'}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(c == null ? t('ct_add') : t('edit')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: fr, decoration: const InputDecoration(labelText: 'Français')),
              const SizedBox(height: 8),
              TextField(controller: ar, textDirection: TextDirection.rtl, decoration: const InputDecoration(labelText: 'العربية')),
              const SizedBox(height: 8),
              TextField(controller: en, decoration: const InputDecoration(labelText: 'English')),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final i in kCatIcons)
                  ChoiceChip(label: Icon(catIcon(i), size: 20), selected: icon == i, onSelected: (_) => set(() => icon = i)),
              ]),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('save'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_category_save', params: {'p_id': c?['id'], 'p_fr': fr.text, 'p_ar': ar.text, 'p_en': en.text, 'p_icon': icon, 'p_sort': null}),
        done: t('saved'))) {
      _reload();
    }
  }

  static String _line(Map x, {bool req = false}) =>
      '${req && x['req'] == true ? '* ' : ''}${[x['fr'], x['ar'], x['en']].map((v) => '${v ?? ''}'.trim()).join(' | ').replaceAll(RegExp(r'( \| )+$'), '')}';

  static Map<String, dynamic> _parse(String line, {bool field = false}) {
    var l = line.trim();
    final req = field && l.startsWith('*');
    if (req) l = l.substring(1).trim();
    final parts = l.split('|').map((x) => x.trim()).toList();
    String at(int i) => i < parts.length ? parts[i] : '';
    final fr = at(0);
    final key = fr.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_|_$'), '');
    return {if (field) 'k': key.isEmpty ? 'f${fr.hashCode.abs()}' : key, 'fr': fr, 'ar': at(1), 'en': at(2), if (field) 'req': req};
  }

  Future<void> _sheet(Map<String, dynamic> c) async {
    final fields = TextEditingController(text: [for (final f in asList(c['fields'])) _line(f, req: true)].join('\n'));
    final checks = TextEditingController(text: [for (final x in asList(c['checks'])) _line(x)].join('\n'));
    final photos = TextEditingController(text: '${c['min_photos'] ?? 2}');
    final desc = TextEditingController(text: '${c['min_desc'] ?? 30}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text('${t('ps_cat_sheet')} · ${catName(c)}'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: fields, maxLines: 8, decoration: InputDecoration(labelText: t('ps_fields'), helperText: t('ps_fields_help'), helperMaxLines: 3)),
              const SizedBox(height: 12),
              TextField(controller: checks, maxLines: 6, decoration: InputDecoration(labelText: t('ps_checks_t'), helperText: t('ps_checks_help'), helperMaxLines: 2)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: TextField(controller: photos, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('ps_min_photos')))),
                const SizedBox(width: 10),
                Expanded(child: TextField(controller: desc, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('ps_min_desc')))),
              ]),
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('save'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final f = [for (final l in fields.text.split('\n')) if (l.trim().replaceAll('*', '').trim().isNotEmpty) _parse(l, field: true)];
    final ch = [for (final l in checks.text.split('\n')) if (l.trim().isNotEmpty) _parse(l)];
    if (await run(context, () => sb.rpc('mk_admin_category_sheet', params: {
          'p_id': c['id'], 'p_fields': f, 'p_checks': ch, 'p_min_photos': int.tryParse(photos.text.trim()), 'p_min_desc': int.tryParse(desc.text.trim())}),
        done: t('saved'))) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return ListView(padding: const EdgeInsets.all(16), children: [
            Align(alignment: AlignmentDirectional.centerEnd, child: FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.add), label: Text(t('ct_add')))),
            const SizedBox(height: 10),
            if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
            for (final c in l)
              Box(padding: const EdgeInsets.all(6), children: [
                ListTile(
                  leading: CircleAvatar(backgroundColor: cSoft, child: Icon(catIcon('${c['icon']}'), color: cOrange)),
                  title: Text(catName(c), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${asList(c['fields']).length} ${t('ps_fields').toLowerCase()} · ${asList(c['checks']).length} ✓ · ${c['name_fr']} · ${c['name_ar']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => _edit(c),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    IconButton(tooltip: t('ps_cat_sheet'), icon: const Icon(Icons.fact_check_rounded, color: cBlue), onPressed: () => _sheet(c)),
                    IconButton(tooltip: t('tt_up'), icon: const Icon(Icons.arrow_upward_rounded), onPressed: () async {
                      if (await run(context, () => sb.rpc('mk_admin_category_move', params: {'p_id': c['id'], 'p_dir': -1}))) _reload();
                    }),
                    IconButton(tooltip: t('tt_down'), icon: const Icon(Icons.arrow_downward_rounded), onPressed: () async {
                      if (await run(context, () => sb.rpc('mk_admin_category_move', params: {'p_id': c['id'], 'p_dir': 1}))) _reload();
                    }),
                    IconButton(tooltip: t('tt_delete'), icon: const Icon(Icons.delete_outline_rounded, color: cRed), onPressed: () async {
                      if (await run(context, () => sb.rpc('mk_admin_category_delete', params: {'p_id': c['id']}), done: t('saved'))) _reload();
                    }),
                  ]),
                ),
              ]),
          ]);
        },
      );
}

// ================================================================ Avis (modération)
class AdminReviews extends StatefulWidget {
  const AdminReviews({super.key});
  @override
  State<AdminReviews> createState() => _AdminReviewsState();
}

class _AdminReviewsState extends State<AdminReviews> {
  bool _hidden = false;
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() => sb.rpc('mk_admin_reviews', params: {'p_hidden': _hidden}).then(asList);
  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return ListView(padding: const EdgeInsets.all(16), children: [
            SwitchListTile(contentPadding: EdgeInsets.zero, value: _hidden, title: Text(t('rv_only_hidden')), onChanged: (v) => setState(() { _hidden = v; _f = _load(); })),
            if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
            if (s.connectionState == ConnectionState.done && l.isEmpty) EmptyState(t('empty'), icon: Icons.reviews_outlined),
            for (final r in l)
              Box(color: r['hidden'] == true ? const Color(0xFFFEF2F2) : null, children: [
                Row(children: [
                  Text('${'★' * ((r['rating'] as num?)?.toInt() ?? 0)}${'☆' * (5 - ((r['rating'] as num?)?.toInt() ?? 0))}', style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 16)),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${r['merchant']} · ${r['client'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis)),
                ]),
                if ('${r['comment'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('${r['comment']}')),
                if (r['hidden'] == true) Text('⛔ ${r['hidden_reason'] ?? ''}', style: const TextStyle(color: cRed, fontSize: 12.5)),
                Row(children: [
                  Text(when(r['at']), style: const TextStyle(color: cMuted, fontSize: 12)),
                  const Spacer(),
                  r['hidden'] == true
                      ? TextButton(onPressed: () async {
                          if (await run(context, () => sb.rpc('mk_admin_review_hide', params: {'p_order': r['order_id'], 'p_hide': false, 'p_reason': null}), done: t('saved'))) {
                            setState(() => _f = _load());
                          }
                        }, child: Text(t('ax_restore')))
                      : TextButton(style: TextButton.styleFrom(foregroundColor: cRed), onPressed: () async {
                          final why = await askText(context, t('rv_hide_why'), label: t('reason'));
                          if (why == null || !context.mounted) return;
                          if (await run(context, () => sb.rpc('mk_admin_review_hide', params: {'p_order': r['order_id'], 'p_hide': true, 'p_reason': why}), done: t('saved'))) {
                            setState(() => _f = _load());
                          }
                        }, child: Text(t('ax_hide'))),
                ]),
              ]),
          ]);
        },
      );
}

// ================================================================ Équipe (admin principal)
class AdminStaff extends StatefulWidget {
  const AdminStaff({super.key});
  @override
  State<AdminStaff> createState() => _AdminStaffState();
}

class _AdminStaffState extends State<AdminStaff> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_admin_staff').then(asList);
  void _reload() => setState(() => _f = sb.rpc('mk_admin_staff').then(asList));

  Future<void> _edit([Map<String, dynamic>? s]) async {
    final email = TextEditingController(text: '${s?['email'] ?? ''}');
    final areas = <String>{for (final a in (s?['areas'] as List? ?? const [])) '$a'};
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(s == null ? t('tm_add') : '${s['email']}'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            if (s == null) TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: t('c_owner_email'), helperText: t('tm_email_hint'), helperMaxLines: 2)),
            for (final a in const ['support', 'orders', 'moderation'])
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: areas.contains(a),
                onChanged: (v) => set(() => v == true ? areas.add(a) : areas.remove(a)),
                title: Text(t('tm_$a'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(t('tm_${a}_sub')),
              ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('save'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_staff_set', params: {'p_email': email.text.trim(), 'p_areas': areas.toList()}), done: t('saved'))) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final l = s.data ?? [];
          return ListView(padding: const EdgeInsets.all(16), children: [
            Box(color: cSoft, children: [Text(t('tm_intro'))]),
            Align(alignment: AlignmentDirectional.centerEnd, child: FilledButton.icon(onPressed: () => _edit(), icon: const Icon(Icons.person_add_alt_1_rounded), label: Text(t('tm_add')))),
            const SizedBox(height: 10),
            if (s.connectionState != ConnectionState.done) const LinearProgressIndicator(),
            for (final m in l)
              Box(padding: const EdgeInsets.all(6), children: [
                ListTile(
                  leading: const CircleAvatar(backgroundColor: cSoft, child: Icon(Icons.badge_rounded, color: cNavy)),
                  title: Text('${m['name'] ?? m['email']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${m['email']}\n${[for (final a in (m['areas'] as List? ?? const [])) t('tm_$a')].join(' · ')}'),
                  onTap: () => _edit(m),
                  trailing: IconButton(tooltip: t('tt_remove'), 
                    icon: const Icon(Icons.person_remove_rounded, color: cRed),
                    onPressed: () async {
                      if (await run(context, () => sb.rpc('mk_admin_staff_set', params: {'p_email': m['email'], 'p_areas': <String>[]}), done: t('saved'))) _reload();
                    },
                  ),
                ),
              ]),
          ]);
        },
      );
}

// ================================================================ Réception des SMS (admin)
class SmsInboxSettings extends StatefulWidget {
  const SmsInboxSettings({super.key});
  @override
  State<SmsInboxSettings> createState() => _SmsInboxSettingsState();
}

class _SmsInboxSettingsState extends State<SmsInboxSettings> {
  late final p = asMap(AppState.i.settings['platform']);
  late final _n = TextEditingController(text: '${p['sms_inbox'] ?? ''}');
  bool _busy = false;

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Box(color: cSoft, children: [Text(t('sr_admin_intro'))]),
        TextField(
          controller: _n,
          keyboardType: TextInputType.phone,
          decoration: InputDecoration(labelText: t('sr_inbox'), prefixText: '+216 ', helperText: t('sr_inbox_hint'), helperMaxLines: 3),
        ),
        const SizedBox(height: 12),
        MainButton(t('save'), onPressed: () async {
          final d = _n.text.replaceAll(RegExp(r'\D'), '');
          final v = d.length >= 8 ? d.substring(d.length - 8) : '';
          final np = {...asMap(AppState.i.settings['platform']), 'sms_inbox': v};
          if (await run(context, () => sb.rpc('mk_admin_settings_save', params: {'p_platform': np}), done: t('saved'))) {
            AppState.i.settings['platform'] = np;
          }
        }),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  await run(context, () async {
                    final r = await sb.functions.invoke('mk-sms-in', body: {'action': 'register'});
                    final d = asMap(r.data);
                    if (d['ok'] != true) throw '${d['error'] ?? 'Erreur'}';
                  }, done: t('sr_registered'));
                  if (mounted) setState(() => _busy = false);
                },
          icon: const Icon(Icons.link_rounded, color: cGreen),
          label: Text(t('sr_register')),
        ),
      ]);
}

class HelpButton extends StatelessWidget {
  final String role;
  const HelpButton({super.key, required this.role});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: t('sp_title'),
        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => SupportChatScreen(role: role))),
        icon: const Icon(Icons.support_agent_rounded, color: Colors.white),
      );
}
