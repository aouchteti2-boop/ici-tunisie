// Phase 1 — protection : dossier client par téléphone, refus, blocage, contrat d'achat.
// Phase 2 — colis retournés : offres flash, commandes avec confirmation du vendeur et du transporteur.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/config.dart';
import '../../core/contact.dart';
import '../../core/l10n.dart';
import '../../core/lena_route.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../guest/visitor.dart' show ensureGuestSession, GuestPrefs;
import '../pro/pro_errors.dart';
import '../pro/pro_extras.dart' show pickAndUploadProPhoto, publicPhotoUrl;

const _blue = Color(0xFF1565D8);
const _orange = Color(0xFFF2551D);
const _ink = Color(0xFF0B1F3A);
const _green = Color(0xFF16A34A);
const _red = Color(0xFFDC2626);

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> _list(Object? v) => v is List ? [for (final x in v) _map(x)] : const [];
String _dt(Object? v) {
  if (v is! num) return '—';
  final d = v.toDouble();
  return '${d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(3)} ${tr('tnd')}';
}

String _when(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

String _left(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  final m = d.difference(DateTime.now()).inMinutes;
  if (m <= 0) return tr('rf_ended');
  if (m < 60) return '$m min';
  final h = m ~/ 60;
  return h < 48 ? '$h h ${m % 60} min' : '${h ~/ 24} ${tr('rf_days')}';
}

Widget _pill(String text, Color fg, Color bg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
      child: Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 11.5)),
    );

Widget _box({required List<Widget> children, Color? color, Color? border, EdgeInsets? pad}) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: pad ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color ?? AppColors.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: border ?? AppColors.border),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );

Widget _h(String text, IconData icon, {Color color = _blue}) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
      ]),
    );

/// Réglages : les deux phases s'allument séparément (test = visible pour essayer, enabled = pour tout le monde)
class ProtectionFeature {
  static Future<bool> protection() async {
    try {
      final s = _map(await supabase.rpc('protection_settings'));
      return s['visible'] == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> returns() async {
    try {
      final s = _map(await supabase.rpc('return_offers_settings'));
      return s['visible'] == true;
    } catch (_) {
      return false;
    }
  }
}

// ============================ PHASE 1 ============================

/// Commerçant : la fiabilité du client (toute la plateforme), sous ses coordonnées dans la commande
class ClientReliabilityCard extends StatefulWidget {
  final String phone;
  const ClientReliabilityCard({super.key, required this.phone});
  @override
  State<ClientReliabilityCard> createState() => _ClientReliabilityCardState();
}

class _ClientReliabilityCardState extends State<ClientReliabilityCard> {
  Map<String, dynamic>? _r;

  @override
  void initState() {
    super.initState();
    supabase.rpc('client_record', params: {'p_phone': widget.phone}).then((v) {
      if (v is Map && mounted) setState(() => _r = Map<String, dynamic>.from(v));
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final r = _r;
    if (r == null) return const SizedBox.shrink();
    final refused = (r['refused'] as num?)?.toInt() ?? 0;
    final limit = (r['limit'] as num?)?.toInt() ?? 3;
    final blocked = r['blocked'] == true;
    final (Color fg, Color bg, String label, IconData icon) = blocked
        ? (_red, const Color(0xFFFEE2E2), tr('rf_blocked'), Icons.block_rounded)
        : refused > 0
            ? (const Color(0xFFC2410C), const Color(0xFFFEEDE6), tr('rf_watch'), Icons.warning_amber_rounded)
            : (_green, const Color(0xFFDCFCE7), tr('rf_reliable'), Icons.verified_user_rounded);
    Widget stat(String n, String l) => Expanded(
          child: Column(children: [
            Text(n, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            Text(l, textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
          ]),
        );
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: bg.withValues(alpha: .55), borderRadius: BorderRadius.circular(16), border: Border.all(color: fg.withValues(alpha: .3))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, color: fg, size: 20),
          const SizedBox(width: 6),
          Expanded(child: Text('${tr('rf_client_file')} · $label', style: TextStyle(color: fg, fontWeight: FontWeight.w900))),
          TextButton(onPressed: () => showClientHistory(context, r), child: Text(tr('rf_history'))),
        ]),
        Row(children: [
          stat('${r['requests'] ?? 0}', tr('rf_s_orders')),
          stat('${r['delivered'] ?? 0}', tr('rf_s_delivered')),
          stat('$refused/$limit', tr('rf_s_refused')),
          stat('${r['merchants'] ?? 0}', tr('rf_s_shops')),
        ]),
      ]),
    );
  }
}

/// Historique d'un client (commerçant : ses commandes à lui ; admin : tout)
void showClientHistory(BuildContext context, Map<String, dynamic> r) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: .7,
      builder: (_, c) => ListView(controller: c, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
        Text('${r['name'] ?? tr('rf_client')} · ••••${'${r['phone8'] ?? ''}'.padLeft(4).substring('${r['phone8'] ?? ''}'.padLeft(4).length - 4)}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        const SizedBox(height: 12),
        if (_list(r['refusals']).isNotEmpty) ...[
          Text(tr('rf_refusals'), style: const TextStyle(fontWeight: FontWeight.w800)),
          for (final x in _list(r['refusals']))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(x['qualifying'] == true ? Icons.cancel_rounded : Icons.remove_circle_outline_rounded,
                  color: x['qualifying'] == true ? _red : AppColors.textSecondary),
              title: Text(tr(x['kind'] == 'not_collected' ? 'rf_k_not_collected' : 'rf_k_refused')),
              subtitle: Text([_when(x['at']), if ('${x['reason'] ?? ''}'.isNotEmpty) '${x['reason']}', if (x['qualifying'] != true) tr('rf_not_counted')].join(' · ')),
            ),
          const Divider(),
        ],
        Text(tr('rf_orders'), style: const TextStyle(fontWeight: FontWeight.w800)),
        for (final o in _list(r['orders']))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${o['number'] ?? ''} · ${o['shop'] ?? ''}'),
            subtitle: Text(_when(o['at'])),
            trailing: Text('${o['status']}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
          ),
      ]),
    ),
  );
}

