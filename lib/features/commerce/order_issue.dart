// Litiges sur une commande : le client signale (motif + photo), la boutique répond
// (réponse, remboursement, ou refus), le client peut demander l'arbitrage de Houmti,
// l'admin tranche. Tout est gardé dans l'historique.
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;
import '../../core/config.dart';
import '../../core/image_shrink.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../pro/pro_errors.dart';

const _reasons = ['missing', 'damaged', 'wrong', 'late', 'quality', 'return', 'other'];

class OrderIssueSection extends StatefulWidget {
  final String orderId;
  final num orderTotal;
  final String orderStatus;
  final bool merchant;
  const OrderIssueSection({
    super.key,
    required this.orderId,
    required this.orderTotal,
    required this.orderStatus,
    required this.merchant,
  });
  @override
  State<OrderIssueSection> createState() => _OrderIssueSectionState();
}

class _OrderIssueSectionState extends State<OrderIssueSection> {
  Map<String, dynamic>? _case;
  List<Map<String, dynamic>> _events = [];
  String? _photoUrl;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase.from('commerce_support_cases').select().eq('order_id', widget.orderId)
          .order('created_at', ascending: false).limit(1);
      final c = rows.isEmpty ? null : Map<String, dynamic>.from(rows.first);
      List<Map<String, dynamic>> ev = [];
      String? url;
      if (c != null) {
        final e = await supabase.from('commerce_support_events').select().eq('case_id', c['id']).order('at');
        ev = List<Map<String, dynamic>>.from(e);
        if (c['photo_path'] != null) {
          try {
            url = await supabase.storage.from('order-issues').createSignedUrl('${c['photo_path']}', 3600);
          } catch (_) {}
        }
      }
      if (mounted) {
        setState(() {
          _case = c;
          _events = ev;
          _photoUrl = url;
        });
      }
    } catch (_) {}
  }

  Future<String?> _uploadPhoto(String caseId) async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    final f = res?.files.single;
    if (f?.bytes == null) return null;
    final ext = (f!.extension ?? 'jpg').toLowerCase();
    final light = await shrinkForUpload(f.bytes!, ext == 'png' ? 'image/png' : 'image/jpeg');
    final path = '$caseId/${DateTime.now().millisecondsSinceEpoch}.${light.$2 == 'image/png' ? 'png' : 'jpg'}';
    await supabase.storage.from('order-issues').uploadBinary(path, light.$1, fileOptions: FileOptions(contentType: light.$2));
    await supabase.rpc('commerce_support_case_photo', params: {'p_case': caseId, 'p_path': path});
    return path;
  }

  Future<void> _run(Future<void> Function() f, {String? ok}) async {
    setState(() => _busy = true);
    try {
      await f();
      await _load();
      if (ok != null && mounted) showMsg(context, ok);
    } catch (e) {
      if (mounted) showMsg(context, proErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------- client : signaler
  Future<void> _report() async {
    var reason = 'missing';
    var withPhoto = false;
    final desc = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(tr('oi_report')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final r in _reasons)
                  if (r != 'return' || widget.orderStatus == 'completed')
                    ChoiceChip(label: Text(tr('oi_r_$r')), selected: reason == r, onSelected: (_) => set(() => reason = r)),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: desc,
                minLines: 3,
                maxLines: 6,
                maxLength: 1000,
                decoration: InputDecoration(labelText: tr('oi_describe')),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: withPhoto,
                onChanged: (v) => set(() => withPhoto = v ?? false),
                title: Text(tr('oi_add_photo_now')),
                secondary: const Icon(Icons.photo_camera_outlined),
              ),
              Text(tr('oi_report_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
            FilledButton(
              onPressed: () {
                if (desc.text.trim().length < 5) {
                  showMsg(ctx, tr('support_fields_invalid'), error: true);
                  return;
                }
                Navigator.pop(ctx, true);
              },
              child: Text(tr('send')),
            ),
          ],
        ),
      ),
    );
    final text = desc.text.trim();
    desc.dispose();
    if (ok != true) return;
    await _run(() async {
      final id = await supabase.rpc('create_commerce_support_case', params: {
        'p_order': widget.orderId,
        'p_kind': reason == 'return' ? 'return' : 'problem',
        'p_reason': tr('oi_r_$reason'),
        'p_description': text,
      });
      if (withPhoto) {
        try {
          await _uploadPhoto('$id');
        } catch (_) {}
      }
    }, ok: tr('support_request_sent'));
  }

  // ---------------------------------------------------------------- boutique : répondre
  Future<void> _respond(String action) async {
    final c = _case!;
    final resp = TextEditingController();
    final refund = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('support_action_$action')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: resp,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            decoration: InputDecoration(labelText: tr('support_response')),
          ),
          if (action == 'resolve')
            TextField(
              controller: refund,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: tr('oi_refund'),
                helperText: '${tr('oi_refund_max')} ${widget.orderTotal.toStringAsFixed(3)} DT',
                suffixText: 'DT',
              ),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(
            onPressed: () {
              if (resp.text.trim().length < 5) {
                showMsg(ctx, tr('support_response_invalid'), error: true);
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: Text(tr('save')),
          ),
        ],
      ),
    );
    final text = resp.text.trim();
    final amount = double.tryParse(refund.text.trim().replaceAll(',', '.'));
    resp.dispose();
    refund.dispose();
    if (ok != true) return;
    await _run(() => supabase.rpc('commerce_support_case_respond',
        params: {'p_case': c['id'], 'p_action': action, 'p_response': text, 'p_refund': amount}));
  }

  // ---------------------------------------------------------------- client : arbitrage
  bool get _canEscalate {
    final c = _case;
    if (c == null || widget.merchant) return false;
    final st = c['status'];
    final created = DateTime.tryParse('${c['created_at']}');
    final responded = DateTime.tryParse('${c['responded_at']}');
    return st == 'declined' || st == 'merchant_replied' ||
        (st == 'resolved' && responded != null && DateTime.now().difference(responded).inDays < 7) ||
        (st == 'open' && created != null && DateTime.now().difference(created).inHours >= 48);
  }

  Future<void> _escalate() async {
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('oi_escalate')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(tr('oi_escalate_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
          TextField(controller: note, minLines: 2, maxLines: 5, maxLength: 600, decoration: InputDecoration(labelText: tr('oi_why'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('oi_escalate_btn'))),
        ],
      ),
    );
    final text = note.text.trim();
    note.dispose();
    if (ok != true) return;
    await _run(() => supabase.rpc('commerce_support_case_escalate', params: {'p_case': _case!['id'], 'p_note': text}),
        ok: tr('oi_escalated_ok'));
  }

  String _money(Object? v) => '${((v as num?) ?? 0).toStringAsFixed(3)} DT';

  @override
  Widget build(BuildContext context) {
    final c = _case;
    final st = c?['status'] as String?;
    final active = st == 'open' || st == 'merchant_replied' || st == 'escalated';
    final children = <Widget>[];
    if (c != null) {
      children.addAll([
        const Divider(height: 32),
        Row(children: [
          const Icon(Icons.report_problem_outlined, size: 20),
          const SizedBox(width: 6),
          Expanded(child: Text('${tr('support_case')} ${c['number']}', style: const TextStyle(fontWeight: FontWeight.w800))),
          Chip(label: Text(tr('oi_st_$st')), visualDensity: VisualDensity.compact),
        ]),
        Text('${c['reason']} · ${c['description']}'),
        if (_photoUrl != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: GestureDetector(
              onTap: () => showDialog(context: context, builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(_photoUrl!)))),
              child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(_photoUrl!, height: 120, fit: BoxFit.cover)),
            ),
          ),
        if (c['merchant_response'] != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text('${tr('oi_shop_said')} : ${c['merchant_response']}'),
          ),
        if (c['refund_amount'] != null && (c['refund_amount'] as num) > 0)
          Text('${tr('oi_refund')} : ${_money(c['refund_amount'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
        if (st == 'escalated') Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('oi_waiting_admin'))),
        if (st == 'decided')
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(12)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${tr('oi_houmti_decision')} : ${tr('oi_out_${c['admin_outcome']}')}', style: const TextStyle(fontWeight: FontWeight.w900)),
              Text('${c['admin_decision'] ?? ''}'),
              if (c['admin_refund'] != null && (c['admin_refund'] as num) > 0)
                Text('${tr('oi_refund')} : ${_money(c['admin_refund'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
          ),
        if (_events.length > 1)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(tr('oi_history'), style: const TextStyle(fontSize: 14)),
            children: [
              for (final e in _events)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(e['actor'] == 'admin' ? Icons.gavel_rounded : e['actor'] == 'shop' ? Icons.storefront_rounded : Icons.person_rounded, size: 18),
                  title: Text('${tr('oi_actor_${e['actor']}')} · ${tr('oi_ev_${e['action']}')}'),
                  subtitle: Text([
                    if (e['note'] != null && e['action'] != 'created') '${e['note']}',
                    if (e['amount'] != null) _money(e['amount']),
                    _when(e['at']),
                  ].join(' · ')),
                ),
            ],
          ),
        // Boutique
        if (widget.merchant && (st == 'open' || st == 'merchant_replied'))
          Wrap(spacing: 6, children: [
            for (final a in ['reply', 'resolve', 'decline'])
              TextButton(onPressed: _busy ? null : () => _respond(a), child: Text(tr('support_action_$a'))),
          ]),
        // Client
        if (!widget.merchant && c['photo_path'] == null && (st == 'open' || st == 'merchant_replied' || st == 'declined'))
          TextButton.icon(
            onPressed: _busy ? null : () => _run(() async => await _uploadPhoto('${c['id']}')),
            icon: const Icon(Icons.add_a_photo_outlined),
            label: Text(tr('oi_add_photo')),
          ),
        if (_canEscalate)
          OutlinedButton.icon(
            onPressed: _busy ? null : _escalate,
            icon: const Icon(Icons.gavel_rounded),
            label: Text(tr('oi_escalate')),
          ),
      ]);
    }
    if (!widget.merchant && !active && st != 'escalated' &&
        !const ['cancelled', 'rejected', 'pending'].contains(widget.orderStatus)) {
      children.addAll([
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy ? null : _report,
          icon: const Icon(Icons.help_outline_rounded),
          label: Text(tr('oi_report')),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

String _when(Object? iso) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
}
