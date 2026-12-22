// Automatisations du commerçant : « Quand … et si … alors … ».
// Les règles tournent sur le serveur chaque minute (mk.rules_tick) ; ici on les crée, active et suit.
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';

const ruleTriggers = ['order_new', 'stock_low', 'order_refused'];
const _actionsFor = {
  'order_new': ['notify', 'auto_accept', 'auto_reject'],
  'stock_low': ['notify', 'hide_product'],
  'order_refused': ['notify'],
};

/// Modèles prêts à l'emploi : (clé, déclencheur, action, conditions)
const _presets = <(String, String, String, Map<String, Object>)>[
  ('p_new', 'order_new', 'notify', {}),
  ('p_big', 'order_new', 'notify', {'min_total': 300}),
  ('p_accept', 'order_new', 'auto_accept', {'max_refusals': 0}),
  ('p_reject', 'order_new', 'auto_reject', {'min_refusals': 2}),
  ('p_low', 'stock_low', 'notify', {'stock_at_most': 3}),
  ('p_hide', 'stock_low', 'hide_product', {'stock_at_most': 0}),
  ('p_refused', 'order_refused', 'notify', {}),
];

class MerchantAutomationsScreen extends StatefulWidget {
  const MerchantAutomationsScreen({super.key});
  @override
  State<MerchantAutomationsScreen> createState() => _MerchantAutomationsScreenState();
}

class _MerchantAutomationsScreenState extends State<MerchantAutomationsScreen> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() async => asMap(await sb.rpc('mk_merchant_rules'));
  void _reload() => setState(() => _f = _load());

  Future<void> _open([Map<String, dynamic>? rule, (String, String, String, Map<String, Object>)? preset]) async {
    final saved = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => _RuleEditor(rule: rule, preset: preset)));
    if (saved == true) _reload();
  }

  Future<void> _toggle(Map<String, dynamic> r, bool on) async {
    final ok = await run(context, () => sb.rpc('mk_merchant_rule_save', params: {
          'p_id': r['id'], 'p_name': r['name'], 'p_trigger': r['trigger'], 'p_cond': r['cond'], 'p_action': r['action'], 'p_params': r['params'], 'p_active': on,
        }));
    if (ok) _reload();
  }

  Future<void> _presetsSheet() async {
    final p = await showModalBottomSheet<(String, String, String, Map<String, Object>)>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 8), child: Text(t('au_presets'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
          for (final x in _presets)
            ListTile(
              leading: Icon(_actionIcon(x.$3), color: cOrange),
              title: Text(t('au_${x.$1}')),
              subtitle: Text(t('au_${x.$1}_d')),
              onTap: () => Navigator.pop(c, x),
            ),
          ListTile(leading: const Icon(Icons.tune_rounded), title: Text(t('au_custom')), onTap: () => Navigator.pop(c, ('custom', 'order_new', 'notify', <String, Object>{}))),
        ]),
      ),
    );
    if (p != null) _open(null, p.$1 == 'custom' ? null : p);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('au_title'))),
        floatingActionButton: FloatingActionButton.extended(onPressed: _presetsSheet, icon: const Icon(Icons.add_rounded), label: Text(t('au_add'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.hasError) return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(errText(s.error!))));
            if (!s.hasData) return const Center(child: CircularProgressIndicator());
            final rules = asList(s.data!['rules']), runs = asList(s.data!['runs']);
            return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 96), children: [
              Text(t('au_intro'), style: const TextStyle(color: Colors.black54)),
              const SizedBox(height: 10),
              if (rules.isEmpty)
                Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [
                  const Icon(Icons.auto_mode_rounded, size: 40, color: cOrange),
                  const SizedBox(height: 8),
                  Text(t('au_empty'), textAlign: TextAlign.center),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _presetsSheet, child: Text(t('au_presets'))),
                ]))),
              for (final r in rules)
                Card(
                  child: ListTile(
                    onTap: () => _open(r),
                    leading: Icon(_actionIcon('${r['action']}'), color: r['active'] == true ? cOrange : Colors.black26),
                    title: Text('${r['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${t('au_when')} ${t('au_t_${r['trigger']}')} → ${t('au_a_${r['action']}')}'
                        '${(r['runs'] as num? ?? 0) > 0 ? ' · ${t('au_runs').replaceAll('{n}', '${r['runs']}')}' : ''}'),
                    trailing: Switch(value: r['active'] == true, onChanged: (v) => _toggle(r, v)),
                  ),
                ),
              if (runs.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(t('au_history'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 6),
                for (final x in runs)
                  ListTile(
                    dense: true,
                    leading: Icon(x['ok'] == true ? Icons.check_circle_rounded : Icons.error_rounded, color: x['ok'] == true ? cGreen : Colors.red),
                    title: Text('${x['rule'] ?? '-'}'),
                    subtitle: Text(x['ok'] == true ? '${t('au_a_${x['note']}')} · ${when(x['at'])}' : '${x['note'] ?? ''} · ${when(x['at'])}'),
                  ),
              ],
            ]);
          },
        ),
      );
}

IconData _actionIcon(String a) => switch (a) {
      'auto_accept' => Icons.check_circle_outline_rounded,
      'auto_reject' => Icons.block_rounded,
      'hide_product' => Icons.visibility_off_outlined,
      _ => Icons.notifications_active_outlined,
    };

class _RuleEditor extends StatefulWidget {
  const _RuleEditor({this.rule, this.preset});
  final Map<String, dynamic>? rule;
  final (String, String, String, Map<String, Object>)? preset;
  @override
  State<_RuleEditor> createState() => _RuleEditorState();
}