/// Commerçant / livreur : « le client a refusé » ou « jamais récupérée »
Future<bool> askOrderRefused(BuildContext context, Map<String, dynamic> order) async {
  final delivery = order['fulfillment'] == 'delivery';
  final reasons = delivery
      ? [tr('rf_r_absent'), tr('rf_r_refused_door'), tr('rf_r_no_answer'), tr('rf_r_wrong_address')]
      : [tr('rf_r_never_came'), tr('rf_r_no_answer')];
  String? reason;
  final note = TextEditingController();
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (s) => StatefulBuilder(
      builder: (s, set) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(s).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr(delivery ? 'rf_refuse_title' : 'rf_nc_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
          const SizedBox(height: 6),
          Text(tr('rf_refuse_sub'), style: TextStyle(color: AppColors.textSecondary)),
          const SizedBox(height: 14),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final r in reasons) ChoiceChip(label: Text(r), selected: reason == r, onSelected: (_) => set(() => reason = r)),
          ]),
          const SizedBox(height: 10),
          TextField(controller: note, maxLength: 200, decoration: InputDecoration(labelText: tr('rf_note_opt'), counterText: '')),
          const SizedBox(height: 10),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _red, minimumSize: const Size.fromHeight(52)),
            onPressed: reason == null ? null : () => Navigator.pop(s, true),
            child: Text(tr('rf_confirm_refused')),
          ),
        ]),
      ),
    ),
  );
  if (ok != true || !context.mounted) return false;
  try {
    final r = _map(await supabase.rpc('commerce_order_refused', params: {
      'p_order': order['id'],
      'p_kind': delivery ? 'refused' : 'not_collected',
      'p_reason': [reason, note.text.trim()].where((x) => (x ?? '').isNotEmpty).join(' — '),
    }));
    if (context.mounted) showMsg(context, tr(r['blocked'] == true ? 'rf_done_blocked' : 'rf_done'));
    return true;
  } catch (e) {
    if (context.mounted) showMsg(context, proErrMsg(e), error: true);
    return false;
  }
}

/// Client : avertissement (refus comptés) ou blocage, en haut de « Commandes » et avant de commander
class ProtectionBanner extends StatefulWidget {
  const ProtectionBanner({super.key});
  @override
  State<ProtectionBanner> createState() => _ProtectionBannerState();
}

class _ProtectionBannerState extends State<ProtectionBanner> {
  Map<String, dynamic>? _p;
  @override
  void initState() {
    super.initState();
    if (supabase.auth.currentSession == null) return;
    supabase.rpc('my_protection').then((v) {
      if (v is Map && mounted) setState(() => _p = Map<String, dynamic>.from(v));
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null || p['visible'] != true) return const SizedBox.shrink();
    final refused = (p['refused'] as num?)?.toInt() ?? 0;
    final limit = (p['limit'] as num?)?.toInt() ?? 3;
    if (p['blocked'] != true && refused == 0) return const SizedBox.shrink();
    final blocked = p['blocked'] == true;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: blocked ? const Color(0xFFFEE2E2) : const Color(0xFFFEEDE6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(blocked ? Icons.block_rounded : Icons.warning_amber_rounded, color: blocked ? _red : const Color(0xFFC2410C)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(blocked ? tr('rf_you_blocked') : tr('rf_you_warn').replaceAll('{n}', '$refused').replaceAll('{m}', '$limit'),
                style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text(tr(blocked ? 'rf_you_blocked_sub' : 'rf_you_warn_sub'), style: const TextStyle(fontSize: 13)),
          ]),
        ),
      ]),
    );
  }
}

/// Contrat d'achat numérique : visible par le client et par le commerçant
class AgreementScreen extends StatefulWidget {
  final String kind; // commerce | return_offer
  final String orderId;
  const AgreementScreen({super.key, required this.kind, required this.orderId});
  @override
  State<AgreementScreen> createState() => _AgreementScreenState();
}

