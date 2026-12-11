import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import '../../core/acting_shop.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart' show tapFeedback;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../requests/requests_common.dart' show rpcErrMsg;
import '../search/pro_profile_screen.dart';
import '../../core/glass.dart';

/// Récompenses des boutiques : chaque boutique a ses points ; le client les échange contre un code
/// (valable 30 jours) qu'il montre en boutique ; le commerçant saisit le code.

String _d(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

Map<String, dynamic> _m(dynamic e) => Map<String, dynamic>.from(e as Map);

// ============================================================ Côté client : sur la fiche de la boutique
class ShopRewardsSection extends StatefulWidget {
  final String commerceId;
  const ShopRewardsSection({super.key, required this.commerceId});
  @override
  State<ShopRewardsSection> createState() => _ShopRewardsSectionState();
}

class _ShopRewardsSectionState extends State<ShopRewardsSection> {
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('shop_rewards', params: {'p_commerce': widget.commerceId}) as List;
      if (mounted) setState(() => _rows = r.map(_m).where((x) => x['is_active'] == true).toList());
    } catch (_) {}
  }

  Future<void> _redeem(Map<String, dynamic> r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('🎁 ${r['title']}'),
        content: Text('${tr('rw_confirm')} ${r['points_cost']} ${tr('points_word')} ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('rw_get'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final res = _m(await supabase.rpc('redeem_reward', params: {'p_reward': r['id']}));
      if (!mounted) return;
      await showCodeDialog(context, '${res['code']}', '${res['title']}');
      _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
    final mine = (_rows.first['my_points'] as num?)?.toInt() ?? 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(18)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('🎁 ${tr('rw_title')}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const Spacer(),
          Text('$mine ${tr('points_word')}', style: const TextStyle(fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 8),
        for (final r in _rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(children: [
              Expanded(
                child: Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              FilledButton.tonal(
                onPressed: mine >= ((r['points_cost'] as num?) ?? 0) ? () => _redeem(r) : null,
                child: Text('${r['points_cost']} pts'),
              ),
            ]),
          ),
        Text(tr('rw_how'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
      ]),
    );
  }
}

/// Le code à montrer en boutique, en grand.
Future<void> showCodeDialog(BuildContext context, String code, String title) => showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title, textAlign: TextAlign.center),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('rw_show_code'), textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
            decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(16)),
            child: SelectableText(code,
                style: const TextStyle(
                    fontSize: 36, fontWeight: FontWeight.w900, letterSpacing: 6, color: AppColors.onAccent)),
          ),
          const SizedBox(height: 8),
          Text(tr('rw_valid_30'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ]),
        actions: [
          TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: code));
                showMsg(ctx, tr('share_copied'));
              },
              child: Text(tr('share_copy'))),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('ok'))),
        ],
      ),
    );

// ============================================================ Côté client : mes codes
class MyRedemptionsScreen extends StatefulWidget {
  const MyRedemptionsScreen({super.key});
  @override
  State<MyRedemptionsScreen> createState() => _MyRedemptionsScreenState();
}

class _MyRedemptionsScreenState extends State<MyRedemptionsScreen> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_redemptions') as List;
      if (mounted) setState(() => _rows = r.map(_m).toList());
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
  }

  Future<void> _cancel(Map<String, dynamic> x) async {
    try {
      await supabase.rpc('cancel_redemption', params: {'p_id': x['id']});
      if (mounted) showMsg(context, tr('rw_cancelled'));
      _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      appBar: GlassAppBar(title: Text(tr('rw_my_codes'))),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : rows.isEmpty
              ? EmptyState(icon: Icons.card_giftcard_outlined, message: tr('rw_no_codes'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    for (final x in rows)
                      Card(
                        child: ListTile(
                          leading: Text(x['status'] == 'pending' ? '🎟️' : (x['status'] == 'used' ? '✔️' : '⌛'),
                              style: const TextStyle(fontSize: 26)),
                          title: Text('${x['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text([
                            '${x['business_name']}',
                            tr('rws_${x['status']}'),
                            if (x['status'] == 'pending') '${tr('rw_until')} ${_d(x['expires_at'] as String?)}',
                          ].join(' · ')),
                          trailing: x['status'] == 'pending'
                              ? PopupMenuButton<String>(
                                  onSelected: (v) => v == 'cancel' ? _cancel(x) : null,
                                  itemBuilder: (_) => [PopupMenuItem(value: 'cancel', child: Text(tr('rw_cancel')))],
                                )
                              : null,
                          onTap: x['status'] == 'pending'
                              ? () => showCodeDialog(context, '${x['code']}', '${x['title']}')
                              : () => Navigator.push(context,
                                  LenaRoute(builder: (_) => ProProfileScreen(proId: x['commerce_id'] as String))),
                        ),
                      ),
                  ]),
                ),
    );
  }
}