class _RuleEditorState extends State<_RuleEditor> {
  late final Map<String, dynamic> _cond = Map<String, dynamic>.from(asMap(widget.rule?['cond'] ?? widget.preset?.$4 ?? {}));
  late String _trigger = '${widget.rule?['trigger'] ?? widget.preset?.$2 ?? 'order_new'}';
  late String _action = '${widget.rule?['action'] ?? widget.preset?.$3 ?? 'notify'}';
  late final _name = TextEditingController(text: '${widget.rule?['name'] ?? (widget.preset != null ? t('au_${widget.preset!.$1}') : '')}');
  late final _message = TextEditingController(text: '${asMap(widget.rule?['params'])['message'] ?? ''}');
  late final _reason = TextEditingController(text: '${asMap(widget.rule?['params'])['reason'] ?? ''}');
  late final Map<String, TextEditingController> _n = {
    for (final k in ['min_total', 'max_total', 'min_refusals', 'max_refusals', 'stock_at_most']) k: TextEditingController(text: _cond[k] == null ? '' : '${_cond[k]}'),
  };
  late final Set<String> _govs = {for (final g in asList(_cond['governorates'])) '$g'};
  bool _busy = false;

  Widget _num(String k, String label, {String? suffix}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(controller: _n[k], keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: label, suffixText: suffix, border: const OutlineInputBorder(), isDense: true)),
      );

  Future<void> _save() async {
    final cond = <String, dynamic>{
      for (final e in _n.entries)
        if (e.value.text.trim().isNotEmpty && (_trigger == 'stock_low') == (e.key == 'stock_at_most')) e.key: e.value.text.trim(),
      if (_trigger != 'stock_low' && _govs.isNotEmpty) 'governorates': _govs.toList(),
    };
    setState(() => _busy = true);
    final ok = await run(context, () => sb.rpc('mk_merchant_rule_save', params: {
          'p_id': widget.rule?['id'], 'p_name': _name.text.trim(), 'p_trigger': _trigger, 'p_cond': cond, 'p_action': _action,
          'p_params': {'message': _message.text.trim(), 'reason': _reason.text.trim()}, 'p_active': widget.rule?['active'] ?? true,
        }), done: t('au_saved'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  Future<void> _delete() async {
    final yes = await showDialog<bool>(context: context, builder: (c) => AlertDialog(content: Text(t('au_delete_q')), actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(t('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(t('au_delete'))),
        ]));
    if (yes != true || !mounted) return;
    final ok = await run(context, () => sb.rpc('mk_merchant_rule_delete', params: {'p_id': widget.rule!['id']}));
    if (ok && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final acts = _actionsFor[_trigger]!;
    if (!acts.contains(_action)) _action = acts.first;
    final govs = AppState.i.governorates;
    return Scaffold(
      appBar: AppBar(title: Text(widget.rule == null ? t('au_new') : t('au_edit')), actions: [
        if (widget.rule != null) IconButton(onPressed: _delete, icon: const Icon(Icons.delete_outline_rounded)),
      ]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(controller: _name, decoration: InputDecoration(labelText: t('au_name'), border: const OutlineInputBorder())),
        const SizedBox(height: 18),
        Text(t('au_when'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        Wrap(spacing: 8, children: [
          for (final k in ruleTriggers) ChoiceChip(label: Text(t('au_t_$k')), selected: _trigger == k, onSelected: (_) => setState(() => _trigger = k)),
        ]),
        const SizedBox(height: 18),
        Text(t('au_if'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        const SizedBox(height: 8),
        if (_trigger == 'stock_low')
          _num('stock_at_most', t('au_c_stock'))
        else ...[
          Row(children: [
            Expanded(child: _num('min_total', t('au_c_min_total'), suffix: 'DT')),
            const SizedBox(width: 8),
            Expanded(child: _num('max_total', t('au_c_max_total'), suffix: 'DT')),
          ]),
          Row(children: [
            Expanded(child: _num('min_refusals', t('au_c_min_ref'))),
            const SizedBox(width: 8),
            Expanded(child: _num('max_refusals', t('au_c_max_ref'))),
          ]),
          Text(t('au_c_refusals_hint'), style: const TextStyle(color: Colors.black54, fontSize: 12.5)),
          const SizedBox(height: 10),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(_govs.isEmpty ? t('au_c_govs_all') : t('au_c_govs_n').replaceAll('{n}', '${_govs.length}')),
            children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final g in govs)
                  FilterChip(label: Text(g), selected: _govs.contains(g), onSelected: (v) => setState(() => v ? _govs.add(g) : _govs.remove(g))),
              ]),
            ],
          ),
        ],
        const SizedBox(height: 18),
        Text(t('au_then'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        for (final a in acts)
          RadioListTile<String>(value: a, groupValue: _action, onChanged: (v) => setState(() => _action = v!), contentPadding: EdgeInsets.zero,
              title: Text(t('au_a_$a')), subtitle: Text(t('au_ad_$a'))),
        if (_action == 'notify')
          TextField(controller: _message, maxLines: 2,
              decoration: InputDecoration(labelText: t('au_message'), helperText: _trigger == 'stock_low' ? '{product} {stock}' : '{number} {total} {customer} {governorate}',
                  border: const OutlineInputBorder())),
        if (_action == 'auto_reject')
          TextField(controller: _reason, maxLines: 2, decoration: InputDecoration(labelText: t('au_reason'), border: const OutlineInputBorder())),
        if (_action == 'auto_reject' || _action == 'auto_accept')
          Padding(padding: const EdgeInsets.only(top: 10), child: Text(t('au_auto_warn'), style: const TextStyle(color: Color(0xFFB45309), fontSize: 13))),
        const SizedBox(height: 24),
        FilledButton(onPressed: _busy ? null : _save, child: Text(t('au_save'))),
      ]),
    );
  }
}
