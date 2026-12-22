// Journal des modifications de la boutique : qui a changé quoi, quand, avant et après.
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';

class MerchantActionsScreen extends StatefulWidget {
  const MerchantActionsScreen({super.key});
  @override
  State<MerchantActionsScreen> createState() => _MerchantActionsScreenState();
}

class _MerchantActionsScreenState extends State<MerchantActionsScreen> {
  final _items = <Map<String, dynamic>>[];
  bool _loading = true, _end = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final l = asList(await sb.rpc('mk_merchant_actions', params: {'p_before': _items.isEmpty ? null : _items.last['id'], 'p_limit': 50}));
      setState(() { _items.addAll(l); _end = l.length < 50; });
    } catch (e) {
      setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _target(String? t) => switch (t) {
        'products' => t2('al_product'),
        'merchants' => t2('al_store'),
        'promo_codes' => t2('al_promo'),
        'flash_offers' => t2('al_flash'),
        _ => t ?? '',
      };

  String t2(String k) => t(k);

  String _who(String? s) => switch (s) {
        'commercant' => t('al_you'),
        'equipe_lena' => t('al_lena'),
        'ia' => t('al_ai'),
        'systeme' => t('al_system'),
        _ => t('al_other'),
      };

  String _val(Object? v) {
    if (v == null) return '—';
    if (v is bool) return v ? t('al_yes') : t('al_no');
    if (v is num) return '$v';
    if (v is String) return v.length > 60 ? '${v.substring(0, 60)}…' : v;
    if (v is List) return tf('al_items', {'n': v.length});
    return t('al_changed');
  }

  String _field(String k) {
    final key = 'al_f_$k';
    final s = t(key);
    return s == key ? k : s;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('al_title'))),
        body: _error != null && _items.isEmpty
            ? EmptyState(_error!)
            : _items.isEmpty && !_loading
                ? EmptyState(t('al_empty'), icon: Icons.history_rounded)
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _items.length + 1,
                    itemBuilder: (_, i) {
                      if (i == _items.length) {
                        if (_loading) return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
                        if (_end) return const SizedBox(height: 24);
                        return Center(child: OutlinedButton(onPressed: _load, child: Text(t('al_more'))));
                      }
                      final e = _items[i];
                      final before = asMap(e['before']), after = asMap(e['after']);
                      final keys = {...before.keys, ...after.keys}.toList();
                      final action = '${e['action']}';
                      return Box(padding: const EdgeInsets.all(12), children: [
                        Row(children: [
                          Icon(action == 'insert' ? Icons.add_circle_outline : action == 'delete' ? Icons.remove_circle_outline : Icons.edit_outlined,
                              size: 18, color: action == 'delete' ? cRed : cBlue),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text('${_target(e['target'] as String?)} · ${t('al_a_$action')}',
                                style: const TextStyle(fontWeight: FontWeight.w800)),
                          ),
                          Pill(_who(e['source'] as String?)),
                        ]),
                        const SizedBox(height: 4),
                        Text('${e['created_at']}'.replaceFirst('T', ' ').substring(0, 16), style: const TextStyle(color: cMuted, fontSize: 12)),
                        const SizedBox(height: 6),
                        for (final k in keys.take(8))
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              action == 'update' ? '${_field(k)} : ${_val(before[k])} → ${_val(after[k])}' : '${_field(k)} : ${_val(after[k] ?? before[k])}',
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                      ]);
                    },
                  ),
      );
}
