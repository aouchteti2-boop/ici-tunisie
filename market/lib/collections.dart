// Collections de la boutique (ex. « Idées cadeaux », « Nouveautés ») : affichées sur le site /b/<nom>.
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';

class MerchantCollectionsScreen extends StatefulWidget {
  const MerchantCollectionsScreen({super.key});
  @override
  State<MerchantCollectionsScreen> createState() => _MerchantCollectionsScreenState();
}

class _MerchantCollectionsScreenState extends State<MerchantCollectionsScreen> {
  late Future<List<Object?>> _f = _load();
  Future<List<Object?>> _load() => Future.wait([sb.rpc('mk_merchant_collections'), sb.rpc('mk_merchant_products')]);
  void _reload() => setState(() => _f = _load());

  Future<void> _edit(Map<String, dynamic>? c, List<Map<String, dynamic>> products) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _CollectionEditor(c: c, products: products)));
    if (saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final cols = s.hasData ? asList(s.data![0]) : <Map<String, dynamic>>[];
          final products = s.hasData ? asList(s.data![1]) : <Map<String, dynamic>>[];
          return Scaffold(
            appBar: AppBar(title: Text(t('co_title'))),
            floatingActionButton: s.hasData
                ? FloatingActionButton.extended(onPressed: () => _edit(null, products), icon: const Icon(Icons.add), label: Text(t('co_new')))
                : null,
            body: s.connectionState != ConnectionState.done
                ? const Center(child: CircularProgressIndicator())
                : s.hasError
                    ? EmptyState(errText(s.error!))
                    : cols.isEmpty
                        ? EmptyState(t('co_empty'), icon: Icons.collections_bookmark_outlined)
                        : ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
                            Text(t('co_hint'), style: const TextStyle(color: cMuted)),
                            const SizedBox(height: 10),
                            for (final c in cols)
                              Box(padding: const EdgeInsets.all(4), children: [
                                ListTile(
                                  leading: Icon(Icons.collections_bookmark_rounded, color: c['active'] == true ? cOrange : cMuted),
                                  title: Text('${c['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                                  subtitle: Text('${tProducts(asList(c['products']).length)}${c['active'] == true ? '' : ' · ${t('co_hidden')}'}'),
                                  trailing: const Icon(Icons.chevron_right_rounded),
                                  onTap: () => _edit(c, products),
                                ),
                              ]),
                          ]),
          );
        },
      );
}

class _CollectionEditor extends StatefulWidget {
  final Map<String, dynamic>? c;
  final List<Map<String, dynamic>> products;
  const _CollectionEditor({this.c, required this.products});
  @override
  State<_CollectionEditor> createState() => _CollectionEditorState();
}

class _CollectionEditorState extends State<_CollectionEditor> {
  late final _name = TextEditingController(text: '${widget.c?['name'] ?? ''}');
  late final _desc = TextEditingController(text: '${widget.c?['description'] ?? ''}');
  late final _sort = TextEditingController(text: '${widget.c?['sort'] ?? 0}');
  late bool _active = widget.c?['active'] != false;
  late final Set<String> _sel = {for (final p in asList(widget.c?['products'])) '$p'};
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_collection_save', params: {
          'p_id': widget.c?['id'], 'p_name': _name.text.trim(), 'p_description': _desc.text.trim(), 'p_image': widget.c?['image'],
          'p_sort': int.tryParse(_sort.text) ?? 0, 'p_active': _active, 'p_products': _sel.toList(),
        }), done: t('saved'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(t('co_delete')),
        content: Text(t('co_delete_q')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('co_delete'))),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_collection_delete', params: {'p_id': widget.c!['id']}), done: t('saved')) && mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.c == null ? t('co_new') : t('co_edit')), actions: [
          if (widget.c != null) IconButton(tooltip: t('co_delete'), onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded)),
        ]),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton.icon(onPressed: _busy ? null : _save, icon: const Icon(Icons.check_rounded), label: Text(t('save'))),
          ),
        ),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _name, maxLength: 60, decoration: InputDecoration(labelText: t('co_name'))),
          TextField(controller: _desc, maxLength: 400, maxLines: 3, decoration: InputDecoration(labelText: t('co_desc'))),
          Row(children: [
            Expanded(child: TextField(controller: _sort, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('co_sort')))),
            const SizedBox(width: 12),
            Expanded(child: SwitchListTile(value: _active, title: Text(t('co_visible')), onChanged: (v) => setState(() => _active = v))),
          ]),
          SectionTitle(tf('co_products', {'n': _sel.length})),
          if (widget.products.isEmpty) EmptyState(t('empty')),
          for (final p in widget.products)
            CheckboxListTile(
              value: _sel.contains('${p['id']}'),
              onChanged: (v) => setState(() => v == true ? _sel.add('${p['id']}') : _sel.remove('${p['id']}')),
              secondary: NetImage((p['images'] as List?)?.firstOrNull as String?, width: 44, height: 44),
              title: Text('${p['name']}'),
              subtitle: Text(money(p['price'])),
            ),
        ]),
      );
}
