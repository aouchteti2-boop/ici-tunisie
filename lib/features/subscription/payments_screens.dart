import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/history.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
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
          .isFilter('order_id', null) // les factures des commandes sont déjà comptées avec la commande
          .order('created_at', ascending: false)
          .limit(100);
      // Commandes ENCAISSÉES (l'argent est entré)
      final commerceOrders = await supabase
          .from('commerce_orders')
          .select('number, customer_name, total, completed_at:paid_at')
          .eq('commerce_id', uid)
          .eq('payment_status', 'paid')
          .order('paid_at', ascending: false)
          .limit(100);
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

  int _period = 0; // 0 = ce mois, 1 = 3 mois, 2 = tout

  @override
  Widget build(BuildContext context) {
    final bar = AppBar(title: Text(widget.asPro ? tr('revenue') : tr('my_payments')));
    if (_failed) {
      return Scaffold(
          appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    }
    final items = _items;
    if (items == null) {
      return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    }
    final s = _summary;
    String money(Object? v) => '${fmtNum((v as num?) ?? 0)} ${tr('tnd')}';
    // Une seule liste : rendez-vous payés, commandes encaissées, factures de caisse
    final entries = <Map<String, dynamic>>[
      for (final p in items)
        {
          'emoji': '🛠️',
          'type': tr('rev_type_booking'),
          'title': p['bookings'] is Map
              ? '${(p['bookings'] as Map)['number']} · ${nameOf(Map<String, dynamic>.from(((p['bookings'] as Map)['requests'] as Map)['categories'] as Map))}'
              : '${p['reference'] ?? ''}',
          'sub': tr('pay_method_${p['method']}'),
          'date': DateTime.tryParse('${p['paid_at']}')?.toLocal(),
          'amount': p['amount'],
        },
      for (final o in _commerceOrders)
        {
          'emoji': '🛒',
          'type': tr('rev_type_order'),
          'title': '${o['number']}',
          'sub': '${o['customer_name'] ?? ''}',
          'date': DateTime.tryParse('${o['completed_at']}')?.toLocal(),
          'amount': o['total'],
        },
      for (final i in _invoices)
        {
          'emoji': '🧾',
          'type': tr('rev_type_invoice'),
          'title': '${i['number']}',
          'sub': '${i['customer_name'] ?? ''}',
          'date': DateTime.tryParse('${i['created_at']}')?.toLocal(),
          'amount': i['total'],
        },
    ]..sort((a, b) => (b['date'] as DateTime? ?? DateTime(2000)).compareTo(a['date'] as DateTime? ?? DateTime(2000)));
    final now = DateTime.now();
    final from = switch (_period) {
      0 => DateTime(now.year, now.month),
      1 => DateTime(now.year, now.month - 2),
      _ => DateTime(2000),
    };
    final shown = entries.where((e) => (e['date'] as DateTime? ?? DateTime(2000)).isAfter(from)).toList();
    final shownTotal = shown.fold<num>(0, (t, e) => t + ((e['amount'] as num?) ?? 0));
    const months = ['janv.', 'févr.', 'mars', 'avr.', 'mai', 'juin', 'juil.', 'août', 'sept.', 'oct.', 'nov.', 'déc.'];
    String monthOf(DateTime? d) => d == null ? '' : '${months[d.month - 1]} ${d.year}';
    return Scaffold(
      appBar: bar,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: (const EdgeInsets.fromLTRB(16, 8, 16, 28)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
          if (s != null) ...[
            // Le chiffre important en grand
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(22)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('rev_month'), style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(money(s['month_total']),
                      style: const TextStyle(color: AppColors.onAccent, fontSize: 32, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(height: 4),
                Text('${tr('rev_total')} : ${money(s['total'])}',
                    style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w600)),
              ]),
            ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cardBox(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('✔️ ${tr('rev_count')}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text('${s['paid_count'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
                  ]),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: cardBox(),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('⏳ ${tr('rev_pending')}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(money(s['pending_amount']),
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: AppColors.warning)),
                    ),
                  ]),
                ),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('rev_pending_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
            const SizedBox(height: 16),
          ],
          // Historique
          Row(children: [
            Expanded(child: Text(tr('rev_history'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
            Text(money(shownTotal), style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.green)),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, children: [
            for (final (i, l) in [(0, tr('period_month')), (1, tr('period_3months')), (2, tr('period_all'))])
              ChoiceChip(label: Text(l), selected: _period == i, onSelected: (_) => setState(() => _period = i)),
          ]),
          const SizedBox(height: 10),
          if (shown.isEmpty)
            SizedBox(height: 220, child: EmptyState(icon: Icons.payments_outlined, message: tr('no_payments')))
          else
            for (var k = 0; k < shown.length; k++) ...[
              if (k == 0 || monthOf(shown[k]['date'] as DateTime?) != monthOf(shown[k - 1]['date'] as DateTime?))
                Padding(
                  padding: EdgeInsets.only(top: k == 0 ? 0 : 12, bottom: 6),
                  child: Text(monthOf(shown[k]['date'] as DateTime?).toUpperCase(),
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12, color: AppColors.textSecondary)),
                ),
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: cardBox(),
                child: Row(children: [
                  Container(
                    width: 42,
                    height: 42,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(12)),
                    child: Text(shown[k]['emoji'] as String, style: const TextStyle(fontSize: 20)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${shown[k]['type']} · ${shown[k]['title']}',
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text(
                          [
                            if ((shown[k]['sub'] as String).isNotEmpty) shown[k]['sub'],
                            if (shown[k]['date'] != null) fmtDate((shown[k]['date'] as DateTime).toIso8601String()),
                          ].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                    ]),
                  ),
                  Text('+${money(shown[k]['amount'])}',
                      style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w900)),
                ]),
              ),
            ],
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
  Map<String, dynamic>? _budget;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_wallet');
      Map<String, dynamic>? b;
      try {
        final rb = await supabase.rpc('my_budget');
        b = rb is Map ? Map<String, dynamic>.from(rb) : null;
      } catch (_) {}
      if (mounted) {
        setState(() {
          _w = r is Map ? Map<String, dynamic>.from(r) : <String, dynamic>{};
          _budget = b;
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
            color: AppColors.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 4),
            Text(_money(value),
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: color)),
          ]),
        ),
      );

  // ---------- Mon budget ----------
  Future<void> _editBudget() async {
    final amount = TextEditingController(
        text: _budget?['has_budget'] == true ? fmtNum(_budget!['amount'] as num) : '');
    var period = (_budget?['period'] as String?) ?? 'month';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(tr('budget_set'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(tr('budget_set_hint'), style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 14),
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: tr('budget_amount'), suffixText: tr('tnd')),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, children: [
              for (final p in const ['week', 'month', 'total'])
                ChoiceChip(label: Text(tr('budget_p_$p')), selected: period == p, onSelected: (_) => set(() => period = p)),
            ]),
            const SizedBox(height: 16),
            AppButton(label: tr('save'), onPressed: () => Navigator.pop(ctx, true)),
          ]),
        ),
      ),
    );
    if (ok != true) return;
    final v = double.tryParse(amount.text.trim().replaceAll(',', '.'));
    if (v == null || v <= 0) {
      if (mounted) showMsg(context, tr('budget_invalid'), error: true);
      return;
    }
    try {
      await supabase.from('client_budgets').upsert({
        'user_id': supabase.auth.currentUser!.id,
        'amount': v,
        'period': period,
        'starts_on': DateTime.now().toIso8601String().substring(0, 10),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
      await _load();
      if (mounted) showMsg(context, tr('budget_saved'));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  Future<void> _removeBudget() async {
    try {
      await supabase.from('client_budgets').delete().eq('user_id', supabase.auth.currentUser!.id);
      await _load();
    } catch (_) {}
  }

  Future<void> _addExpense() async {
    final label = TextEditingController();
    final amount = TextEditingController();
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(ctx).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('budget_add_expense'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(tr('budget_add_expense_hint'), style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 14),
          TextField(controller: label, maxLength: 80, decoration: InputDecoration(labelText: tr('budget_expense_label'))),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(labelText: tr('budget_amount'), suffixText: tr('tnd')),
          ),
          const SizedBox(height: 16),
          AppButton(label: tr('save'), onPressed: () => Navigator.pop(ctx, true)),
        ]),
      ),
    );
    if (ok != true) return;
    final v = double.tryParse(amount.text.trim().replaceAll(',', '.'));
    if (v == null || v <= 0 || label.text.trim().isEmpty) {
      if (mounted) showMsg(context, tr('budget_invalid'), error: true);
      return;
    }
    try {
      await supabase.from('client_expenses').insert({
        'user_id': supabase.auth.currentUser!.id,
        'label': label.text.trim(),
        'amount': v,
      });
      await _load();
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  Future<void> _deleteExpense(String id) async {
    try {
      await supabase.from('client_expenses').delete().eq('id', id);
      await _load();
    } catch (_) {}
  }

  Widget _budgetCard() {
    final b = _budget;
    if (b == null) return const SizedBox.shrink();
    if (b['has_budget'] != true) {
      // Pas encore de budget : bouton clair pour le fixer
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(22)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(CupertinoIcons.money_dollar_circle, color: AppColors.onAccent, size: 28),
            const SizedBox(width: 10),
            Expanded(
                child: Text(tr('budget_title'),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.onAccent))),
          ]),
          const SizedBox(height: 6),
          Text(tr('budget_intro'), style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.ink, foregroundColor: Colors.white),
              onPressed: _editBudget,
              icon: const Icon(CupertinoIcons.add),
              label: Text(tr('budget_set')),
            ),
          ),
        ]),
      );
    }
    final amount = (b['amount'] as num?) ?? 0;
    final spent = (b['spent'] as num?) ?? 0;
    final left = (b['left'] as num?) ?? 0;
    final ratio = amount <= 0 ? 0.0 : (spent / amount).clamp(0.0, 1.0).toDouble();
    final color = ratio >= 1 ? AppColors.error : (ratio >= 0.8 ? AppColors.warning : AppColors.green);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color, width: 1.6),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(CupertinoIcons.money_dollar_circle, color: color, size: 26),
          const SizedBox(width: 8),
          Expanded(
            child: Text('${tr('budget_title')} · ${tr('budget_p_${b['period']}')}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => v == 'edit' ? _editBudget() : _removeBudget(),
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text(tr('edit'))),
              PopupMenuItem(value: 'delete', child: Text(tr('budget_remove'))),
            ],
          ),
        ]),
        const SizedBox(height: 8),
        Text(left >= 0 ? '${tr('budget_left')} ${_money(left)}' : '${tr('budget_over')} ${_money(-left)}',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: color)),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(value: ratio, minHeight: 12, color: color, backgroundColor: AppColors.surface),
        ),
        const SizedBox(height: 8),
        Text('${tr('budget_spent')} ${_money(spent)} / ${_money(amount)}',
            style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _addExpense,
          icon: const Icon(CupertinoIcons.add),
          label: Text(tr('budget_add_expense')),
        ),
        // Dépenses de la période (Houmti + ajoutées à la main)
        for (final raw in ((b['items'] as List?) ?? const []).take(30))
          Builder(builder: (_) {
            final e = Map<String, dynamic>.from(raw as Map);
            final manual = e['source'] == 'manual';
            return ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: Icon(manual ? Icons.edit_note_rounded : Icons.storefront_rounded, color: AppColors.textSecondary),
              title: Text('${e['label'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: Text('${e['day'] ?? ''} · ${manual ? tr('budget_manual') : 'Houmti'}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(_money(e['amount']), style: const TextStyle(fontWeight: FontWeight.w800)),
                if (manual) HistoryDeleteButton(onPressed: () => _deleteExpense(e['id'] as String)),
              ]),
            );
          }),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = _w;
    final items = (w?['items'] as List?) ?? const [];
    final anyDone = items.any((raw) => (raw as Map)['status'] == 'paid');
    return Scaffold(
      appBar: AppBar(title: Text(tr('my_wallet'))),
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : w == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: (const EdgeInsets.all(16)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
                    // 1) Mon budget (capital) : montant fixé, dépensé, reste
                    _budgetCard(),
                    const SizedBox(height: 12),
                    // 2) Total payé via Houmti
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppColors.ink,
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
                    Row(children: [
                      Expanded(
                        child: Text(tr('wallet_history'),
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                      ),
                      if (anyDone)
                        TextButton.icon(
                          onPressed: () async {
                            if (await ClientHistory.clear(context, 'wallet')) _load();
                          },
                          style: TextButton.styleFrom(foregroundColor: AppColors.error),
                          icon: const Icon(CupertinoIcons.trash, size: 20),
                          label: Text(tr('hist_clear')),
                        ),
                    ]),
                    const SizedBox(height: 8),
                    if (items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(tr('wallet_empty'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary)),
                      ),
                    for (final raw in items)
                      Builder(builder: (_) {
                        final it = Map<String, dynamic>.from(raw as Map);
                        final paid = it['status'] == 'paid';
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: (paid ? AppColors.green : AppColors.error).withValues(alpha: 0.15),
                              child: Icon(it['kind'] == 'order' ? Icons.shopping_bag_rounded : Icons.handyman_rounded,
                                  color: paid ? AppColors.green : AppColors.error),
                            ),
                            title: Text('${it['name'] ?? ''}',
                                maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text(
                                '${it['number'] ?? ''} · ${(it['at'] as String?)?.substring(0, 10) ?? ''} · ${paid ? tr('payment_paid_short') : tr('payment_unpaid_short')}',
                                style: TextStyle(color: paid ? AppColors.textSecondary : AppColors.error)),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              Text(_money(it['amount']), style: const TextStyle(fontWeight: FontWeight.w900)),
                              if (paid)
                                HistoryDeleteButton(onPressed: () async {
                                  if (await ClientHistory.hide(context, 'wallet', it['id'] as String)) _load();
                                }),
                            ]),
                          ),
                        );
                      }),
                  ]),
                ),
    );
  }
}
