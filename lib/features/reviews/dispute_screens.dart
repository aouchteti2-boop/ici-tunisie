import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/acting_shop.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../requests/requests_common.dart';
import '../../core/glass.dart';

// C31 / A13 (côté utilisateur) — Ouvrir ou suivre un litige sur une réservation
class DisputeScreen extends StatefulWidget {
  final String bookingId;
  const DisputeScreen({super.key, required this.bookingId});
  @override
  State<DisputeScreen> createState() => _DisputeScreenState();
}

class _DisputeScreenState extends State<DisputeScreen> {
  final String _uid = myUid;
  final _desc = TextEditingController();
  final _response = TextEditingController();
  DbRow? _dispute;
  String _reason = 'not_done';
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _desc.dispose();
    _response.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = await supabase.from('disputes').select().eq('booking_id', widget.bookingId).order('created_at', ascending: false).limit(1).maybeSingle();
      if (mounted) setState(() { _dispute = d; _loading = false; _failed = false; });
    } catch (_) {
      if (mounted) setState(() { _failed = true; _loading = false; });
    }
  }

  Future<void> _open() async {
    if (_desc.text.trim().length < 10) {
      showMsg(context, tr('desc_too_short'), error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await supabase.rpc('open_dispute', params: {'p_booking': widget.bookingId, 'p_reason': _reason, 'p_description': _desc.text.trim()});
      if (mounted) showMsg(context, tr('dispute_opened_msg'));
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _respond() async {
    final d = _dispute;
    if (d == null) return;
    setState(() => _busy = true);
    try {
      await supabase.rpc('respond_dispute', params: {'p_dispute': d['id'], 'p_response': _response.text.trim()});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(tr('dispute')));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    if (_loading) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    final d = _dispute;
    final active = d != null && (d['status'] == 'open' || d['status'] == 'in_review');
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(20), children: [
          if (d == null || (!active && d['status'] != 'resolved' && d['status'] != 'closed')) ...[
            DropdownButtonFormField<String>(
              initialValue: _reason,
              isExpanded: true,
              decoration: InputDecoration(labelText: tr('report_reason')),
              items: [for (final r in ['not_done', 'late', 'poor_quality', 'price', 'payment', 'abuse', 'other']) DropdownMenuItem(value: r, child: Text(tr('dr_$r')))],
              onChanged: (v) => _reason = v ?? _reason,
            ),
            const SizedBox(height: 14),
            AppField(controller: _desc, label: tr('dispute_describe'), maxLines: 5),
            Text(tr('dispute_note'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 16),
            AppButton(label: tr('dispute_open_btn'), loading: _busy, onPressed: _open),
          ] else ...[
            Row(children: [
              Expanded(child: Text(d['number'] as String, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark))),
              StatusBadge(label: tr('ds_${d['status']}'), color: d['status'] == 'resolved' || d['status'] == 'closed' ? AppColors.green : AppColors.warning),
            ]),
            const SizedBox(height: 12),
            kv(tr('report_reason'), tr('dr_${d['reason']}')),
            kv(tr('dispute'), d['opened_by'] == _uid ? tr('opened_by_you') : tr('opened_by_other')),
            kv(tr('description'), d['description'] as String),
            if (((d['response'] as String?) ?? '').isNotEmpty) kv(tr('dispute_response'), d['response'] as String),
            if (((d['resolution'] as String?) ?? '').isNotEmpty) kv(tr('resolution'), d['resolution'] as String),
            if (active) Text(tr('dispute_note'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            if (active && d['against'] == _uid && ((d['response'] as String?) ?? '').isEmpty) ...[
              const SizedBox(height: 16),
              AppField(controller: _response, label: tr('dispute_response'), maxLines: 4),
              AppButton(label: tr('send'), loading: _busy, onPressed: _respond),
            ],
          ],
        ]),
      ),
    );
  }
}
