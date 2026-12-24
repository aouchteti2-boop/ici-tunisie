// LENA Studio : le commerçant compose la page d'accueil de son site avec des sections
// (ordre, affichage, contenu), enregistre un brouillon, le regarde sur 3 écrans, puis publie.
// Les anciennes versions publiées restent disponibles (30 dernières).
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'core.dart';
import 'i18n.dart';
import 'site_editor.dart' show siteBase;

const studioTypes = <(String, IconData)>[
  ('hero', Icons.view_carousel_outlined),
  ('trust', Icons.verified_user_outlined),
  ('collections', Icons.collections_bookmark_outlined),
  ('products', Icons.grid_view_rounded),
  ('featured', Icons.star_outline_rounded),
  ('banner', Icons.image_outlined),
  ('countdown', Icons.timer_outlined),
  ('text', Icons.notes_rounded),
  ('faq', Icons.help_outline_rounded),
  ('video', Icons.smart_display_outlined),
  ('about', Icons.storefront_outlined),
];
const _defaultSections = ['hero', 'trust', 'collections', 'products', 'about'];

class MerchantStudioScreen extends StatefulWidget {
  const MerchantStudioScreen({super.key});
  @override
  State<MerchantStudioScreen> createState() => _MerchantStudioScreenState();
}

class _MerchantStudioScreenState extends State<MerchantStudioScreen> {
  bool _loading = true, _busy = false, _hasDraft = false, _dirty = false;
  String? _error;
  String _slug = '';
  Map<String, dynamic> _site = {};
  List<Map<String, dynamic>> _secs = [], _products = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = asMap(await sb.rpc('mk_merchant_site'));
      final s = asMap(d['site']);
      final raw = asList(s['sections']);
      setState(() {
        _slug = '${d['slug'] ?? ''}';
        _site = s;
        _hasDraft = d['has_draft'] == true;
        _products = asList(d['products']);
        _secs = raw.isEmpty
            ? [for (final x in _defaultSections) {'type': x, 'on': true, 'data': <String, dynamic>{}}]
            : [for (final x in raw) {'type': '${x['type']}', 'on': x['on'] != false, 'data': Map<String, dynamic>.from(asMap(x['data']))}];
        _dirty = false;
        _loading = false;
      });
    } catch (e) {
      setState(() { _error = errText(e); _loading = false; });
    }
  }

  Map<String, dynamic> get _payload => {..._site, 'sections': _secs};

  Future<bool> _saveDraft({bool quiet = false}) async {
    if (_slug.isEmpty) {
      toast(context, t('stu_need_site'), error: true);
      return false;
    }
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_merchant_site_draft', params: {'p_slug': _slug, 'p_site': _payload}),
        done: quiet ? null : t('stu_draft_saved'));
    if (!mounted) return false;
    setState(() { _busy = false; if (ok) { _hasDraft = true; _dirty = false; } });
    return ok;
  }

  Future<void> _publish() async {
    if (!await _saveDraft(quiet: true)) return;
    if (!mounted) return;
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_merchant_site_publish'), done: t('stu_published'));
    if (!mounted) return;
    setState(() { _busy = false; if (ok) _hasDraft = false; });
  }

  Future<void> _preview() async {
    if (_dirty && !await _saveDraft(quiet: true)) return;
    openUrl('$siteBase/b/$_slug?draft&devices');
  }

  Future<void> _discard() async {
    final ok = await run(context, () => sb.rpc('mk_merchant_site_discard'), done: t('stu_discarded'));
    if (ok) _load();
  }

  Future<void> _versions() async {
    List<Map<String, dynamic>> vs = [];
    try { vs = asList(await sb.rpc('mk_merchant_site_versions')); } catch (e) { if (mounted) toast(context, errText(e), error: true); return; }
    if (!mounted) return;
    final id = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: vs.isEmpty
            ? Padding(padding: const EdgeInsets.all(24), child: Text(t('stu_no_versions'), textAlign: TextAlign.center))
            : ListView(shrinkWrap: true, children: [
                Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(t('stu_versions_hint'), style: const TextStyle(color: Colors.black54))),
                for (final (i, v) in vs.indexed)
                  ListTile(
                    leading: CircleAvatar(child: Text('${vs.length - i}')),
                    title: Text(when(v['created_at'])),
                    subtitle: Text(t('stu_version_sub').replaceAll('{t}', '${v['template'] ?? '-'}').replaceAll('{n}', '${v['sections'] ?? 0}')),
                    trailing: i == 0 ? Chip(label: Text(t('stu_online'))) : const Icon(Icons.restore_rounded),
                    onTap: () => Navigator.pop(c, (v['id'] as num).toInt()),
                  ),
              ]),
      ),
    );
    if (id == null || !mounted) return;
    final ok = await run(context, () => sb.rpc('mk_merchant_site_restore', params: {'p_version': id}), done: t('stu_restored'));
    if (ok) _load();
  }

  Future<void> _add() async {
    final type = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final (k, ic) in studioTypes)
            ListTile(leading: Icon(ic, color: cOrange), title: Text(t('stu_t_$k')), subtitle: Text(t('stu_d_$k')), onTap: () => Navigator.pop(c, k)),
        ]),
      ),
    );
    if (type == null) return;
    final s = <String, dynamic>{'type': type, 'on': true, 'data': <String, dynamic>{}};
    final needsEdit = !['hero', 'trust', 'collections', 'products', 'about'].contains(type);
    if (needsEdit && !await _edit(s)) return;
    setState(() { _secs.add(s); _dirty = true; });
  }

  Future<bool> _edit(Map<String, dynamic> s) async {
    final data = Map<String, dynamic>.from(asMap(s['data']));
    final r = await Navigator.push<Map<String, dynamic>>(context, MaterialPageRoute(builder: (_) => _SectionEditor(type: '${s['type']}', data: data, products: _products)));
    if (r == null) return false;
    setState(() { s['data'] = r; _dirty = true; });
    return true;
  }

  IconData _icon(String type) => studioTypes.firstWhere((x) => x.$1 == type, orElse: () => studioTypes.first).$2;

  String _summary(Map<String, dynamic> s) {
    final d = asMap(s['data']);
    if ('${s['type']}' == 'featured') {
      final p = _products.where((x) => '${x['id']}' == '${d['product']}').firstOrNull;
      return p == null ? t('stu_d_featured') : '${p['name']}';
    }
    if ('${s['type']}' == 'faq') return t('stu_faq_n').replaceAll('{n}', '${asList(d['items']).length}');
    final txt = '${d['title'] ?? d['body'] ?? d['url'] ?? ''}'.trim();
    return txt.isEmpty ? t('stu_d_${s['type']}') : txt;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (did, _) async {
        if (did) return;
        final leave = await showDialog<bool>(context: context, builder: (c) => AlertDialog(
              content: Text(t('stu_unsaved')),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, true), child: Text(t('stu_leave'))),
                FilledButton(onPressed: () => Navigator.pop(c, false), child: Text(t('stu_stay'))),
              ]));
        if (leave == true && context.mounted) { setState(() => _dirty = false); Navigator.pop(context); }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('LENA Studio'), actions: [
          IconButton(tooltip: t('stu_versions'), onPressed: _busy ? null : _versions, icon: const Icon(Icons.history_rounded)),
          if (_hasDraft) IconButton(tooltip: t('stu_discard'), onPressed: _busy ? null : _discard, icon: const Icon(Icons.delete_sweep_outlined)),
        ]),
        floatingActionButton: _loading || _error != null ? null : FloatingActionButton.extended(
            onPressed: _add, icon: const Icon(Icons.add_rounded), label: Text(t('stu_add'))),
        bottomNavigationBar: _loading || _error != null ? null : SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              Expanded(child: OutlinedButton.icon(onPressed: _busy ? null : _preview, icon: const Icon(Icons.devices_rounded), label: Text(t('stu_preview')))),
              const SizedBox(width: 8),
              Expanded(child: OutlinedButton(onPressed: _busy || !_dirty ? null : () => _saveDraft(), child: Text(t('stu_save_draft')))),
              const SizedBox(width: 8),
              Expanded(child: FilledButton(onPressed: _busy || (!_dirty && !_hasDraft) ? null : _publish, child: Text(t('stu_publish')))),
            ]),
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
                : ReorderableListView(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 96),
                    header: Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(t('stu_hint'), style: const TextStyle(color: Colors.black54)),
                        const SizedBox(height: 8),
                        Wrap(spacing: 8, children: [
                          Chip(avatar: const Icon(Icons.link, size: 16), label: Text('/b/$_slug')),
                          Chip(
                            backgroundColor: _hasDraft || _dirty ? const Color(0xFFFFF1E6) : const Color(0xFFE8F7EE),
                            label: Text(_dirty ? t('stu_st_unsaved') : _hasDraft ? t('stu_st_draft') : t('stu_st_online')),
                          ),
                        ]),
                      ]),
                    ),
                    onReorder: (a, b) => setState(() {
                      if (b > a) b--;
                      _secs.insert(b, _secs.removeAt(a));
                      _dirty = true;
                    }),
                    children: [
                      for (final (i, s) in _secs.indexed)
                        Card(
                          key: ObjectKey(s),
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: Icon(_icon('${s['type']}'), color: s['on'] == false ? Colors.black26 : cOrange),
                            title: Text(t('stu_t_${s['type']}'), style: TextStyle(fontWeight: FontWeight.w800, color: s['on'] == false ? Colors.black38 : null)),
                            subtitle: Text(_summary(s), maxLines: 1, overflow: TextOverflow.ellipsis),
                            onTap: ['hero', 'trust', 'about'].contains(s['type']) ? null : () => _edit(s),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              Switch(value: s['on'] != false, onChanged: (v) => setState(() { s['on'] = v; _dirty = true; })),
                              PopupMenuButton<String>(
                                onSelected: (k) => setState(() {
                                  if (k == 'up' && i > 0) _secs.insert(i - 1, _secs.removeAt(i));
                                  if (k == 'down' && i < _secs.length - 1) _secs.insert(i + 1, _secs.removeAt(i));
                                  if (k == 'dup') _secs.insert(i + 1, {'type': s['type'], 'on': true, 'data': Map<String, dynamic>.from(asMap(s['data']))});
                                  if (k == 'del') _secs.removeAt(i);
                                  _dirty = true;
                                }),
                                itemBuilder: (_) => [
                                  PopupMenuItem(value: 'up', child: Text(t('stu_up'))),
                                  PopupMenuItem(value: 'down', child: Text(t('stu_down'))),
                                  PopupMenuItem(value: 'dup', child: Text(t('stu_dup'))),
                                  PopupMenuItem(value: 'del', child: Text(t('stu_del'), style: const TextStyle(color: Colors.red))),
                                ],
                              ),
                            ]),
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }
}