class _AgreementScreenState extends State<AgreementScreen> {
  Map<String, dynamic>? _a;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    supabase.rpc('order_agreement', params: {'p_kind': widget.kind, 'p_order': widget.orderId}).then((v) {
      if (mounted) setState(() {
        _a = v is Map ? Map<String, dynamic>.from(v) : null;
        _loading = false;
      });
    }).catchError((_) {
      if (mounted) setState(() => _loading = false);
    });
  }

  String _asText(Map<String, dynamic> a) {
    final s = _map(a['snapshot']);
    final c = _map(s['customer']), m = _map(s['merchant']), t = _map(s['terms']);
    final b = StringBuffer()
      ..writeln('${tr('ag_title')} ${a['number']}')
      ..writeln('${tr('ag_order')} : ${s['order_number'] ?? ''}')
      ..writeln('${tr('ag_client')} : ${c['name'] ?? ''} — ${c['phone'] ?? ''} — ${c['address'] ?? ''}')
      ..writeln('${tr('ag_merchant')} : ${m['name'] ?? ''} — ${m['phone'] ?? ''}');
    for (final i in _list(s['items'])) {
      b.writeln('• ${i['quantity']} × ${i['name']}${'${i['options'] ?? ''}'.isEmpty ? '' : ' (${i['options']})'} : ${_dt(i['total'])}');
    }
    b
      ..writeln('${tr('ag_delivery_fee')} : ${s['delivery_fee'] == null ? tr('ag_to_agree') : _dt(s['delivery_fee'])}')
      ..writeln('${tr('ag_total')} : ${_dt(s['total'])}')
      ..writeln('${tr('ag_t_delivery')} : ${t['delivery'] ?? ''}')
      ..writeln('${tr('ag_t_returns')} : ${t['returns'] ?? ''}')
      ..writeln('${tr('ag_t_warranty')} : ${t['warranty'] ?? ''}')
      ..writeln('${tr('ag_client_ok')} : ${_when(a['client_confirmed_at'])}')
      ..writeln('${tr('ag_merchant_ok')} : ${a['merchant_confirmed_at'] == null ? tr('ag_waiting') : _when(a['merchant_confirmed_at'])}');
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    return Scaffold(
      appBar: AppBar(title: Text(tr('ag_title')), actions: [
        if (a != null)
          IconButton(
            tooltip: tr('ag_copy'),
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _asText(a)));
              showMsg(context, tr('ag_copied'));
            },
            icon: const Icon(Icons.copy_rounded),
          ),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : a == null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(tr('ag_none'), textAlign: TextAlign.center)))
              : _body(a),
    );
  }

  Widget _body(Map<String, dynamic> a) {
    final s = _map(a['snapshot']);
    final c = _map(s['customer']), m = _map(s['merchant']), t = _map(s['terms']);
    Widget row(String k, String v, {bool bold = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(k, style: TextStyle(color: AppColors.textSecondary))),
            const SizedBox(width: 10),
            Flexible(child: Text(v, textAlign: TextAlign.end, style: TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w600))),
          ]),
        );
    Widget sign(String who, Object? at) => Row(children: [
          Icon(at == null ? Icons.hourglass_top_rounded : Icons.check_circle_rounded, color: at == null ? const Color(0xFFC2410C) : _green),
          const SizedBox(width: 8),
          Expanded(child: Text(who, style: const TextStyle(fontWeight: FontWeight.w800))),
          Text(at == null ? tr('ag_waiting') : _when(at), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        ]);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 28), children: [
      Container(
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: _ink, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          const Icon(Icons.verified_rounded, color: Colors.white, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${tr('ag_title')} ${a['number']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
              Text('${tr('ag_order')} ${s['order_number'] ?? ''} · ${_when(a['created_at'])}',
                  style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 12.5)),
              if (s['rebuilt'] == true) Text(tr('ag_rebuilt'), style: const TextStyle(color: Color(0xFFFFB27A), fontSize: 12)),
            ]),
          ),
        ]),
      ),
      _box(children: [
        _h(tr('ag_parties'), Icons.handshake_rounded),
        Text(tr('ag_client'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        Text('${c['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
        Text([c['phone'], c['address']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · ')),
        const Divider(height: 20),
        Text(tr('ag_merchant'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        Text('${m['name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
        Text([m['phone'], m['address']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · ')),
      ]),
      _box(children: [
        _h(tr('ag_products'), Icons.shopping_bag_rounded),
        for (final i in _list(s['items']))
          row('${i['quantity']} × ${i['name']}${'${i['options'] ?? ''}'.isEmpty ? '' : '\n${i['options']}'}', _dt(i['total'])),
        const Divider(height: 18),
        row(tr('ag_subtotal'), _dt(s['subtotal'])),
        if ((s['discount'] as num? ?? 0) > 0) row(tr('ag_discount'), '− ${_dt(s['discount'])}'),
        row(tr('ag_delivery_fee'), s['delivery_fee'] == null ? tr('ag_to_agree') : _dt(s['delivery_fee'])),
        row(tr('ag_total'), _dt(s['total']), bold: true),
        row(tr('ag_payment'), tr('ag_pay_${s['payment'] ?? 'cash_on_delivery'}')),
      ]),
      _box(children: [
        _h(tr('ag_conditions'), Icons.gavel_rounded),
        Text(tr('ag_t_delivery'), style: const TextStyle(fontWeight: FontWeight.w800)),
        Text('${t['delivery'] ?? ''}'),
        const SizedBox(height: 10),
        Text(tr('ag_t_returns'), style: const TextStyle(fontWeight: FontWeight.w800)),
        Text('${t['returns'] ?? ''}'),
        const SizedBox(height: 10),
        Text(tr('ag_t_warranty'), style: const TextStyle(fontWeight: FontWeight.w800)),
        Text('${t['warranty'] ?? ''}'),
      ]),
      _box(children: [
        _h(tr('ag_confirmations'), Icons.draw_rounded),
        sign(tr('ag_client_ok'), a['client_confirmed_at']),
        const SizedBox(height: 10),
        sign(tr('ag_merchant_ok'), a['merchant_confirmed_at']),
        if (_list(a['history']).length > 1) ...[
          const Divider(height: 22),
          Text(tr('ag_history'), style: const TextStyle(fontWeight: FontWeight.w800)),
          for (final h in _list(a['history']))
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('• ${_when(h['at'])} — ${h['event']}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            ),
        ],
      ]),
    ]);
  }
}

/// Bouton « Contrat d'achat » à poser dans un écran de commande
class AgreementButton extends StatelessWidget {
  final String kind;
  final String orderId;
  const AgreementButton({super.key, required this.kind, required this.orderId});
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
        onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => AgreementScreen(kind: kind, orderId: orderId))),
        icon: const Icon(Icons.description_rounded),
        label: Text(tr('ag_open')),
      );
}

/// Commerçant : ses conditions de livraison, de retour et de garantie (reprises dans chaque contrat)
class CommerceTermsScreen extends StatefulWidget {
  const CommerceTermsScreen({super.key});
  @override
  State<CommerceTermsScreen> createState() => _CommerceTermsScreenState();
}

class _CommerceTermsScreenState extends State<CommerceTermsScreen> {
  final _d = TextEditingController(), _r = TextEditingController(), _w = TextEditingController();
  bool _loading = true, _saving = false;

  @override
  void initState() {
    super.initState();
    supabase.rpc('my_commerce_terms').then((v) {
      final m = _map(v);
      if (!mounted) return;
      setState(() {
        _d.text = '${m['delivery'] ?? ''}';
        _r.text = '${m['returns'] ?? ''}';
        _w.text = '${m['warranty'] ?? ''}';
        _loading = false;
      });
    }).catchError((_) {
      if (mounted) setState(() => _loading = false);
    });
  }

  @override
  void dispose() {
    _d.dispose();
    _r.dispose();
    _w.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await supabase.rpc('set_commerce_terms', params: {'p_delivery': _d.text, 'p_returns': _r.text, 'p_warranty': _w.text});
      if (mounted) {
        showMsg(context, tr('saved'));
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget f(TextEditingController c, String label, IconData icon) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: TextField(
            controller: c,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon), alignLabelWithHint: true),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: Text(tr('ag_terms_title'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(tr('ag_terms_sub'), style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              f(_d, tr('ag_t_delivery'), Icons.local_shipping_rounded),
              f(_r, tr('ag_t_returns'), Icons.assignment_return_rounded),
              f(_w, tr('ag_t_warranty'), Icons.shield_rounded),
              AppButton(label: tr('save'), loading: _saving, onPressed: _save),
            ]),
    );
  }
}

// ============================ PHASE 2 ============================

String _parcelStatus(String s) => tr('rp_s_$s');
(Color, Color) _parcelTone(String s) => switch (s) {
      'returning' || 'at_courier' => (const Color(0xFFC2410C), const Color(0xFFFEEDE6)),
      'back_at_merchant' => (_blue, const Color(0xFFEAF2FD)),
      'reserved' => (const Color(0xFF7C3AED), const Color(0xFFEDE9FE)),
      'resold' => (_green, const Color(0xFFDCFCE7)),
      _ => (const Color(0xFF6B6B70), const Color(0xFFEFEFF1)),
    };

/// Commerçant : colis retournés → offres flash → commandes → résultats
class ReturnedParcelsScreen extends StatefulWidget {
  final int initialTab;
  const ReturnedParcelsScreen({super.key, this.initialTab = 0});
  @override
  State<ReturnedParcelsScreen> createState() => _ReturnedParcelsScreenState();
}

class _ReturnedParcelsScreenState extends State<ReturnedParcelsScreen> {
  List<Map<String, dynamic>>? _parcels, _orders, _offers;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Future.wait([
        supabase.rpc('my_returned_parcels'),
        supabase.rpc('my_return_offer_orders', params: {'p_as': 'merchant'}),
        supabase.rpc('my_return_offers'),
      ]);
      if (!mounted) return;
      setState(() {
        _parcels = _list(r[0]);
        _orders = _list(r[1]);
        _offers = _list(r[2]);
      });
    } catch (e) {
      if (mounted) {
        setState(() => _parcels = _orders = _offers = const []);
        showMsg(context, proErrMsg(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final openOrders = (_orders ?? const []).where((o) => const ['requested', 'waiting_courier', 'confirmed', 'shipped'].contains(o['status'])).length;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(tr('rp_title')),
          bottom: TabBar(tabs: [
            Tab(text: tr('rp_tab_parcels')),
            Tab(text: openOrders > 0 ? '${tr('rp_tab_orders')} ($openOrders)' : tr('rp_tab_orders')),
            Tab(text: tr('rp_tab_results')),
          ]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _add,
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('rp_add')),
        ),
        body: _parcels == null
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(children: [
                RefreshIndicator(onRefresh: _load, child: _parcelsTab()),
                RefreshIndicator(onRefresh: _load, child: _ordersTab()),
                RefreshIndicator(onRefresh: _load, child: _resultsTab()),
              ]),
      ),
    );
  }

  Widget _empty(String text, IconData icon) => ListView(children: [
        const SizedBox(height: 80),
        Icon(icon, size: 56, color: AppColors.textSecondary),
        const SizedBox(height: 12),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 32), child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary))),
      ]);

  Widget _parcelsTab() {
    final list = _parcels!;
    if (list.isEmpty) return _empty(tr('rp_empty'), Icons.assignment_return_outlined);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(18)),
        child: Text(tr('rp_intro'), style: const TextStyle(fontSize: 13.5)),
      ),
      for (final p in list) _parcelCard(p),
    ]);
  }

  Widget _parcelCard(Map<String, dynamic> p) {
    final st = '${p['status']}';
    final (fg, bg) = _parcelTone(st);
    final offer = p['offer'] is Map ? _map(p['offer']) : null;
    final canOffer = offer == null && const ['returning', 'at_courier', 'back_at_merchant'].contains(st);
    return _box(children: [
      Row(children: [
        Expanded(child: Text('${p['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5))),
        _pill(_parcelStatus(st), fg, bg),
      ]),
      const SizedBox(height: 4),
      Text([
        if ('${p['order_number'] ?? ''}'.isNotEmpty) '${tr('rp_order')} ${p['order_number']}',
        if ('${p['delivery_area'] ?? ''}'.isNotEmpty) '${p['delivery_area']}',
        _when(p['created_at']),
      ].join(' · '), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
      if ('${p['courier_name'] ?? ''}'.isNotEmpty || '${p['parcel_location'] ?? ''}'.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(children: [
            const Icon(Icons.local_shipping_outlined, size: 16),
            const SizedBox(width: 6),
            Expanded(child: Text([p['courier_name'], p['parcel_location']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '), style: const TextStyle(fontSize: 13))),
          ]),
        ),
      if (p['condition_ok'] != null)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(tr(p['condition_ok'] == true ? 'rp_cond_ok' : 'rp_cond_bad'),
              style: TextStyle(fontSize: 13, color: p['condition_ok'] == true ? _green : _red, fontWeight: FontWeight.w700)),
        ),
      if (offer != null) ...[
        const Divider(height: 20),
        Row(children: [
          const Icon(Icons.bolt_rounded, color: _orange, size: 18),
          const SizedBox(width: 4),
          Expanded(
            child: Text('${tr('rp_offer')} · ${_dt(offer['price'])} · ${tr('rp_o_${offer['status']}')}',
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          if (offer['status'] == 'published') Text(_left(offer['ends_at']), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        ]),
        if (offer['status'] == 'published')
          Text('${offer['views'] ?? 0} ${tr('rp_views')} · ${offer['orders'] ?? 0} ${tr('rp_orders_n')}',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
      ],
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (!const ['resold', 'closed'].contains(st))
          OutlinedButton.icon(onPressed: () => _update(p), icon: const Icon(Icons.edit_location_alt_rounded, size: 18), label: Text(tr('rp_update'))),
        if (canOffer)
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _orange),
            onPressed: () async {
              final ok = await Navigator.push<bool>(context, LenaRoute(builder: (_) => ReturnOfferEditor(parcel: p)));
              if (ok == true) _load();
            },
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: Text(tr('rp_make_offer')),
          ),
        if (offer != null && offer['status'] == 'draft')
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: _orange),
            onPressed: () async {
              final ok = await Navigator.push<bool>(context, LenaRoute(builder: (_) => ReturnOfferEditor(parcel: p, offerId: '${offer['id']}')));
              if (ok == true) _load();
            },
            icon: const Icon(Icons.edit_rounded, size: 18),
            label: Text(tr('rp_finish_offer')),
          ),
        if (offer != null && const ['draft', 'published'].contains(offer['status']))
          TextButton(onPressed: () => _cancelOffer('${offer['id']}'), child: Text(tr('rp_cancel_offer'))),
      ]),
    ]);
  }

  Future<void> _cancelOffer(String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('rp_cancel_offer')),
        content: Text(tr('rp_cancel_q')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('confirm'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc('return_offer_cancel', params: {'p_id': id});
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  /// Où est le colis ? (en route, chez le transporteur, revenu) + état du produit
  Future<void> _update(Map<String, dynamic> p) async {
    String status = '${p['status']}';
    final courier = TextEditingController(text: '${p['courier_name'] ?? ''}');
    final loc = TextEditingController(text: '${p['parcel_location'] ?? ''}');
    final fee = TextEditingController(text: p['return_fee'] == null ? '' : '${p['return_fee']}');
    final note = TextEditingController(text: '${p['condition_note'] ?? ''}');
    bool? cond = p['condition_ok'] as bool?;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => StatefulBuilder(
        builder: (s, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(s).bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('rp_where'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in const ['returning', 'at_courier', 'back_at_merchant', 'closed'])
                  ChoiceChip(label: Text(_parcelStatus(k)), selected: status == k, onSelected: (_) => set(() => status = k)),
              ]),
              const SizedBox(height: 12),
              TextField(controller: courier, decoration: InputDecoration(labelText: tr('rp_courier'), hintText: tr('rp_courier_hint'))),
              const SizedBox(height: 10),
              TextField(controller: loc, decoration: InputDecoration(labelText: tr('rp_location'))),
              const SizedBox(height: 10),
              TextField(
                controller: fee,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('rp_fee'), suffixText: tr('tnd')),
              ),
              const SizedBox(height: 14),
              Text(tr('rp_condition'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, children: [
                ChoiceChip(label: Text(tr('rp_cond_ok')), selected: cond == true, onSelected: (_) => set(() => cond = true)),
                ChoiceChip(label: Text(tr('rp_cond_bad')), selected: cond == false, onSelected: (_) => set(() => cond = false)),
              ]),
              const SizedBox(height: 8),
              TextField(controller: note, maxLength: 300, decoration: InputDecoration(labelText: tr('rp_cond_note'), counterText: '')),
              const SizedBox(height: 10),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => Navigator.pop(s, true),
                child: Text(tr('save')),
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc('returned_parcel_update', params: {
        'p_id': p['id'],
        'p_status': status,
        'p_courier': courier.text,
        'p_location': loc.text,
        'p_fee': double.tryParse(fee.text.replaceAll(',', '.')),
        'p_condition_ok': cond,
        'p_condition_note': note.text,
      });
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  /// Ajouter un colis revenu hors Lena (vendu ailleurs, renvoyé par un transporteur)
  Future<void> _add() async {
    final title = TextEditingController(), num = TextEditingController(), courier = TextEditingController(),
        loc = TextEditingController(), fee = TextEditingController(), area = TextEditingController();
    String status = 'at_courier';
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (s) => StatefulBuilder(
        builder: (s, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(s).bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(tr('rp_add_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              const SizedBox(height: 12),
              TextField(controller: title, decoration: InputDecoration(labelText: tr('rp_product'))),
              const SizedBox(height: 10),
              TextField(controller: num, decoration: InputDecoration(labelText: tr('rp_order_num'))),
              const SizedBox(height: 10),
              TextField(controller: area, decoration: InputDecoration(labelText: tr('rp_area'))),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final k in const ['returning', 'at_courier', 'back_at_merchant'])
                  ChoiceChip(label: Text(_parcelStatus(k)), selected: status == k, onSelected: (_) => set(() => status = k)),
              ]),
              const SizedBox(height: 10),
              TextField(controller: courier, decoration: InputDecoration(labelText: tr('rp_courier'), hintText: tr('rp_courier_hint'))),
              const SizedBox(height: 10),
              TextField(controller: loc, decoration: InputDecoration(labelText: tr('rp_location'))),
              const SizedBox(height: 10),
              TextField(
                controller: fee,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('rp_fee'), suffixText: tr('tnd')),
              ),
              const SizedBox(height: 14),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                onPressed: () => Navigator.pop(s, true),
                child: Text(tr('rp_add')),
              ),
            ]),
          ),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await supabase.rpc('returned_parcel_add', params: {
        'p_title': title.text,
        'p_order_number': num.text,
        'p_courier': courier.text,
        'p_location': loc.text,
        'p_fee': double.tryParse(fee.text.replaceAll(',', '.')),
        'p_area': area.text,
        'p_status': status,
      });
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  // ----- Commandes reçues sur les offres -----
  Widget _ordersTab() {
    final list = _orders!;
    if (list.isEmpty) return _empty(tr('rp_orders_empty'), Icons.receipt_long_outlined);
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [for (final o in list) _orderCard(o)]);
  }

  Widget _orderCard(Map<String, dynamic> o) {
    final st = '${o['status']}';
    final atCourier = const ['returning', 'at_courier'].contains(o['parcel_status']);
    Widget act(String action, String label, {bool primary = false, Color? color, bool ask = false}) {
      final cb = () => _orderAction(o, action, ask: ask);
      return primary
          ? FilledButton(style: FilledButton.styleFrom(backgroundColor: color ?? _blue), onPressed: cb, child: Text(label))
          : OutlinedButton(onPressed: cb, child: Text(label));
    }

    return _box(border: st == 'requested' ? _orange : null, children: [
      Row(children: [
        Expanded(child: Text('${o['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5))),
        _pill(tr('ro_s_$st'), st == 'requested' ? Colors.white : _ink, st == 'requested' ? _orange : AppColors.soft),
      ]),
      Text('${o['number']} · ${_dt(o['price'])} · ${_when(o['created_at'])}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
      const Divider(height: 18),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${o['customer_name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text('${o['customer_phone']}'),
            Text('${o['address']}', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
          ]),
        ),
        IconButton.filledTonal(tooltip: tr('call'), onPressed: () => callPhone(context, '${o['customer_phone']}'), icon: const Icon(Icons.call_rounded)),
      ]),
      ClientReliabilityCardLite(phone: '${o['customer_phone']}'),
      if (atCourier && const ['requested', 'waiting_courier'].contains(st))
        Container(
          margin: const EdgeInsets.only(top: 10),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: const Color(0xFFFEEDE6), borderRadius: BorderRadius.circular(12)),
          child: Text('${tr('ro_at_courier')}${'${o['courier'] ?? ''}'.isEmpty ? '' : ' (${o['courier']})'}',
              style: const TextStyle(fontSize: 13, color: Color(0xFF7C2D12))),
        ),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (st == 'requested') act('available', tr('ro_a_available'), primary: true),
        if (st == 'waiting_courier') act('courier_ok', tr('ro_a_courier_ok'), primary: true, ask: true),
        if (st == 'confirmed') act('shipped', tr('ro_a_shipped'), primary: true),
        if (st == 'shipped') act('delivered', tr('ro_a_delivered'), primary: true, color: _green),
        if (st == 'shipped') act('refused', tr('ro_a_refused'), ask: true),
        if (const ['requested', 'waiting_courier'].contains(st)) act('unavailable', tr('ro_a_unavailable'), ask: true),
        TextButton.icon(
          onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => AgreementScreen(kind: 'return_offer', orderId: '${o['id']}'))),
          icon: const Icon(Icons.description_outlined, size: 18),
          label: Text(tr('ag_open')),
        ),
      ]),
    ]);
  }

  Future<void> _orderAction(Map<String, dynamic> o, String action, {bool ask = false}) async {
    String? note;
    if (ask) {
      final c = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text(tr('ro_a_$action')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tr('ro_q_$action')),
            const SizedBox(height: 8),
            TextField(controller: c, maxLength: 200, decoration: InputDecoration(labelText: tr('rf_note_opt'), counterText: '')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(tr('confirm'))),
          ],
        ),
      );
      if (ok != true) return;
      note = c.text.trim();
    }
    try {
      await supabase.rpc('return_offer_order_action', params: {'p_id': o['id'], 'p_action': action, 'p_note': note});
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  // ----- Résultats des campagnes -----
  Widget _resultsTab() {
    final list = (_offers ?? const []).where((o) => o['status'] != 'draft').toList();
    if (list.isEmpty) return _empty(tr('rp_results_empty'), Icons.insights_rounded);
    final views = list.fold<int>(0, (a, o) => a + ((o['views'] as num?)?.toInt() ?? 0));
    final orders = list.fold<int>(0, (a, o) => a + ((o['orders'] as num?)?.toInt() ?? 0));
    final sold = list.where((o) => o['sold'] == true).length;
    Widget kpi(String n, String l, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(16)),
            child: Column(children: [
              Text(n, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: c)),
              Text(l, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
            ]),
          ),
        );
    return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
      Row(children: [
        kpi('${list.length}', tr('rp_k_offers'), _ink),
        const SizedBox(width: 8),
        kpi('$views', tr('rp_views'), _blue),
        const SizedBox(width: 8),
        kpi('$orders', tr('rp_orders_n'), _orange),
        const SizedBox(width: 8),
        kpi('$sold', tr('rp_k_sold'), _green),
      ]),
      const SizedBox(height: 14),
      for (final o in list)
        _box(children: [
          Row(children: [
            Expanded(child: Text('${o['title']}', style: const TextStyle(fontWeight: FontWeight.w800))),
            _pill(tr(o['live'] == true ? 'rp_o_live' : 'rp_o_${o['status']}'), _ink, AppColors.soft),
          ]),
          const SizedBox(height: 4),
          Text('${_dt(o['price'])} · ${o['notified'] ?? 0} ${tr('rp_notified')} · ${o['views'] ?? 0} ${tr('rp_views')} · ${o['orders'] ?? 0} ${tr('rp_orders_n')}',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
        ]),
    ]);
  }
}

