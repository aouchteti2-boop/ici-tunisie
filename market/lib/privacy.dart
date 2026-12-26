// Confidentialité du commerçant : boutique privée (hors marketplace) et numéros bloqués (commandes de concurrents).
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';

class MerchantPrivacyScreen extends StatefulWidget {
  const MerchantPrivacyScreen({super.key});
  @override
  State<MerchantPrivacyScreen> createState() => _MerchantPrivacyScreenState();
}

class _MerchantPrivacyScreenState extends State<MerchantPrivacyScreen> {
  bool? _hidden;
  List<Map<String, dynamic>> _blocks = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([sb.rpc('mk_merchant_privacy'), sb.rpc('mk_merchant_blocks')]);
      if (!mounted) return;
      setState(() {
        _hidden = asMap(r[0])['market_hidden'] == true;
        _blocks = asList(r[1]);
        _loading = false;
      });
    } catch (e, st) {
      logError(e, 'privacy', st);
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setHidden(bool hidden) async {
    final old = _hidden;
    setState(() => _hidden = hidden);
    final ok = await run(context, () => sb.rpc('mk_merchant_privacy', params: {'p_hidden': hidden}), done: t('pv_saved'));
    if (!ok && mounted) setState(() => _hidden = old);
  }

  Future<void> _add() async {
    final phone = await askText(context, t('pv_block_add'), label: t('pv_phone'));
    if (phone == null || phone.trim().isEmpty || !mounted) return;
    Object? res;
    final ok = await run(context, () async => res = await sb.rpc('mk_merchant_block', params: {'p_phone': phone}), done: t('pv_blocked'));
    if (ok && mounted) setState(() => _blocks = asList(res));
  }

  Future<void> _remove(Map<String, dynamic> b) async {
    Object? res;
    final ok = await run(context, () async => res = await sb.rpc('mk_merchant_unblock', params: {'p_id': b['id']}), done: t('pv_unblocked'));
    if (ok && mounted) setState(() => _blocks = asList(res));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(t('pv_shop_title'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Box(children: [
                Row(children: [
                  const Icon(Icons.lock_rounded, color: cNavy),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t('pv_data_t'), style: const TextStyle(fontWeight: FontWeight.w900))),
                ]),
                const SizedBox(height: 6),
                Text(t('pv_data_s'), style: const TextStyle(color: cMuted)),
              ]),
              const SizedBox(height: 12),
              Box(children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _hidden != true,
                  onChanged: _hidden == null ? null : (v) => _setHidden(!v),
                  title: Text(t('pv_market_t'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text(_hidden == true ? t('pv_market_off') : t('pv_market_on')),
                ),
              ]),
              const SizedBox(height: 12),
              Box(children: [
                Row(children: [
                  const Icon(Icons.block_rounded, color: cRed),
                  const SizedBox(width: 8),
                  Expanded(child: Text(t('pv_blocks_t'), style: const TextStyle(fontWeight: FontWeight.w900))),
                  TextButton.icon(onPressed: _add, icon: const Icon(Icons.add_rounded), label: Text(t('pv_add'))),
                ]),
                Text(t('pv_blocks_s'), style: const TextStyle(color: cMuted)),
                const SizedBox(height: 8),
                if (_blocks.isEmpty)
                  Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(t('pv_none'), style: const TextStyle(color: cMuted)))
                else
                  for (final b in _blocks)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.phone_disabled_rounded, color: cRed),
                      title: Text('${b['name'] ?? ''}'.trim().isEmpty ? '${b['phone8'] ?? t('pv_client')}' : '${b['name']}'),
                      subtitle: Text([if (b['phone8'] != null) '${b['phone8']}', if ('${b['note'] ?? ''}'.isNotEmpty) '${b['note']}'].join(' · ')),
                      trailing: TextButton(onPressed: () => _remove(b), child: Text(t('pv_unblock'))),
                    ),
              ]),
            ]),
    );
  }
}

/// Bouton « Bloquer ce client » sur une commande (côté commerçant).
class BlockClientButton extends StatelessWidget {
  final String orderId;
  final VoidCallback? onDone;
  const BlockClientButton({super.key, required this.orderId, this.onDone});
  @override
  Widget build(BuildContext context) {
    return TextButton.icon(
      style: TextButton.styleFrom(foregroundColor: cRed),
      onPressed: () async {
        final note = await askText(context, t('pv_block_order'), label: t('pv_note'), required: false);
        if (note == null || !context.mounted) return;
        final ok = await run(context, () => sb.rpc('mk_merchant_block', params: {'p_order': orderId, 'p_note': note}), done: t('pv_blocked'));
        if (ok) onDone?.call();
      },
      icon: const Icon(Icons.block_rounded),
      label: Text(t('pv_block_order')),
    );
  }
}