class _SectionEditor extends StatefulWidget {
  const _SectionEditor({required this.type, required this.data, required this.products});
  final String type;
  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> products;
  @override
  State<_SectionEditor> createState() => _SectionEditorState();
}

class _SectionEditorState extends State<_SectionEditor> {
  late final Map<String, TextEditingController> _c = {
    for (final k in ['title', 'body', 'button', 'link', 'url', 'ends_at']) k: TextEditingController(text: '${widget.data[k] ?? ''}'),
  };
  late String? _image = widget.data['image'] as String?;
  late String? _product = widget.data['product'] as String?;
  late String _align = '${widget.data['align'] ?? 'left'}';
  late final List<(TextEditingController, TextEditingController)> _faq = [
    for (final x in asList(widget.data['items'])) (TextEditingController(text: '${x['q'] ?? ''}'), TextEditingController(text: '${x['a'] ?? ''}')),
  ];

  Widget _field(String k, String label, {int lines = 1, String? hint, TextInputType? type}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(controller: _c[k], minLines: lines, maxLines: lines == 1 ? 1 : 8, keyboardType: type,
            decoration: InputDecoration(labelText: label, hintText: hint, border: const OutlineInputBorder())),
      );

  void _done() {
    final d = <String, dynamic>{};
    for (final e in _c.entries) {
      final v = e.value.text.trim();
      if (v.isNotEmpty) d[e.key] = v;
    }
    if (_image != null) d['image'] = _image;
    if (_product != null) d['product'] = _product;
    if (widget.type == 'text') d['align'] = _align;
    if (widget.type == 'faq') {
      d['items'] = [for (final (q, a) in _faq) if (q.text.trim().isNotEmpty) {'q': q.text.trim(), 'a': a.text.trim()}];
    }
    if (widget.type == 'video' && !RegExp(r'^https://(www\.|m\.)?(youtube\.com|youtu\.be)/').hasMatch('${d['url'] ?? ''}')) {
      toast(context, t('stu_bad_video'), error: true);
      return;
    }
    if (widget.type == 'featured' && _product == null) {
      toast(context, t('stu_pick_product'), error: true);
      return;
    }
    if (widget.type == 'countdown' && !RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch('${d['ends_at'] ?? ''}')) {
      toast(context, t('stu_pick_date'), error: true);
      return;
    }
    Navigator.pop(context, d);
  }