/// Version compacte de la fiabilité (dans une commande flash)
class ClientReliabilityCardLite extends StatelessWidget {
  final String phone;
  const ClientReliabilityCardLite({super.key, required this.phone});
  @override
  Widget build(BuildContext context) => FutureBuilder<Object?>(
        future: supabase.rpc('merchant_client_flag', params: {'p_phone': phone}).catchError((_) => null),
        builder: (_, s) {
          final r = _map(s.data);
          if (r.isEmpty) return const SizedBox.shrink();
          final refused = (r['refused'] as num?)?.toInt() ?? 0;
          if (r['blocked'] != true && refused == 0) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: _pill(r['blocked'] == true ? tr('rf_blocked') : '${tr('rf_watch')} · $refused/${r['limit'] ?? 3}',
                r['blocked'] == true ? _red : const Color(0xFFC2410C), r['blocked'] == true ? const Color(0xFFFEE2E2) : const Color(0xFFFEEDE6)),
          );
        },
      );
}

/// Commerçant : créer / finir l'offre flash d'un colis, puis la publier (= son approbation)
class ReturnOfferEditor extends StatefulWidget {
  final Map<String, dynamic> parcel;
  final String? offerId;
  const ReturnOfferEditor({super.key, required this.parcel, this.offerId});
  @override
  State<ReturnOfferEditor> createState() => _ReturnOfferEditorState();
}

