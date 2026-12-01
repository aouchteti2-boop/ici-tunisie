import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart' show tapFeedback;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../search/pro_profile_screen.dart';

/// Phase 3 — confiance, comparaison de prix, retour en stock.

String _dt(num v) => '${v.toStringAsFixed(3)} ${tr('tnd')}';

// ============================================================ Badges de confiance
/// Badges calculés par le serveur (jamais saisis par le commerçant) : vérifié, très bien noté, fiable,
/// répond vite, actif cette semaine, nouveau / ancien sur Houmti.
class TrustBadges extends StatefulWidget {
  final String proId;
  const TrustBadges({super.key, required this.proId});
  @override
  State<TrustBadges> createState() => _TrustBadgesState();
}

class _TrustBadgesState extends State<TrustBadges> {
  Map<String, dynamic>? _t;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('pro_trust', params: {'p_pro': widget.proId});
      if (r is Map && mounted) setState(() => _t = Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  static const _look = {
    'verified': ('✔️', Color(0xFF6D1F37)),
    'top_rated': ('⭐', Color(0xFFF5A623)),
    'reliable': ('🤝', Color(0xFF3B82F6)),
    'fast': ('⚡', Color(0xFFA8425F)),
    'active': ('🔴', Color(0xFF6D1F37)),
    'new': ('🆕', Color(0xFF8B5CF6)),
    'veteran': ('🏅', Color(0xFFB45309)),
  };

  void _explain() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
          Text(tr('trust_title'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(tr('trust_how'), style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 12),
          for (final e in _look.entries)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Text(e.value.$1, style: const TextStyle(fontSize: 22)),
              title: Text(tr('tb_${e.key}'), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(tr('tb_${e.key}_how')),
            ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _t;
    final badges = (t?['badges'] as List?)?.cast<String>() ?? const <String>[];
    if (badges.isEmpty) return const SizedBox.shrink();
    final done = (t?['done'] as num?)?.toInt() ?? 0;
    final resp = t?['response_minutes'] as num?;
    return InkWell(
      onTap: _explain,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final b in badges)
              if (_look[b] != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: _look[b]!.$2.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: _look[b]!.$2.withValues(alpha: .4)),
                  ),
                  child: Text('${_look[b]!.$1} ${tr('tb_$b')}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.text)),
                ),
          ]),
          if (done > 0 || resp != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                [
                  if (done > 0) '$done ${tr('trust_done')}',
                  if (resp != null) '${tr('trust_resp')} ~${resp.toInt()} min',
                ].join(' · '),
                style: TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ),
        ]),
      ),
    );
  }
}

// ============================================================ Comparaison de prix
/// « Ailleurs dans votre gouvernorat » : le même produit chez d'autres boutiques (les moins chers d'abord).
class ComparePricesBox extends StatefulWidget {
  final String productId;
  final num refPrice;
  const ComparePricesBox({super.key, required this.productId, required this.refPrice});
  @override
  State<ComparePricesBox> createState() => _ComparePricesBoxState();
}

class _ComparePricesBoxState extends State<ComparePricesBox> {
  List<Map<String, dynamic>>? _rows;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('compare_prices', params: {'p_product': widget.productId}) as List;
      if (mounted) setState(() => _rows = r.map((e) => Map<String, dynamic>.from(e as Map)).toList());
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows == null || rows.isEmpty) return const SizedBox.shrink();
    final cheaper = rows.where((r) => ((r['flash_price'] ?? r['price']) as num) < widget.refPrice).length;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('🔎 ${tr('compare_title')}', style: const TextStyle(fontWeight: FontWeight.w900)),
        Text(cheaper == 0 ? tr('compare_best') : '$cheaper ${tr('compare_cheaper')}',
            style: TextStyle(color: cheaper == 0 ? AppColors.green : AppColors.textSecondary, fontSize: 12.5,
                fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final r in rows)
          InkWell(
            onTap: () => Navigator.push(
                context, MaterialPageRoute(builder: (_) => ProProfileScreen(proId: r['commerce_id'] as String))),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${r['business_name']}${r['same_delegation'] == true ? ' · ${tr('compare_near')}' : ''}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('${r['title']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  ]),
                ),
                const SizedBox(width: 8),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text(_dt((r['flash_price'] ?? r['price']) as num),
                      style: TextStyle(
                          fontWeight: FontWeight.w900,
                          color: ((r['flash_price'] ?? r['price']) as num) < widget.refPrice ? AppColors.green : AppColors.text)),
                  if (r['availability'] != 'available')
                    Text(tr('avail_${r['availability']}'), style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                ]),
                const Icon(CupertinoIcons.chevron_forward),
              ]),
            ),
          ),
        Text('⚠️ ${tr('radar_unconfirmed')}', style: TextStyle(color: AppColors.textSecondary, fontSize: 11)),
      ]),
    );
  }
}

/// Ouvre la comparaison dans une fenêtre (depuis la liste des produits d'une boutique).
void openCompareSheet(BuildContext context, String productId, String title, num price) {
  tapFeedback();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          Text('${tr('compare_here')} ${_dt(price)}', style: TextStyle(color: AppColors.textSecondary)),
          _CompareOrEmpty(productId: productId, price: price),
        ]),
      ),
    ),
  );
}

class _CompareOrEmpty extends StatefulWidget {
  final String productId;
  final num price;
  const _CompareOrEmpty({required this.productId, required this.price});
  @override
  State<_CompareOrEmpty> createState() => _CompareOrEmptyState();
}

class _CompareOrEmptyState extends State<_CompareOrEmpty> {
  bool? _has;

  @override
  void initState() {
    super.initState();
    supabase.rpc('compare_prices', params: {'p_product': widget.productId}).then((r) {
      if (mounted) setState(() => _has = (r as List).isNotEmpty);
    }).catchError((_) {
      if (mounted) setState(() => _has = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_has == null) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
    if (_has == false) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(tr('compare_none'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
      );
    }
    return ComparePricesBox(productId: widget.productId, refPrice: widget.price);
  }
}

// ============================================================ Retour en stock
class StockAlertButton extends StatefulWidget {
  final String productId;
  const StockAlertButton({super.key, required this.productId});
  @override
  State<StockAlertButton> createState() => _StockAlertButtonState();
}

class _StockAlertButtonState extends State<StockAlertButton> {
  bool? _on;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase.from('stock_alerts').select('product_id').eq('product_id', widget.productId);
      if (mounted) setState(() => _on = (rows as List).isNotEmpty);
    } catch (_) {
      if (mounted) setState(() => _on = false);
    }
  }

  Future<void> _toggle() async {
    setState(() => _busy = true);
    try {
      final r = await supabase.rpc('toggle_stock_alert', params: {'p_product': widget.productId}) == true;
      if (!mounted) return;
      setState(() => _on = r);
      showMsg(context, tr(r ? 'stock_alert_on' : 'stock_alert_off'));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = _on == true;
    return OutlinedButton.icon(
      onPressed: _on == null || _busy ? null : _toggle,
      icon: Icon(on ? Icons.notifications_active_rounded : Icons.notifications_none_rounded, size: 18),
      label: Text(tr(on ? 'stock_alert_set' : 'stock_alert_ask'), style: const TextStyle(fontSize: 12.5)),
    );
  }
}