// ============================================================ Côté commerçant
class MerchantRewardsScreen extends StatefulWidget {
  const MerchantRewardsScreen({super.key});
  @override
  State<MerchantRewardsScreen> createState() => _MerchantRewardsScreenState();
}

class _MerchantRewardsScreenState extends State<MerchantRewardsScreen> {
  List<Map<String, dynamic>> _rewards = const [];
  List<Map<String, dynamic>> _used = const [];
  bool _loading = true;
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final uid = myUid;
      final r = await supabase.rpc('shop_rewards', params: {'p_commerce': uid}) as List;
      final u = await supabase.rpc('shop_redemptions') as List;
      if (mounted) {
        setState(() {
          _rewards = r.map(_m).toList();
          _used = u.map(_m).toList();
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([Map<String, dynamic>? r]) async {
    final title = TextEditingController(text: r?['title'] as String?);
    final pts = TextEditingController(text: r == null ? '' : '${r['points_cost']}');
    var active = r?['is_active'] != false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr(r == null ? 'rw_new' : 'rw_edit')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: title, maxLength: 80, decoration: InputDecoration(labelText: tr('rw_name'), hintText: tr('rw_name_hint'))),
            TextField(
                controller: pts,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: tr('rw_points'), helperText: tr('loyalty_conversion'))),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: active,
                onChanged: (v) => set(() => active = v),
                title: Text(tr('rw_active'))),
          ]),
          actions: [
            if (r != null)
              TextButton(
                  onPressed: () async {
                    try {
                      await supabase.rpc('delete_commerce_reward', params: {'p_id': r['id']});
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      if (ctx.mounted) showMsg(ctx, rpcErrMsg(e), error: true);
                    }
                  },
                  child: Text(tr('delete'), style: const TextStyle(color: AppColors.error))),
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(
              onPressed: () async {
                try {
                  await supabase.rpc('save_commerce_reward', params: {
                    'p_id': r?['id'],
                    'p_title': title.text.trim(),
                    'p_points': int.tryParse(pts.text.trim()),
                    'p_active': active,
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (ctx.mounted) showMsg(ctx, rpcErrMsg(e), error: true);
                }
              },
              child: Text(tr('save')),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    pts.dispose();
    if (ok == true) _load();
  }

  Future<void> _useCode() async {
    final c = _code.text.trim();
    if (c.isEmpty) return;
    tapFeedback();
    try {
      final r = _m(await supabase.rpc('use_reward_code', params: {'p_code': c}));
      if (!mounted) return;
      _code.clear();
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('✔️'),
          content: Text('${tr('rw_code_ok')} « ${r['title']} »'),
          actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('ok')))],
        ),
      );
      _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('rw_merchant_title'))),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _edit(),
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('rw_new')),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(18)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr('rw_enter_code'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _code,
                            textCapitalization: TextCapitalization.characters,
                            maxLength: 6,
                            decoration: const InputDecoration(hintText: 'A1B2C3', counterText: ''),
                            onSubmitted: (_) => _useCode(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(onPressed: _useCode, child: Text(tr('confirm'))),
                      ]),
                    ]),
                  ),
                  const SizedBox(height: 16),
                  Text(tr('rw_my_rewards'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                  Text(tr('rw_merchant_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  const SizedBox(height: 8),
                  if (_rewards.isEmpty) Text(tr('rw_none'), style: TextStyle(color: AppColors.textSecondary)),
                  for (final r in _rewards)
                    Card(
                      child: ListTile(
                        leading: const Text('🎁', style: TextStyle(fontSize: 24)),
                        title: Text('${r['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                        subtitle: Text('${r['points_cost']} ${tr('points_word')}${r['is_active'] == true ? '' : ' · ${tr('inactive')}'}'),
                        trailing: const Icon(Icons.edit_rounded),
                        onTap: () => _edit(r),
                      ),
                    ),
                  const SizedBox(height: 16),
                  Text(tr('rw_history'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  if (_used.isEmpty) Text(tr('rw_no_codes'), style: TextStyle(color: AppColors.textSecondary)),
                  for (final x in _used)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Text(x['status'] == 'used' ? '✔️' : '🎟️', style: const TextStyle(fontSize: 22)),
                      title: Text('${x['title']} · ${x['client_name']}'),
                      subtitle: Text('${tr('rws_${x['status']}')} · ${_d((x['used_at'] ?? x['created_at']) as String?)}'),
                      trailing: Text('${x['code']}', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 2)),
                    ),
                ]),
              ),
      );
}
