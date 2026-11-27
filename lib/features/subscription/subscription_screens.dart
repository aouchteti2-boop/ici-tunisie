import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/names.dart';
import '../../core/online_pay.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_repo.dart';
import '../pro/price.dart';
import '../requests/requests_common.dart';

/// Abonnement actuellement valide (début passé, fin à venir), le plus long en premier.
DbRow? activeSubscription(List<DbRow> subs) {
  final now = DateTime.now();
  DbRow? best;
  for (final s in subs) {
    if (s['status'] != 'active') continue;
    final a = DateTime.tryParse((s['starts_at'] as String?) ?? '');
    final b = DateTime.tryParse((s['ends_at'] as String?) ?? '');
    if (a == null || b == null || a.isAfter(now) || !b.isAfter(now)) continue;
    if (best == null || b.isAfter(DateTime.parse(best['ends_at'] as String))) best = s;
  }
  return best;
}

String _displayStatus(DbRow s) {
  if (s['status'] == 'active') {
    final b = DateTime.tryParse((s['ends_at'] as String?) ?? '');
    if (b != null && !b.isAfter(DateTime.now())) return 'expired';
  }
  return s['status'] as String;
}

Color _subColor(String s) {
  switch (s) {
    case 'active':
      return AppColors.green;
    case 'pending_payment':
      return AppColors.warning;
    default:
      return AppColors.textSecondary;
  }
}

/// Bandeau sur l'accueil du professionnel approuvé qui n'a pas d'abonnement actif.
class SubscriptionBanner extends StatefulWidget {
  const SubscriptionBanner({super.key});
  @override
  State<SubscriptionBanner> createState() => _SubscriptionBannerState();
}

class _SubscriptionBannerState extends State<SubscriptionBanner> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final req = await supabase.from('app_settings').select('value').eq('key', 'require_subscription').maybeSingle();
      final required = req == null ? true : req['value'] != false;
      final subs = await supabase.from('subscriptions').select('status, starts_at, ends_at').eq('professional_id', supabase.auth.currentUser!.id);
      if (mounted) setState(() => _show = required && activeSubscription(List<DbRow>.from(subs)) == null);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.warning.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('sub_banner'), style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        AppButton(
          label: tr('subscription'),
          secondary: true,
          onPressed: () async {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => const SubscriptionScreen()));
            _load();
          },
        ),
      ]),
    );
  }
}

