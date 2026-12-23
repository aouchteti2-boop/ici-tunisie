// LENA IA (gratuit) : propositions de descriptions de produits et de textes du site.
// Le texte est proposé, le commerçant le relit, le modifie s'il veut, puis « Appliquer » ou « Refuser ».
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;
import 'core.dart';
import 'i18n.dart';

/// Demande une proposition à la fonction mk-ai. Renvoie null si erreur (déjà affichée).
Future<Map<String, dynamic>?> askLenaAi(BuildContext context, String task, {String? ref, String lang = 'fr'}) async {
  try {
    final r = await sb.functions.invoke('mk-ai', body: {'task': task, 'ref': ref, 'lang': lang});
    return asMap(r.data);
  } on FunctionException catch (e) {
    final msg = asMap(e.details)['error'] ?? e.reasonPhrase ?? '${e.status}';
    if (context.mounted) toast(context, errText('$msg'), error: true);
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
  return null;
}

class MerchantAiScreen extends StatefulWidget {
  const MerchantAiScreen({super.key});
  @override
  State<MerchantAiScreen> createState() => _MerchantAiScreenState();
}

class _MerchantAiScreenState extends State<MerchantAiScreen> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _history = false, _busy = false;
  String _lang = I18n.lang == 'ar' ? 'ar' : 'fr';
  String _progress = '';
  final Map<String, TextEditingController> _edits = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final d = asMap(await sb.rpc('mk_ai_suggestions', params: {'p_status': _history ? 'all' : 'pending'}));
      if (mounted) setState(() { _d = d; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    }
  }

  bool get _owner => asMap(AppState.i.me['merchant'])['member_role'] == null;

  Future<void> _gen(String task, [List<Map<String, dynamic>> products = const []]) async {
    setState(() => _busy = true);
    var gemini = 0, model = 0;
    if (task == 'site_texts') {
      setState(() => _progress = t('ai_working'));
      final r = await askLenaAi(context, task, lang: _lang);
      if (r != null) r['source'] == 'gemini' ? gemini++ : model++;
    } else {
      for (final (i, p) in products.take(5).indexed) {
        if (!mounted) return;
        setState(() => _progress = '${t('ai_working')} ${i + 1}/${products.take(5).length} · ${p['name']}');
        final r = await askLenaAi(context, task, ref: '${p['id']}', lang: _lang);
        if (r == null) break;
        r['source'] == 'gemini' ? gemini++ : model++;
      }
    }
    if (!mounted) return;
    setState(() { _busy = false; _progress = ''; });
    if (model > 0 && gemini == 0) toast(context, t('ai_template_used'));
    _load();
  }

  Future<void> _decide(Map<String, dynamic> s, bool ok) async {
    final c = _edits[s['id']];
    final key = s['task'] == 'product_description' ? 'description' : null;
    final payload = ok && c != null && key != null ? {key: c.text} : null;
    final done = await run(context, () => sb.rpc('mk_ai_decide', params: {'p_id': s['id'], 'p_accept': ok, 'p_payload': payload}),
        done: ok ? (s['task'] == 'site_texts' ? t('ai_applied_site') : t('ai_applied')) : t('ai_rejected'));
    if (done) { _edits.remove(s['id']); _load(); }
  }

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      appBar: AppBar(title: const Text('LENA IA'), actions: [
        TextButton(style: TextButton.styleFrom(foregroundColor: Colors.white), onPressed: () { setState(() { _history = !_history; _d = null; }); _load(); }, child: Text(_history ? t('ai_pending') : t('ai_history'))),
      ]),
      body: _error != null
          ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!)))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 40), children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: const LinearGradient(colors: [Color(0xFF3B1E8F), Color(0xFF1565D8)])),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Text('✨ LENA IA', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                          const SizedBox(width: 8),
                          Chip(label: Text(t('ai_free')), visualDensity: VisualDensity.compact),
                          const Spacer(),
                          Text('${d['used_today'] ?? 0}/${d['limit'] ?? 40}', style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 6),
                        Text(t('ai_intro'), style: const TextStyle(color: Color(0xFFDCE4F7))),
                        const SizedBox(height: 10),
                        SegmentedButton<String>(
                          style: SegmentedButton.styleFrom(backgroundColor: Colors.white24, foregroundColor: Colors.white, selectedBackgroundColor: Colors.white, selectedForegroundColor: const Color(0xFF1565D8)),
                          segments: const [ButtonSegment(value: 'fr', label: Text('Français')), ButtonSegment(value: 'ar', label: Text('العربية'))],
                          selected: {_lang},
                          onSelectionChanged: (v) => setState(() => _lang = v.first),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    if (_busy)
                      Card(child: ListTile(leading: const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 3)), title: Text(_progress)))
                    else if (!_history) ...[
                      Card(
                        child: ListTile(
                          leading: const Icon(Icons.description_outlined, color: cOrange),
                          title: Text(t('ai_missing'), style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(asList(d['missing']).isEmpty ? t('ai_missing_none') : t('ai_missing_n').replaceAll('{n}', '${asList(d['missing']).length}')),
                          trailing: asList(d['missing']).isEmpty ? const Icon(Icons.check_circle, color: cGreen) : FilledButton(onPressed: () => _gen('product_description', asList(d['missing'])), child: Text(t('ai_write'))),
                        ),
                      ),
                      if (_owner)
                        Card(
                          child: ListTile(
                            leading: const Icon(Icons.web_rounded, color: cBlue),
                            title: Text(t('ai_site'), style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Text(t('ai_site_sub')),
                            trailing: OutlinedButton(onPressed: () => _gen('site_texts'), child: Text(t('ai_propose'))),
                          ),
                        ),
                      if (asList(d['missing']).isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 8),
                          child: Wrap(spacing: 6, runSpacing: 6, children: [
                            for (final p in asList(d['missing']).take(12))
                              ActionChip(avatar: const Icon(Icons.auto_awesome, size: 16), label: Text('${p['name']}', overflow: TextOverflow.ellipsis),
                                  onPressed: () => _gen('product_description', [p])),
                          ]),
                        ),
                    ],
                    const SizedBox(height: 8),
                    Text(_history ? t('ai_history') : t('ai_to_review'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                    const SizedBox(height: 6),
                    if (asList(d['items']).isEmpty) Padding(padding: const EdgeInsets.all(20), child: Text(t('ai_empty'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54))),
                    for (final s in asList(d['items'])) _card(s),
                    const SizedBox(height: 16),
                    Text(t('ai_privacy'), style: const TextStyle(fontSize: 12, color: Colors.black45)),
                  ]),
                ),
    );
  }

  Widget _card(Map<String, dynamic> s) {
    final p = asMap(s['payload']);
    final pending = s['status'] == 'pending';
    final isProduct = s['task'] == 'product_description';
    final c = isProduct && pending ? _edits.putIfAbsent('${s['id']}', () => TextEditingController(text: '${p['description'] ?? ''}')) : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(isProduct ? Icons.inventory_2_outlined : Icons.web_rounded, size: 18, color: cMuted),
            const SizedBox(width: 6),
            Expanded(child: Text(isProduct ? '${asMap(s['product'])['name'] ?? '—'}' : t('ai_site'), style: const TextStyle(fontWeight: FontWeight.w800))),
            Chip(visualDensity: VisualDensity.compact, label: Text(s['source'] == 'gemini' ? 'Gemini' : t('ai_model'), style: const TextStyle(fontSize: 11))),
            if (!pending) ...[
              const SizedBox(width: 4),
              Chip(visualDensity: VisualDensity.compact, backgroundColor: s['status'] == 'applied' ? const Color(0xFFE8F7EE) : const Color(0xFFFDECEC),
                  label: Text(s['status'] == 'applied' ? t('ai_st_applied') : t('ai_st_rejected'), style: const TextStyle(fontSize: 11))),
            ],
          ]),
          const SizedBox(height: 8),
          if (c != null)
            TextField(controller: c, minLines: 4, maxLines: 12, decoration: const InputDecoration(border: OutlineInputBorder()))
          else if (isProduct)
            Text('${p['description'] ?? ''}')
          else
            for (final k in ['title', 'subtitle', 'announce', 'about'])
              if ((p[k] ?? '').toString().isNotEmpty)
                Padding(padding: const EdgeInsets.only(bottom: 6), child: Text.rich(TextSpan(children: [
                  TextSpan(text: '${t('ai_k_$k')} : ', style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: '${p[k]}'),
                ]))),
          if (pending) ...[
            const SizedBox(height: 10),
            Row(children: [
              TextButton(onPressed: () => _decide(s, false), child: Text(t('ai_reject'))),
              const Spacer(),
              FilledButton.icon(onPressed: () => _decide(s, true), icon: const Icon(Icons.check_rounded), label: Text(t('ai_apply'))),
            ]),
          ],
        ]),
      ),
    );
  }
}
