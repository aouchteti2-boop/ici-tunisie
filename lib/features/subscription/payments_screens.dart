import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_repo.dart';
import '../pro/price.dart';
import '../requests/requests_common.dart';

// C38 (client) et P23 / P24 (professionnel) : paiements en espèces enregistrés et revenus
class PaymentsScreen extends StatefulWidget {
  final bool asPro;
  const PaymentsScreen({super.key, required this.asPro});
  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  List<DbRow>? _items;
  List<DbRow> _invoices = [];
  List<DbRow> _commerceOrders = [];
  DbRow? _summary;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final uid = supabase.auth.currentUser!.id;
      final data = await supabase
          .from('payments')
          .select('*, bookings(number, requests(categories(name_fr, name_ar)))')
          .eq('kind', 'booking')
          .eq(widget.asPro ? 'payee_id' : 'payer_id', uid)
          .order('paid_at', ascending: false);
      final invoices = await supabase
          .from('commerce_invoices')
          .select('number, customer_name, total, created_at')
          .eq('commerce_id', uid)
          .order('created_at', ascending: false)
          .limit(50);
      // Commandes ENCAISSÉES (l'argent est entré)
      final commerceOrders = await supabase
          .from('commerce_orders')
          .select('number, customer_name, total, completed_at:paid_at')
          .eq('commerce_id', uid)
          .eq('payment_status', 'paid')
          .order('paid_at', ascending: false)
          .limit(50);
      DbRow? summary;
      if (widget.asPro) {
        final r = await supabase.rpc('my_revenue') as List;
        if (r.isNotEmpty) {
          summary = Map<String, dynamic>.from(r.first as Map);
        }
      }
      if (mounted) {
        setState(() {
          _items = List<DbRow>.from(data);
          _invoices = List<DbRow>.from(invoices);
          _commerceOrders = List<DbRow>.from(commerceOrders);
          _summary = summary;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Widget _stat(String label, String value) => Container(
        padding: const EdgeInsets.all(14),
        decoration: cardBox(),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 12)),
          const SizedBox(height: 4),
          Text(value,
              style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                  color: AppColors.dark)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final bar =
        AppBar(title: Text(widget.asPro ? tr('revenue') : tr('my_payments')));
    if (_failed) {
      return Scaffold(
          appBar: bar,
          body: Center(
              child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    }
    final items = _items;
    if (items == null) {
      return Scaffold(
          appBar: bar, body: const Center(child: CircularProgressIndicator()));
    }
    final s = _summary;
    String money(Object? v) => '${fmtNum((v as num?) ?? 0)} ${tr('tnd')}';
    return Scaffold(
      appBar: bar,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          if (s != null) ...[
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.9,
              children: [
                _stat(tr('rev_total'), money(s['total'])),
                _stat(tr('rev_month'), money(s['month_total'])),
                _stat(tr('rev_count'), '${s['paid_count'] ?? 0}'),
                _stat(tr('rev_pending'), money(s['pending_amount'])),
              ],
            ),
            const SizedBox(height: 16),
          ],
          if (items.isEmpty && _invoices.isEmpty && _commerceOrders.isEmpty)
            SizedBox(
                height: 280,
                child: EmptyState(
                    icon: Icons.payments_outlined, message: tr('no_payments'))),
          for (final p in items)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: cardBox(),
              child: ListTile(
                title: Text(
                  p['bookings'] is Map
                      ? '${(p['bookings'] as Map)['number']} · ${nameOf(Map<String, dynamic>.from(((p['bookings'] as Map)['requests'] as Map)['categories'] as Map))}'
                      : (p['reference'] as String),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                    '${fmtDate(p['paid_at'] as String?)} · ${tr('pay_method_${p['method']}')} · ${p['reference']}'),
                trailing: Text(money(p['amount']),
                    style: const TextStyle(
                        color: AppColors.green, fontWeight: FontWeight.w800)),
              ),
            ),
          for (final invoice in _invoices)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: cardBox(),
              child: ListTile(
                title: Text(
                  '${tr('sales_invoices')} · ${invoice['number']}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${fmtDate(invoice['created_at'] as String?)} · ${invoice['customer_name']}',
                ),
                trailing: Text(
                  money(invoice['total']),
                  style: const TextStyle(
                      color: AppColors.green, fontWeight: FontWeight.w800),
                ),
              ),
            ),
          for (final order in _commerceOrders)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              decoration: cardBox(),
              child: ListTile(
                title: Text(
                  '${tr('my_commerce_orders')} · ${order['number']}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${fmtDate(order['completed_at'] as String?)} · ${order['customer_name']}',
                ),
                trailing: Text(
                  money(order['total']),
                  style: const TextStyle(
                      color: AppColors.green, fontWeight: FontWeight.w800),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}


/// Portefeuille du client : ce qu'il a payé, ce qu'il reste à payer, et le détail de chaque dépense.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key});
  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  Map<String, dynamic>? _w;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_wallet');
      if (mounted) {
        setState(() {
          _w = r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  String _money(Object? v) => '${fmtNum((v as num?) ?? 0)} ${tr('tnd')}';

  Widget _stat(String label, Object? value, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 4),
            Text(_money(value),
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: color)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final w = _w;
    return Scaffold(
      appBar: AppBar(title: Text(tr('my_wallet'))),
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : w == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    // Carte principale : total payé
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.primary,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.account_balance_wallet_rounded, color: AppColors.accent),
                          const SizedBox(width: 8),
                          Text(tr('wallet_total_paid'),
                              style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
                        ]),
                        const SizedBox(height: 8),
                        Text(_money(w['total_paid']),
                            style: const TextStyle(
                                color: AppColors.accent, fontSize: 30, fontWeight: FontWeight.w900)),
                      ]),
                    ),
                    const SizedBox(height: 12),
                    Row(children: [
                      _stat(tr('wallet_month'), w['month_paid'], AppColors.text),
                      const SizedBox(width: 10),
                      _stat(tr('wallet_to_pay'), w['to_pay'],
                          ((w['to_pay'] as num?) ?? 0) > 0 ? AppColors.error : AppColors.text),
                    ]),
                    const SizedBox(height: 18),
                    Text(tr('wallet_history'),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                    const SizedBox(height: 8),
                    if (((w['items'] as List?) ?? const []).isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(tr('wallet_empty'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.textSecondary)),
                      ),
                    for (final raw in (w['items'] as List?) ?? const [])
                      Builder(builder: (_) {
                        final it = Map<String, dynamic>.from(raw as Map);
                        final paid = it['status'] == 'paid';
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: paid ? const Color(0xFFDCFCE7) : const Color(0xFFFDE2E2),
                              child: Icon(it['kind'] == 'order' ? Icons.shopping_bag_rounded : Icons.handyman_rounded,
                                  color: paid ? AppColors.green : AppColors.error),
                            ),
                            title: Text('${it['name'] ?? ''}',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(
                                '${it['number'] ?? ''} · ${(it['at'] as String?)?.substring(0, 10) ?? ''} · ${paid ? tr('payment_paid_short') : tr('payment_unpaid_short')}',
                                style: TextStyle(color: paid ? AppColors.textSecondary : AppColors.error)),
                            trailing: Text(_money(it['amount']),
                                style: const TextStyle(fontWeight: FontWeight.w900)),
                          ),
                        );
                      }),
                  ]),
                ),
    );
  }
}