  @override
  Widget build(BuildContext context) {
    final ty = widget.type;
    return Scaffold(
      appBar: AppBar(title: Text(t('stu_t_$ty')), actions: [TextButton(onPressed: _done, child: Text(t('stu_ok')))]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(t('stu_d_$ty'), style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 14),
        _field('title', ty == 'featured' ? t('stu_f_label') : t('stu_f_title')),
        if (['text', 'banner', 'countdown', 'featured'].contains(ty)) _field('body', t('stu_f_body'), lines: ty == 'text' ? 5 : 2),
        if (ty == 'text')
          SegmentedButton<String>(
            segments: [ButtonSegment(value: 'left', label: Text(t('stu_left'))), ButtonSegment(value: 'center', label: Text(t('stu_center')))],
            selected: {_align},
            onSelectionChanged: (v) => setState(() => _align = v.first),
          ),
        if (ty == 'banner') ...[
          _field('button', t('stu_f_button')),
          _field('link', t('stu_f_link'), hint: 'https://…  /b/…'),
          Row(children: [
            if (_image != null)
              ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(publicUrl(_image!), width: 96, height: 64, fit: BoxFit.cover)),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: () async { final p = await pickAndUpload(context); if (p != null) setState(() => _image = p); },
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(_image == null ? t('stu_f_image') : t('stu_f_image_change')),
            ),
            if (_image != null) IconButton(onPressed: () => setState(() => _image = null), icon: const Icon(Icons.close)),
          ]),
        ],
        if (ty == 'countdown')
          OutlinedButton.icon(
            icon: const Icon(Icons.event_rounded),
            label: Text(_c['ends_at']!.text.isEmpty ? t('stu_f_ends') : '${t('stu_f_ends')} : ${_c['ends_at']!.text}'),
            onPressed: () async {
              final now = DateTime.now();
              final d = await showDatePicker(context: context, firstDate: now, lastDate: now.add(const Duration(days: 365)), initialDate: now.add(const Duration(days: 3)));
              if (d != null) setState(() => _c['ends_at']!.text = '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}');
            },
          ),
        if (ty == 'video') _field('url', t('stu_f_video'), hint: 'https://youtu.be/…', type: TextInputType.url),
        if (ty == 'featured')
          DropdownButtonFormField<String>(
            initialValue: widget.products.any((p) => '${p['id']}' == _product) ? _product : null,
            isExpanded: true,
            decoration: InputDecoration(labelText: t('stu_f_product'), border: const OutlineInputBorder()),
            items: [for (final p in widget.products) DropdownMenuItem(value: '${p['id']}', child: Text('${p['name']}', overflow: TextOverflow.ellipsis))],
            onChanged: (v) => setState(() => _product = v),
          ),
        if (ty == 'faq') ...[
          for (final (i, (q, a)) in _faq.indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: TextField(controller: q, decoration: InputDecoration(labelText: t('stu_f_q')))),
                    IconButton(onPressed: () => setState(() => _faq.removeAt(i)), icon: const Icon(Icons.close)),
                  ]),
                  TextField(controller: a, minLines: 1, maxLines: 5, decoration: InputDecoration(labelText: t('stu_f_a'))),
                ]),
              ),
            ),
          if (_faq.length < 12)
            TextButton.icon(onPressed: () => setState(() => _faq.add((TextEditingController(), TextEditingController()))),
                icon: const Icon(Icons.add), label: Text(t('stu_f_add_q'))),
        ],
        const SizedBox(height: 20),
        FilledButton(onPressed: _done, child: Text(t('stu_ok'))),
      ]),
    );
  }
}


/// Ouvre l'éditeur visuel (panneau latéral + aperçu en direct, glisser-déposer) : /b/studio/.
/// Sur le web, il partage la connexion de l'application. Dans l'APK, il s'ouvre dans le navigateur.
Future<void> openVisualStudio(BuildContext context, {String? tab}) async {
  final url = Uri.parse('$siteBase/b/studio/${tab != null ? '?tab=$tab' : ''}');
  if (kIsWeb) {
    await launchUrl(url, webOnlyWindowName: '_blank');
    return;
  }
  final go = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('LENA Studio'),
      content: Text(t('vs_apk_hint')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('vs_open'))),
      ],
    ),
  );
  if (go == true) await launchUrl(url, mode: LaunchMode.externalApplication);
}