class _ReturnOfferEditorState extends State<ReturnOfferEditor> {
  final _title = TextEditingController(), _price = TextEditingController(), _old = TextEditingController(),
      _details = TextEditingController(), _cond = TextEditingController();
  final List<String> _images = [];
  int _hours = 24;
  bool _available = false, _busy = false, _uploading = false;
  String? _id;

  @override
  void initState() {
    super.initState();
    _id = widget.offerId;
    _title.text = '${widget.parcel['title'] ?? ''}'.replaceFirst(RegExp(r'^\d+ × '), '');
    if (_title.text.length > 80) _title.text = _title.text.substring(0, 80);
    final items = _list(widget.parcel['items']);
    if (items.isNotEmpty && items.first['unit_price'] is num) _old.text = '${items.first['unit_price']}';
    if (widget.parcel['condition_note'] != null) _cond.text = '${widget.parcel['condition_note']}';
    if (_id != null) _loadDraft();
  }

  Future<void> _loadDraft() async {
    try {
      final o = _map(await supabase.rpc('return_offer_get', params: {'p_id': _id}));
      if (!mounted || o.isEmpty) return;
      setState(() {
        _title.text = '${o['title'] ?? ''}';
        _price.text = '${o['price'] ?? ''}';
        _old.text = o['old_price'] == null ? '' : '${o['old_price']}';
        _details.text = '${o['details'] ?? ''}';
        _cond.text = '${o['condition_note'] ?? ''}';
        _images
          ..clear()
          ..addAll([for (final i in (o['images'] as List? ?? const [])) '$i']);
      });
    } catch (_) {}
  }