// Abonnement : état, formules, paiement en attente, historique et reçus
class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});
  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final String _uid = supabase.auth.currentUser!.id;
  List<DbRow> _plans = [];
  List<DbRow> _subs = [];
  final Map<String, DbRow> _invoices = {};
  String _instructions = '';
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;
  bool _onlineOn = false;

  @override
  void initState() {
    super.initState();
    _load();
    OnlinePay.enabled(refresh: true).then((v) { if (mounted) setState(() => _onlineOn = v); });
  }

  Future<void> _load() async {
    try {
      try {
        await supabase.rpc('subscription_reminder');
      } catch (_) {}
      final plans = await supabase.from('subscription_plans').select().order('sort_order');
      final subs = await supabase.from('subscriptions').select().eq('professional_id', _uid).order('created_at', ascending: false);
      final inv = await supabase.from('invoices').select('*, payments(subscription_id)').eq('professional_id', _uid);
      final st = await supabase.from('app_settings').select('value').eq('key', 'payment_instructions').maybeSingle();
      final map = <String, DbRow>{};
      for (final i in inv) {
        final p = i['payments'];
        if (p is Map && p['subscription_id'] != null) map[p['subscription_id'] as String] = i;
      }
      final v = st?['value'];
      if (!mounted) return;
      setState(() {
        _plans = List<DbRow>.from(plans);
        _subs = List<DbRow>.from(subs);
        _invoices..clear()..addAll(map);
        _instructions = v is Map ? ((v[L10n.i.locale.languageCode] ?? v['fr'] ?? '') as String) : '';
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; });
    }
  }

  String _planName(String? code) {
    for (final p in _plans) {
      if (p['code'] == code) return nameOf(p);
    }
    return code ?? '';
  }

  Future<void> _subscribe(DbRow plan) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('sub_confirm')),
        content: Text('${nameOf(plan)} · ${fmtNum(plan['price'] as num)} ${tr('tnd')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('sub_subscribe'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() => _busy = true);
    try {
      await supabase.rpc('request_subscription', params: {'p_plan': plan['code']});
      if (mounted) showMsg(context, tr('sub_requested'));
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancelPending(String id) async {
    setState(() => _busy = true);
    try {
      await supabase.rpc('cancel_subscription_request', params: {'p_id': id});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = AppBar(title: Text(tr('subscription')));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: () { setState(() { _loading = true; _failed = false; }); _load(); }, child: Text(tr('retry')))));
    if (_loading) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final active = activeSubscription(_subs);
    DbRow? pending;
    for (final s in _subs) {
      if (s['status'] == 'pending_payment') pending = s;
    }
    final daysLeft = active == null ? 0 : DateTime.parse(active['ends_at'] as String).difference(DateTime.now()).inDays;
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: (active != null ? AppColors.green : AppColors.warning).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
            child: active != null
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${tr('sub_active_until')} ${fmtDate(active['ends_at'] as String?)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text('$daysLeft ${tr('sub_days_left')}'),
                  ])
                : Text(tr('sub_inactive'), style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
          if (pending != null) ...[
            sectionTitle(context, tr('sub_pending')),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: cardBox(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${_planName(pending['plan_code'] as String?)} · ${fmtNum(pending['price'] as num)} ${tr('tnd')}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Text(tr('sub_reference'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                SelectableText(pending['number'] as String, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.primary)),
                if (_instructions.isNotEmpty) ...[const SizedBox(height: 10), Text(_instructions)],
                const SizedBox(height: 12),
                if (_onlineOn) ...[
                  AppButton(label: tr('pay_online_now'), icon: Icons.credit_card_rounded, loading: _busy, onPressed: () => OnlinePay.start(context, kind: 'subscription', id: pending!['id'] as String)),
                  const SizedBox(height: 10),
                ] else ...[
                  Text(tr('online_soon'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  const SizedBox(height: 12),
                ],
                AppButton(label: tr('sub_cancel_request'), secondary: true, loading: _busy, onPressed: () => _cancelPending(pending!['id'] as String)),
              ]),
            ),
          ] else ...[
            sectionTitle(context, tr('sub_plans')),
            for (final p in _plans.where((p) => p['is_active'] == true))
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(16),
                decoration: cardBox(),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${nameOf(p)} · ${p['months']} ${tr('sub_months')}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text('${fmtNum(p['price'] as num)} ${tr('tnd')}', style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w800, fontSize: 18)),
                      Text('≈ ${fmtNum(((p['price'] as num) / (p['months'] as num) * 1000).round() / 1000)} ${tr('sub_per_month')}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    ]),
                  ),
                  FilledButton(onPressed: _busy ? null : () => _subscribe(p), child: Text(tr('sub_subscribe'))),
                ]),
              ),
          ],
          if (_subs.isNotEmpty) ...[
            sectionTitle(context, tr('sub_history')),
            for (final s in _subs)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                decoration: cardBox(),
                child: ListTile(
                  title: Text('${s['number']} · ${s['plan_code'] == null ? tr('pay_method_trial') : _planName(s['plan_code'] as String?)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(s['starts_at'] == null ? '${fmtNum(s['price'] as num)} ${tr('tnd')}' : '${fmtDate(s['starts_at'] as String?)} → ${fmtDate(s['ends_at'] as String?)}'),
                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_invoices[s['id']] != null)
                      IconButton(
                        tooltip: tr('receipt'),
                        icon: const Icon(Icons.receipt_long_outlined, color: AppColors.primary),
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReceiptScreen(invoice: _invoices[s['id']]!))),
                      ),
                    StatusBadge(label: tr('sub_status_${_displayStatus(s)}'), color: _subColor(_displayStatus(s))),
                  ]),
                ),
              ),
          ],
        ]),
      ),
    );
  }
}

// Reçu d'abonnement
class ReceiptScreen extends StatelessWidget {
  final DbRow invoice;
  const ReceiptScreen({super.key, required this.invoice});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('receipt'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(20), children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: cardBox(),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('brand'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.dark)),
                const SizedBox(height: 12),
                kv(tr('receipt'), invoice['number'] as String),
                kv('Date', fmtDate(invoice['issued_at'] as String?)),
                kv(tr('professional'), (invoice['customer_name'] as String?) ?? ''),
                kv(tr('description'), invoice['description'] as String),
                kv(tr('total_price'), '${fmtNum(invoice['amount'] as num)} ${tr('tnd')}'),
              ]),
            ),
            const SizedBox(height: 12),
            Text(tr('receipt_note'), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ]),
        ),
      );
}
