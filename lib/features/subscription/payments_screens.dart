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
      final commerceOrders = await supabase
          .from('commerce_orders')
          .select('number, customer_name, total, completed_at')
          .eq('commerce_id', uid)
          .eq('status', 'completed')
          .order('completed_at', ascending: false)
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