  Future<void> _addPhoto() async {
    if (_images.length >= 6) return;
    setState(() => _uploading = true);
    final path = await pickAndUploadProPhoto(context, 'returns');
    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (path != null) _images.add(path);
    });
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<String?> _save() async {
    final price = _num(_price);
    if (_title.text.trim().length < 3 || price == null || price <= 0) {
      showMsg(context, tr('ro_e_fields'), error: true);
      return null;
    }
    final old = _num(_old);
    if (old != null && old <= price) {
      showMsg(context, tr('ro_e_old'), error: true);
      return null;
    }
    try {
      final id = await supabase.rpc('return_offer_save', params: {
        'p_id': _id,
        'p_parcel': widget.parcel['id'],
        'p_title': _title.text.trim(),
        'p_details': _details.text.trim(),
        'p_price': price,
        'p_old_price': old,
        'p_images': _images,
        'p_condition_note': _cond.text.trim(),
        'p_available': _available,
        'p_hours': _hours,
      });
      _id = '$id';
      return _id;
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
      return null;
    }
  }

  Future<void> _draft() async {
    setState(() => _busy = true);
    final id = await _save();
    if (!mounted) return;
    setState(() => _busy = false);
    if (id != null) {
      showMsg(context, tr('ro_draft_saved'));
      Navigator.pop(context, true);
    }
  }

  Future<void> _publish() async {
    if (_images.isEmpty) {
      showMsg(context, tr('ro_e_photo'), error: true);
      return;
    }
    if (!_available) {
      showMsg(context, tr('ro_e_available'), error: true);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(tr('ro_publish_q')),
        content: Text(tr('ro_publish_sub')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: _orange), onPressed: () => Navigator.pop(d, true), child: Text(tr('ro_publish'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    final id = await _save();
    if (id == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    try {
      final r = _map(await supabase.rpc('return_offer_publish', params: {'p_id': id}));
      if (!mounted) return;
      showMsg(context, (r['test'] == true ? tr('ro_published_test') : tr('ro_published')).replaceAll('{n}', '${r['notified'] ?? 0}'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final price = _num(_price), old = _num(_old);
    final pct = price != null && old != null && old > price ? ((1 - price / old) * 100).round() : null;
    return Scaffold(
      backgroundColor: AppTheme.dark ? AppColors.bg : const Color(0xFFEAF1FB),
      appBar: AppBar(title: Text(tr('ro_editor_title'))),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: _busy ? null : _draft,
                child: Text(tr('ro_save_draft')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: _orange, minimumSize: const Size.fromHeight(54)),
                onPressed: _busy ? null : _publish,
                icon: _busy
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.bolt_rounded),
                label: Text(tr('ro_publish'), style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
            ),
          ]),
        ),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        _box(children: [
          _h(tr('ro_photos'), Icons.photo_library_rounded),
          SizedBox(
            height: 96,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final p in _images)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: Stack(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(14), child: Image.network(publicPhotoUrl(p), width: 96, height: 96, fit: BoxFit.cover)),
                    PositionedDirectional(
                      end: 2,
                      top: 2,
                      child: InkWell(
                        onTap: () => setState(() => _images.remove(p)),
                        child: const CircleAvatar(radius: 12, backgroundColor: Colors.black54, child: Icon(Icons.close, size: 14, color: Colors.white)),
                      ),
                    ),
                  ]),
                ),
              if (_images.length < 6)
                InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: _uploading ? null : _addPhoto,
                  child: Container(
                    width: 96,
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: _blue, width: 1.5), color: AppColors.soft),
                    child: Center(
                      child: _uploading ? const CircularProgressIndicator() : const Icon(Icons.add_a_photo_rounded, color: _blue, size: 30),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
        _box(children: [
          _h(tr('ro_product'), Icons.sell_rounded),
          TextField(controller: _title, maxLength: 80, decoration: InputDecoration(labelText: tr('ro_title'), counterText: '')),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _price,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('ro_price'), suffixText: tr('tnd')),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: _old,
                onChanged: (_) => setState(() {}),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: tr('ro_old_price'), suffixText: tr('tnd')),
              ),
            ),
          ]),
          if (pct != null)
            Padding(padding: const EdgeInsets.only(top: 8), child: _pill('−$pct %', Colors.white, _orange)),
          const SizedBox(height: 10),
          TextField(controller: _details, minLines: 2, maxLines: 4, maxLength: 500, decoration: InputDecoration(labelText: tr('ro_details'), counterText: '')),
        ]),
        _box(children: [
          _h(tr('ro_duration'), Icons.timer_rounded),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final h in const [6, 12, 24, 48, 72])
              ChoiceChip(label: Text(h < 48 ? '$h h' : '${h ~/ 24} ${tr('rf_days')}'), selected: _hours == h, onSelected: (_) => setState(() => _hours = h)),
          ]),
        ]),
        _box(children: [
          _h(tr('ro_condition'), Icons.fact_check_rounded),
          TextField(controller: _cond, maxLength: 300, decoration: InputDecoration(labelText: tr('ro_condition_note'), hintText: tr('ro_condition_hint'), counterText: '')),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _available,
            onChanged: (v) => setState(() => _available = v ?? false),
            title: Text(tr('ro_confirm_available'), style: const TextStyle(fontWeight: FontWeight.w700)),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          if (const ['returning', 'at_courier'].contains(widget.parcel['status']))
            Text(tr('ro_courier_note'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ]),
      ]),
    );
  }
}

// ----- Clients : offres flash -----

/// Accueil : bande « Offres flash » (rien s'il n'y en a pas)
class ReturnOffersStrip extends StatefulWidget {
  const ReturnOffersStrip({super.key});
  @override
  State<ReturnOffersStrip> createState() => _ReturnOffersStripState();
}

class _ReturnOffersStripState extends State<ReturnOffersStrip> {
  List<Map<String, dynamic>> _offers = const [];
  @override
  void initState() {
    super.initState();
    supabase.rpc('return_offers_live', params: {'p_limit': 12}).then((v) {
      if (mounted) setState(() => _offers = _list(v));
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    if (_offers.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(8)),
            child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 18),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(tr('fr_strip_title'), style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: AppColors.text))),
        ]),
        const SizedBox(height: 10),
        SizedBox(
          height: 232,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _offers.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => _OfferCard(o: _offers[i]),
          ),
        ),
      ]),
    );
  }
}

class _OfferCard extends StatelessWidget {
  final Map<String, dynamic> o;
  const _OfferCard({required this.o});
  @override
  Widget build(BuildContext context) {
    final imgs = (o['images'] as List?) ?? const [];
    final price = (o['price'] as num?)?.toDouble(), old = (o['old_price'] as num?)?.toDouble();
    final pct = price != null && old != null && old > price ? ((1 - price / old) * 100).round() : null;
    return GestureDetector(
      onTap: () => Navigator.push(context, LenaRoute(builder: (_) => ReturnOfferScreen(id: '${o['id']}'))),
      child: Container(
        width: 168,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x140B1F3A), blurRadius: 14, offset: Offset(0, 5))],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Stack(children: [
            Container(
              height: 130,
              width: double.infinity,
              color: AppColors.soft,
              child: imgs.isEmpty ? const Icon(Icons.bolt_rounded, color: _orange, size: 40) : Image.network(publicPhotoUrl('${imgs.first}'), fit: BoxFit.cover),
            ),
            if (pct != null) PositionedDirectional(start: 8, top: 8, child: _pill('−$pct %', Colors.white, _orange)),
            PositionedDirectional(
              end: 8,
              bottom: 8,
              child: _pill('⏱ ${_left(o['ends_at'])}', Colors.white, _ink.withValues(alpha: .85)),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${o['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${o['shop'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              Row(children: [
                Text(_dt(price), style: const TextStyle(fontWeight: FontWeight.w900, color: _orange, fontSize: 15)),
                if (old != null) ...[
                  const SizedBox(width: 6),
                  Text(_dt(old), style: TextStyle(decoration: TextDecoration.lineThrough, color: AppColors.textSecondary, fontSize: 12)),
                ],
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Client : une offre flash, et la commander en un geste
class ReturnOfferScreen extends StatefulWidget {
  final String id;
  const ReturnOfferScreen({super.key, required this.id});
  @override
  State<ReturnOfferScreen> createState() => _ReturnOfferScreenState();
}

class _ReturnOfferScreenState extends State<ReturnOfferScreen> {
  Map<String, dynamic>? _o;
  bool _loading = true, _sending = false;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(), _phone = TextEditingController(), _address = TextEditingController();
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _prefill();
  }

  Future<void> _load() async {
    try {
      final v = await supabase.rpc('return_offer_get', params: {'p_id': widget.id});
      if (mounted) setState(() {
        _o = v is Map ? Map<String, dynamic>.from(v) : null;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _prefill() async {
    final (n, p) = await GuestPrefs.load();
    final uid = supabase.auth.currentUser?.id;
    if (uid != null && supabase.auth.currentUser?.isAnonymous != true) {
      try {
        final pr = await supabase.from('profiles').select('first_name, last_name, phone').eq('id', uid).maybeSingle();
        if (pr != null) {
          _name.text = '${pr['first_name'] ?? ''} ${pr['last_name'] ?? ''}'.trim();
          _phone.text = '${pr['phone'] ?? ''}';
        }
        final ad = await supabase.from('addresses').select('label, address_text').eq('user_id', uid).limit(1);
        if (ad.isNotEmpty) _address.text = '${ad.first['address_text'] ?? ''}';
      } catch (_) {}
    }
    if (_name.text.isEmpty) _name.text = n;
    if (_phone.text.isEmpty) _phone.text = p;
    if (mounted) setState(() {});
  }

  Future<void> _order() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _sending = true);
    try {
      if (!await ensureGuestSession()) throw Exception(tr('guest_start_failed'));
      final r = _map(await supabase.rpc('return_offer_order_create', params: {
        'p_offer': widget.id,
        'p_name': _name.text.trim(),
        'p_phone': _phone.text.trim(),
        'p_address': _address.text.trim(),
      }));
      await GuestPrefs.save(_name.text.trim(), _phone.text.trim());
      if (!mounted) return;
      Navigator.pushReplacement(context, LenaRoute(builder: (_) => ReturnOrderScreen(id: '${r['id']}')));
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    final bar = AppBar(title: Text(tr('fr_title')));
    if (_loading) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    if (o == null) return Scaffold(appBar: bar, body: Center(child: Text(tr('fr_gone'))));
    final imgs = [for (final i in (o['images'] as List? ?? const [])) '$i'];
    final price = (o['price'] as num?)?.toDouble(), old = (o['old_price'] as num?)?.toDouble();
    final pct = price != null && old != null && old > price ? ((1 - price / old) * 100).round() : null;
    final live = o['live'] == true;
    final t = _map(o['terms']);
    return Scaffold(
      backgroundColor: AppTheme.dark ? AppColors.bg : const Color(0xFFEAF1FB),
      appBar: bar,
      bottomNavigationBar: !live
          ? null
          : Container(
              decoration: BoxDecoration(color: AppColors.card, border: Border(top: BorderSide(color: AppColors.border))),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                  child: SizedBox(
                    height: 56,
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: _orange, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
                      onPressed: _sending ? null : _order,
                      child: _sending
                          ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text('${tr('fr_order')} · ${_dt(price)}', style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w900)),
                    ),
                  ),
                ),
              ),
            ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(children: [
                PageView(
                  onPageChanged: (i) => setState(() => _page = i),
                  children: [
                    for (final p in imgs) Image.network(publicPhotoUrl(p), fit: BoxFit.cover),
                    if (imgs.isEmpty) Container(color: AppColors.soft, child: const Icon(Icons.bolt_rounded, size: 64, color: _orange)),
                  ],
                ),
                if (pct != null) PositionedDirectional(start: 12, top: 12, child: _pill('−$pct %', Colors.white, _orange)),
                if (imgs.length > 1)
                  Positioned(
                    bottom: 10,
                    left: 0,
                    right: 0,
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      for (var i = 0; i < imgs.length; i++)
                        Container(
                          width: i == _page ? 18 : 7,
                          height: 7,
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: i == _page ? 1 : .6), borderRadius: BorderRadius.circular(99)),
                        ),
                    ]),
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 14),
          _box(children: [
            Row(children: [
              const Icon(Icons.bolt_rounded, color: _orange),
              const SizedBox(width: 4),
              Text(tr('fr_badge'), style: const TextStyle(color: _orange, fontWeight: FontWeight.w900)),
              const Spacer(),
              _pill(live ? '⏱ ${_left(o['ends_at'])}' : tr('fr_ended_sold'), live ? Colors.white : _ink, live ? _ink : AppColors.soft),
            ]),
            const SizedBox(height: 8),
            Text('${o['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20)),
            Text('${o['shop'] ?? ''}', style: TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(_dt(price), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 28, color: _orange)),
              if (old != null) ...[
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(_dt(old), style: TextStyle(decoration: TextDecoration.lineThrough, color: AppColors.textSecondary)),
                ),
              ],
            ]),
            if ('${o['condition_note'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.fact_check_rounded, size: 18, color: _green),
                const SizedBox(width: 6),
                Expanded(child: Text('${o['condition_note']}')),
              ]),
            ],
            if ('${o['details'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 8), Text('${o['details']}')],
            const SizedBox(height: 8),
            Text(tr('fr_how'), style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
          ]),
          if (live)
            _box(children: [
              _h(tr('so_sec_delivery'), Icons.location_on_outlined),
              TextFormField(controller: _name, decoration: InputDecoration(labelText: tr('so_name')), validator: (v) => (v ?? '').trim().length < 2 ? tr('required') : null),
              const SizedBox(height: 10),
              TextFormField(controller: _phone, keyboardType: TextInputType.phone, decoration: InputDecoration(labelText: tr('phone'), prefixText: '+216 '), validator: vPhone),
              const SizedBox(height: 10),
              TextFormField(
                controller: _address,
                minLines: 1,
                maxLines: 3,
                decoration: InputDecoration(labelText: tr('so_address')),
                validator: (v) => (v ?? '').trim().length < 3 ? tr('required') : null,
              ),
            ]),
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 4),
              leading: const Icon(Icons.gavel_rounded),
              title: Text(tr('ag_conditions'), style: const TextStyle(fontWeight: FontWeight.w800)),
              children: [
                for (final k in const ['delivery', 'returns', 'warranty'])
                  ListTile(title: Text(tr('ag_t_${k == 'returns' ? 'returns' : k}')), subtitle: Text('${t[k] ?? ''}')),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// Client : suivi d'une commande d'offre flash
class ReturnOrderScreen extends StatefulWidget {
  final String id;
  const ReturnOrderScreen({super.key, required this.id});
  @override
  State<ReturnOrderScreen> createState() => _ReturnOrderScreenState();
}

class _ReturnOrderScreenState extends State<ReturnOrderScreen> {
  Map<String, dynamic>? _o;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = _list(await supabase.rpc('my_return_offer_orders', params: {'p_as': 'client'}));
      final o = list.where((x) => '${x['id']}' == widget.id).firstOrNull;
      if (mounted) setState(() => _o = o ?? {});
    } catch (_) {
      if (mounted) setState(() => _o = {});
    }
  }

  Future<void> _cancel() async {
    try {
      await supabase.rpc('return_offer_order_action', params: {'p_id': widget.id, 'p_action': 'cancel'});
      _load();
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    final bar = AppBar(title: Text(tr('fr_my_title')));
    if (o == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    if (o.isEmpty) return Scaffold(appBar: bar, body: Center(child: Text(tr('fr_gone'))));
    final st = '${o['status']}';
    const steps = ['requested', 'confirmed', 'shipped', 'delivered'];
    final reached = switch (st) { 'waiting_courier' => 0, 'confirmed' => 1, 'shipped' => 2, 'delivered' => 3, _ => 0 };
    final bad = const ['unavailable', 'cancelled', 'refused'].contains(st);
    return Scaffold(
      backgroundColor: AppTheme.dark ? AppColors.bg : const Color(0xFFEAF1FB),
      appBar: bar,
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          _box(children: [
            Row(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: o['image'] == null ? Container(color: AppColors.soft) : Image.network(publicPhotoUrl('${o['image']}'), fit: BoxFit.cover),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${o['title']}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  Text('${o['shop'] ?? ''} · ${o['number']}', style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  Text(_dt(o['price']), style: const TextStyle(fontWeight: FontWeight.w900, color: _orange)),
                ]),
              ),
            ]),
          ]),
          _box(children: [
            Text(tr('ro_s_$st'), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: bad ? _red : _ink)),
            const SizedBox(height: 4),
            Text(tr('ro_c_$st'), style: TextStyle(color: AppColors.textSecondary)),
            if (!bad) ...[
              const SizedBox(height: 14),
              for (var i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    Icon(i <= reached ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: i <= reached ? _green : AppColors.border),
                    const SizedBox(width: 8),
                    Text(tr('ro_step_${steps[i]}'), style: TextStyle(fontWeight: i == reached ? FontWeight.w900 : FontWeight.w500)),
                  ]),
                ),
              if (st == 'waiting_courier')
                Text(tr('ro_waiting_courier_client'), style: const TextStyle(fontSize: 13, color: Color(0xFFC2410C))),
            ],
            if ('${o['note'] ?? ''}'.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text('${o['note']}')),
          ]),
          AgreementButton(kind: 'return_offer', orderId: widget.id),
          if (const ['requested', 'waiting_courier'].contains(st))
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextButton(onPressed: _cancel, child: Text(tr('ro_cancel'), style: const TextStyle(color: _red))),
            ),
        ]),
      ),
    );
  }
}

/// « Commandes » du client : ses commandes d'offres flash (rien s'il n'y en a pas)
class ReturnOrdersSection extends StatefulWidget {
  const ReturnOrdersSection({super.key});
  @override
  State<ReturnOrdersSection> createState() => _ReturnOrdersSectionState();
}

class _ReturnOrdersSectionState extends State<ReturnOrdersSection> {
  List<Map<String, dynamic>> _rows = const [];
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (supabase.auth.currentSession == null) return;
    try {
      final v = await supabase.rpc('my_return_offer_orders', params: {'p_as': 'client'});
      if (mounted) setState(() => _rows = _list(v));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (_rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 0, 2, 8),
          child: Text(tr('fr_my_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
        ),
        for (final o in _rows.take(3))
          Card(
            child: ListTile(
              leading: const Icon(Icons.bolt_rounded, color: _orange),
              title: Text('${o['title']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text('${o['number']} · ${tr('ro_s_${o['status']}')}'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () async {
                await Navigator.push(context, LenaRoute(builder: (_) => ReturnOrderScreen(id: '${o['id']}')));
                _load();
              },
            ),
          ),
      ]),
    );
  }
}
