// LENA — litiges par étapes, fonds d'indemnisation, offres de sauvetage, mes achats.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'core.dart';
import 'i18n.dart';
import 'orders.dart';

final lenaNav = GlobalKey<NavigatorState>();

const _stages = ['opened', 'mediation', 'agreement', 'decision', 'legal', 'closed'];

String _role(Object? r) => t('ju_role_$r');

// ================================================================ Étapes d'un litige (client / commerçant / admin)
class DisputeFlow extends StatefulWidget {
  final String orderId;
  final VoidCallback onChanged;
  const DisputeFlow({super.key, required this.orderId, required this.onChanged});
  @override
  State<DisputeFlow> createState() => _DisputeFlowState();
}

class _DisputeFlowState extends State<DisputeFlow> with AutoReload {
  Map<String, dynamic>? _last;
  late Future<Map<String, dynamic>?> _f = _load();
  Future<Map<String, dynamic>?> _load() async {
    final r = await sb.rpc('mk_dispute_detail', params: {'p_order': widget.orderId});
    final d = r == null ? null : asMap(r);
    _last = d;
    return d;
  }

  void _reload() {
    setState(() => _f = _load());
    widget.onChanged();
  }

  @override
  void didUpdateWidget(covariant DisputeFlow old) {
    super.didUpdateWidget(old);
    _f = _load(); // les données affichées restent visibles pendant le rechargement
  }

  @override
  void onEvent(Map<String, dynamic> n) {
    if ('${n['kind']}'.startsWith('mk_dispute') && '${asMap(n['data'])['order_id']}' == widget.orderId) setState(() => _f = _load());
  }

  Future<void> _accept(Map<String, dynamic> d, bool yes) async {
    if (yes) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (b) => AlertDialog(
          title: Text(t('ju_commit_title')),
          content: Text(t('ju_commit_text')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('ju_commit_btn'))),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      if (await run(context, () => sb.rpc('mk_dispute_accept', params: {'p_id': d['id'], 'p_accept': true}), done: t('saved'))) _reload();
    } else {
      final note = await askText(context, t('ju_refuse_deal'), label: t('reason'));
      if (note == null || !mounted) return;
      if (await run(context, () => sb.rpc('mk_dispute_accept', params: {'p_id': d['id'], 'p_accept': false, 'p_note': note}), done: t('saved'))) _reload();
    }
  }

  Future<void> _legal(Map<String, dynamic> d) async {
    var agree = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => StatefulBuilder(
        builder: (b, set) => AlertDialog(
          title: Text(t('ju_legal_title')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tf('ju_legal_text', {'fee': money(d['legal_fee_client'])})),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: agree,
              onChanged: (v) => set(() => agree = v ?? false),
              title: Text(tf('ju_legal_agree', {'fee': money(d['legal_fee_client'])}), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
            FilledButton(onPressed: agree ? () => Navigator.pop(b, true) : null, child: Text(t('ju_legal_btn'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_dispute_client_legal', params: {'p_id': d['id'], 'p_accept_fees': true}), done: t('saved'))) _reload();
  }

  Future<void> _appeal(Map<String, dynamic> d) async {
    var agree = false;
    final fee = money(d['appeal_fee']);
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => StatefulBuilder(
        builder: (b, set) => AlertDialog(
          title: Text(t('ju_appeal_btn')),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tf('ju_appeal_text', {'fee': fee})),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: agree,
              onChanged: (v) => set(() => agree = v ?? false),
              title: Text(tf('ju_legal_agree', {'fee': fee}), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
            FilledButton(onPressed: agree ? () => Navigator.pop(b, true) : null, child: Text(t('ju_legal_btn'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_dispute_appeal', params: {'p_id': d['id'], 'p_accept_fees': true}), done: t('saved'))) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final d = s.data ?? _last;
          if (d == null) return const SizedBox.shrink();
          return Box(color: d['stage'] == 'closed' ? null : const Color(0xFFFFF7F2), children: [
            Row(children: [
              const Icon(Icons.balance_rounded, color: cOrange),
              const SizedBox(width: 8),
              Expanded(child: Text(t('ju_title'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
              if (d['deadline'] != null) Pill('⏱ ${leftDeadline(d['deadline'])}', fg: cOrange, bg: const Color(0xFFFFE8D9)),
            ]),
            const SizedBox(height: 12),
            StageBar(stage: '${d['stage']}', legal: d['legal_by'] != null, decision: d['decided_at'] != null),
            const SizedBox(height: 8),
            Text(t('ju_stage_help_${d['stage']}'), style: const TextStyle(color: cMuted, fontSize: 13)),
            if (d['stage'] == 'agreement' || ('${d['proposal'] ?? ''}'.isNotEmpty)) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t(d['decided_at'] != null ? 'ju_final' : 'ju_proposal'), style: const TextStyle(fontWeight: FontWeight.w900, color: cBlue)),
                  const SizedBox(height: 4),
                  Text('${d['proposal'] ?? ''}'),
                  if (d['comp_type'] != null) ...[
                    const SizedBox(height: 6),
                    Text('🎁 ${compText(d['comp_type'], d['comp_value'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  ],
                  if (d['stage'] == 'agreement' || d['stage'] == 'decision') ...[
                    const SizedBox(height: 6),
                    Text(answers(d), style: const TextStyle(fontSize: 13)),
                  ],
                ]),
              ),
            ],
            if ('${d['comp_code'] ?? ''}'.isNotEmpty && d['me'] == 'client') ...[
              const SizedBox(height: 10),
              ListTile(
                tileColor: const Color(0xFFEFFAF3),
                leading: const Icon(Icons.card_giftcard_rounded, color: cGreen),
                title: Text('${d['comp_code']}', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1)),
                subtitle: Text(t('ju_code_hint')),
                trailing: IconButton(tooltip: t('tt_copy'), 
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: '${d['comp_code']}'));
                    toast(context, t('copied'));
                  },
                ),
              ),
            ],
            if (d['stage'] == 'legal')
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                    d['legal_by'] == 'client' ? tf('ju_legal_client', {'fee': money(d['legal_fee'])}) : t('ju_legal_lena'),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: cRed)),
              ),
            if (d['at_fault'] == 'merchant' && d['me'] != 'client')
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(tf('ju_fault_merchant', {'fee': money(d['lena_fee_merchant'])}), style: const TextStyle(color: cRed))),
            const SizedBox(height: 10),
            Timeline(events: asList(d['events'])),
            if (d['can_accept'] == true)
              Row(children: [
                Expanded(child: OutlinedButton(onPressed: () => _accept(d, false), child: Text(t('ju_refuse_deal')))),
                const SizedBox(width: 8),
                Expanded(child: FilledButton(onPressed: () => _accept(d, true), child: Text(t('ju_accept_deal')))),
              ]),
            if (d['appeal_by'] != null && d['stage'] == 'legal')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(tf('ju_appeal_by_${d['appeal_by']}', {'fee': money(d['legal_fee'])}), style: const TextStyle(color: cRed, fontWeight: FontWeight.w800)),
              ),
            if (d['appeal_won'] != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(t(d['appeal_won'] == true ? 'ju_appeal_won' : 'ju_appeal_lost'), style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            if (d['can_appeal'] == true) ...[
              const SizedBox(height: 6),
              Text(tf('ju_appeal_hint', {'left': leftDeadline(d['appeal_until'])}), style: const TextStyle(color: cMuted, fontSize: 13)),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: cRed),
                onPressed: () => _appeal(d),
                icon: const Icon(Icons.gavel_rounded),
                label: Text(t('ju_appeal_btn')),
              ),
            ],
            if (d['can_legal'] == true)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(foregroundColor: cRed),
                onPressed: () => _legal(d),
                icon: const Icon(Icons.gavel_rounded),
                label: Text(t('ju_legal_btn')),
              ),
          ]);
        },
      );
}

String answers(Map<String, dynamic> d) {
  String one(String who) => d['${who}_accepted_at'] != null ? '✅' : (d['${who}_refused_at'] != null ? '❌' : '⏳');
  return '${t('customer')} : ${one('client')}   ${t('merchant')} : ${one('merchant')}';
}

String leftDeadline(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  if (d == null) return '';
  final x = d.difference(DateTime.now());
  if (x.isNegative) return t('ju_late');
  return x.inHours >= 24 ? '${x.inDays} j ${x.inHours % 24} h' : '${x.inHours} h ${x.inMinutes % 60} min';
}

String compText(Object? type, Object? value) => switch ('$type') {
      'refund' => tf('ju_c_refund', {'v': money(value)}),
      'voucher' => tf('ju_c_voucher', {'v': money(value)}),
      'free_delivery' => t('ju_c_free_delivery'),
      'promo' => tf('ju_c_promo', {'v': '$value'}),
      _ => '',
    };

class StageBar extends StatelessWidget {
  final String stage;
  final bool legal;
  final bool decision;
  const StageBar({super.key, required this.stage, this.legal = false, this.decision = false});
  @override
  Widget build(BuildContext context) {
    final steps = _stages
        .where((s) => (s != 'legal' || legal || stage == 'legal') && (s != 'decision' || decision || stage == 'decision'))
        .toList();
    final cur = steps.indexOf(stage);
    return Row(children: [
      for (var i = 0; i < steps.length; i++) ...[
        Expanded(
          child: Column(children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: i < cur ? cGreen : (i == cur ? (steps[i] == 'legal' ? cRed : cOrange) : cSoft),
              child: i < cur
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : Text('${i + 1}', style: TextStyle(color: i == cur ? Colors.white : cMuted, fontWeight: FontWeight.w900, fontSize: 12)),
            ),
            const SizedBox(height: 4),
            Text(t('ju_st_${steps[i]}'), textAlign: TextAlign.center, style: TextStyle(fontSize: 11, fontWeight: i == cur ? FontWeight.w900 : FontWeight.w500)),
          ]),
        ),
      ],
    ]);
  }
}

class Timeline extends StatelessWidget {
  final List<Map<String, dynamic>> events;
  const Timeline({super.key, required this.events});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final e in events)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 8, height: 8, margin: const EdgeInsets.only(top: 7, right: 8, left: 2),
                  decoration: BoxDecoration(color: e['stage'] == 'legal' ? cRed : cBlue, shape: BoxShape.circle)),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${t('ju_st_${e['stage']}')} · ${_role(e['role'])} · ${when(e['at'])}', style: const TextStyle(color: cMuted, fontSize: 12)),
                  if ('${e['note'] ?? ''}'.isNotEmpty) Text(reasonText(e['note'])),
                ]),
              ),
            ]),
          ),
      ]);
}

// ================================================================ Admin : actions sur un litige
class AdminDisputeActions extends StatelessWidget {
  final Map<String, dynamic> d;
  final VoidCallback onDone;
  const AdminDisputeActions({super.key, required this.d, required this.onDone});

  Future<void> _step(BuildContext context, String action) async {
    if (action == 'propose') {
      final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _ProposeDialog(d: d));
      if (r == null || !context.mounted) return;
      if (await run(context, () => sb.rpc('mk_admin_dispute_step', params: {'p_id': d['id'], 'p_action': 'propose', ...r}), done: t('saved'))) onDone();
      return;
    }
    if (action == 'decide') {
      final r = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _ProposeDialog(d: d, finalDecision: true));
      if (r == null || !context.mounted) return;
      if (await run(context, () => sb.rpc('mk_admin_dispute_step', params: {'p_id': d['id'], 'p_action': 'decide', ...r}), done: t('saved'))) onDone();
      return;
    }
    if (action == 'appeal') {
      final won = await showDialog<bool>(
        context: context,
        builder: (b) => SimpleDialog(title: Text(t('ju_appeal_result')), children: [
          SimpleDialogOption(onPressed: () => Navigator.pop(b, true), child: Text(t('ju_appeal_won'))),
          SimpleDialogOption(onPressed: () => Navigator.pop(b, false), child: Text(t('ju_appeal_lost'))),
        ]),
      );
      if (won == null || !context.mounted) return;
      final note = await askText(context, t('ju_appeal_result'), label: t('a_note'));
      if (note == null || !context.mounted) return;
      if (await run(context, () => sb.rpc('mk_admin_appeal_result', params: {'p_id': d['id'], 'p_won': won, 'p_note': note}), done: t('saved'))) onDone();
      return;
    }
    String? fault;
    if (action == 'legal') {
      fault = await showDialog<String>(
        context: context,
        builder: (b) => SimpleDialog(title: Text(t('ju_who_fault')), children: [
          for (final f in const ['merchant', 'client', 'none'])
            SimpleDialogOption(onPressed: () => Navigator.pop(b, f), child: Text(t('ju_who_$f'))),
        ]),
      );
      if (fault == null || !context.mounted) return;
    }
    final note = await askText(context, t('ju_a_$action'), label: t('a_note'));
    if (note == null || !context.mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_dispute_step', params: {
          'p_id': d['id'], 'p_action': action, 'p_note': note, 'p_at_fault': fault == 'none' ? null : fault}), done: t('saved'))) onDone();
  }

  @override
  Widget build(BuildContext context) {
    final st = '${d['stage']}';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 8),
      Row(children: [
        Expanded(child: StageBar(stage: st, legal: d['legal_by'] != null, decision: d['decided_at'] != null || st == 'decision')),
      ]),
      if (d['late'] == true) Padding(padding: const EdgeInsets.only(top: 6), child: Pill(t('ju_late'), fg: Colors.white, bg: cRed)),
      if (d['deadline'] != null && d['late'] != true) Padding(padding: const EdgeInsets.only(top: 6), child: Text('⏱ ${leftDeadline(d['deadline'])}', style: const TextStyle(color: cOrange))),
      if ('${d['proposal'] ?? ''}'.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 6), child: Text('${t('ju_proposal')} : ${d['proposal']}${d['comp_type'] != null ? ' · ${compText(d['comp_type'], d['comp_value'])}' : ''}')),
      if (st == 'agreement' || st == 'decision') Padding(padding: const EdgeInsets.only(top: 4), child: Text(answers(d))),
      for (final e in asMap(d['refuse_notes']).entries) Text('❌ ${t(e.key == 'client' ? 'customer' : 'merchant')} : ${e.value}', style: const TextStyle(color: cRed)),
      if (st == 'decision') Padding(padding: const EdgeInsets.only(top: 4), child: Text(t('ju_stage_help_decision'), style: const TextStyle(fontWeight: FontWeight.w800, color: cOrange))),
      if (d['appeal_by'] != null) Text(tf('ju_appeal_by_${d['appeal_by']}', {'fee': money(d['legal_fee'])}), style: const TextStyle(color: cRed, fontWeight: FontWeight.w800))
      else if (d['legal_by'] == 'client') Text(tf('ju_legal_client', {'fee': money(d['legal_fee'])}), style: const TextStyle(color: cRed, fontWeight: FontWeight.w800)),
      ExpansionTile(tilePadding: EdgeInsets.zero, title: Text(t('ju_history')), children: [Timeline(events: asList(d['events']))]),
      Wrap(alignment: WrapAlignment.end, spacing: 6, runSpacing: 6, children: [
        if (d['status'] == 'open' && st == 'opened') OutlinedButton(onPressed: () => _step(context, 'mediation'), child: Text(t('ju_a_mediation'))),
        if (d['status'] == 'open' && st != 'decision') FilledButton(onPressed: () => _step(context, 'propose'), child: Text(t('ju_a_propose'))),
        if (d['status'] == 'open' && (st == 'decision' || st == 'agreement' || st == 'mediation'))
          FilledButton(style: FilledButton.styleFrom(backgroundColor: st == 'decision' ? cOrange : cNavy), onPressed: () => _step(context, 'decide'), child: Text(t('ju_a_decide'))),
        if (st != 'legal' && st != 'closed' || (d['status'] == 'rejected' && d['legal_by'] == null))
          OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: cRed), onPressed: () => _step(context, 'legal'), child: Text(t('ju_a_legal'))),
        if (st == 'legal' && d['at_fault'] == 'merchant')
          FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: cRed),
            onPressed: () async {
              final note = await askText(context, t('ju_sanction'), label: t('ju_sanction_note'));
              if (note == null || !context.mounted) return;
              if (await run(context, () => sb.rpc('mk_admin_merchant_sanction', params: {'p_dispute': d['id'], 'p_note': note}), done: t('saved'))) onDone();
            },
            icon: const Icon(Icons.block_rounded),
            label: Text(t('ju_sanction')),
          ),
        if (st == 'legal')
          OutlinedButton.icon(
            onPressed: () async {
              if (await run(context, () => sb.rpc('mk_admin_legal_notify', params: {'p_dispute': d['id']}), done: t('lg_sent'))) onDone();
            },
            icon: const Icon(Icons.forward_to_inbox_rounded),
            label: Text(t('lg_notify')),
          ),
        if (st == 'legal' && d['appeal_by'] != null)
          FilledButton(style: FilledButton.styleFrom(backgroundColor: cNavy), onPressed: () => _step(context, 'appeal'), child: Text(t('ju_appeal_result')))
        else if (st == 'legal')
          FilledButton(style: FilledButton.styleFrom(backgroundColor: cNavy), onPressed: () => _step(context, 'close'), child: Text(t('ju_a_close'))),
      ]),
    ]);
  }
}

class _ProposeDialog extends StatefulWidget {
  final Map<String, dynamic> d;
  final bool finalDecision;
  const _ProposeDialog({required this.d, this.finalDecision = false});
  @override
  State<_ProposeDialog> createState() => _ProposeDialogState();
}

class _ProposeDialogState extends State<_ProposeDialog> {
  final _note = TextEditingController(), _val = TextEditingController();
  String? _type;
  String? _fault;

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t(widget.finalDecision ? 'ju_a_decide' : 'ju_a_propose')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.finalDecision)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t('ju_decide_help'), style: const TextStyle(color: cOrange, fontWeight: FontWeight.w700))),
            TextField(controller: _note, maxLines: 3, decoration: InputDecoration(labelText: t(widget.finalDecision ? 'ju_final' : 'ju_proposal'))),
            const SizedBox(height: 10),
            Text(t('ju_comp'), style: const TextStyle(fontWeight: FontWeight.w800)),
            Wrap(spacing: 6, children: [
              ChoiceChip(label: Text(t('ju_none')), selected: _type == null, onSelected: (_) => setState(() => _type = null)),
              for (final c in const ['refund', 'voucher', 'free_delivery', 'promo'])
                ChoiceChip(label: Text(t('ju_ct_$c')), selected: _type == c, onSelected: (_) => setState(() => _type = c)),
            ]),
            if (_type != null && _type != 'free_delivery')
              TextField(controller: _val, keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: _type == 'promo' ? '%' : t('ju_amount'))),
            const SizedBox(height: 10),
            Text(t('ju_who_fault'), style: const TextStyle(fontWeight: FontWeight.w800)),
            Wrap(spacing: 6, children: [
              for (final f in const ['merchant', 'client'])
                ChoiceChip(label: Text(t('ju_who_$f')), selected: _fault == f, onSelected: (v) => setState(() => _fault = v ? f : null)),
            ]),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(
            onPressed: () {
              if (_note.text.trim().length < 3) return toast(context, t('required'), error: true);
              final v = _type == 'free_delivery' ? 1 : num.tryParse(_val.text.replaceAll(',', '.'));
              if (_type != null && (v == null || v <= 0)) return toast(context, t('ju_amount'), error: true);
              Navigator.pop(context, {'p_note': _note.text.trim(), 'p_comp_type': _type, 'p_comp_value': _type == null ? null : v, 'p_at_fault': _fault});
            },
            child: Text(t('send')),
          ),
        ],
      );
}

// ================================================================ Admin : fonds d'indemnisation + frais commerçants
class AdminFund extends StatefulWidget {
  const AdminFund({super.key});
  @override
  State<AdminFund> createState() => _AdminFundState();
}

class _AdminFundState extends State<AdminFund> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() => sb.rpc('mk_admin_fund').then(asMap);
  void _reload() => setState(() => _f = _load());

  Future<void> _add() async {
    final v = await askText(context, t('ju_fund_add'), label: t('ju_amount'));
    if (v == null || !mounted) return;
    final note = await askText(context, t('ju_fund_add'), label: t('a_note'), required: false);
    if (note == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_fund_add', params: {'p_amount': num.tryParse(v.replaceAll(',', '.')), 'p_note': note}), done: t('saved'))) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        floatingActionButton: FloatingActionButton.extended(onPressed: _add, icon: const Icon(Icons.add), label: Text(t('ju_fund_add'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return EmptyState(errText(s.error!));
            final d = s.data ?? {};
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              KpiGrid([
                Kpi(money(d['balance']), t('ju_balance'), color: cGreen),
                Kpi(money(d['in']), t('ju_in'), color: cBlue),
                Kpi(money(d['out']), t('ju_out'), color: cOrange),
              ]),
              if ((d['balance'] as num? ?? 0) < 0)
                Box(color: const Color(0xFFFEF2F2), children: [
                  Row(children: [
                    const Icon(Icons.warning_amber_rounded, color: cRed),
                    const SizedBox(width: 8),
                    Expanded(child: Text(tf('ju_fund_negative', {'v': money(-(d['balance'] as num))}), style: const TextStyle(color: cRed, fontWeight: FontWeight.w800))),
                  ]),
                ]),
              Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Text(t('ju_fund_help'), style: const TextStyle(color: cMuted))),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.account_balance_rounded, color: cNavy),
                title: Text(t('pay_info_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text('${d['pay_info'] ?? ''}'.trim().isEmpty ? t('pay_info_empty') : '${d['pay_info']}'),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () async {
                  final v = await askText(context, t('pay_info_title'), label: t('pay_info_hint'), initial: '${d['pay_info'] ?? ''}');
                  if (v == null || !context.mounted) return;
                  if (await run(context, () => sb.rpc('mk_admin_pay_info', params: {'p_text': v}), done: t('saved'))) _reload();
                },
              ),
              SectionTitle(t('ju_charges')),
              if (asList(d['charges']).isEmpty) EmptyState(t('empty')),
              for (final c in asList(d['charges']))
                ListTile(
                  title: Text('${c['merchant']} · ${money(c['amount'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${t('ju_ck_${c['kind'] ?? 'lena_fee'}')} · ${c['reason'] ?? ''} · ${when(c['at'])}${c['blocked'] != null ? ' · ⛔ ${t('ju_blocked_short')}' : ''}'
                      '${c['declared_at'] != null && c['paid_at'] == null ? '\n💬 ${tf('pay_declared_admin', {'m': '${c['declared_method']}', 'r': '${c['declared_ref'] ?? ''}', 'd': when(c['declared_at'])})}' : ''}'),
                  trailing: c['paid_at'] != null
                      ? Pill(t('cm_paid'), fg: Colors.white, bg: cGreen)
                      : TextButton(
                          onPressed: () async {
                            if (await run(context, () => sb.rpc('mk_admin_charge_paid', params: {'p_id': c['id']}), done: t('saved'))) _reload();
                          },
                          child: Text(t('ju_mark_paid'))),
                ),
              SectionTitle(t('ju_moves')),
              for (final l in asList(d['lines']))
                ListTile(
                  dense: true,
                  leading: Icon(l['kind'] == 'in' ? Icons.south_west_rounded : Icons.north_east_rounded, color: l['kind'] == 'in' ? cGreen : cOrange),
                  title: Text('${l['kind'] == 'in' ? '+' : '−'} ${money(l['amount'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: Text('${l['note'] ?? ''} · ${when(l['at'])}'),
                ),
            ]);
          },
        ),
      );
}

// ================================================================ Commerçant : frais LENA dus
class MerchantCharges extends StatefulWidget {
  const MerchantCharges({super.key});
  @override
  State<MerchantCharges> createState() => _MerchantChargesState();
}

class _MerchantChargesState extends State<MerchantCharges> {
  late Future<Map<String, dynamic>> _f = _load();
  Future<Map<String, dynamic>> _load() => sb.rpc('mk_merchant_charges').then(asMap);

  Future<void> _declare() async {
    const methods = ['D17', 'Virement', 'Espèces', 'Autre'];
    var sel = methods.first;
    final ref = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (b) => StatefulBuilder(
        builder: (b, set) => AlertDialog(
          title: Text(t('pay_declare')),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final m in methods)
              RadioListTile<String>(contentPadding: EdgeInsets.zero, value: m, groupValue: sel, onChanged: (v) => set(() => sel = v!), title: Text(m)),
            TextField(controller: ref, decoration: InputDecoration(labelText: t('pay_ref'))),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(b, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(b, true), child: Text(t('pay_declare'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_merchant_charge_declare', params: {'p_method': sel, 'p_ref': ref.text.trim()}), done: t('pay_declared'))) {
      setState(() => _f = _load());
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final d = s.data ?? {};
          final l = asList(d['lines']);
          if (l.isEmpty) return const SizedBox.shrink();
          final open = l.where((c) => c['paid_at'] == null).toList();
          final due = open.fold<num>(0, (a, c) => a + (c['amount'] as num? ?? 0));
          final waiting = open.isNotEmpty && open.every((c) => c['declared_at'] != null);
          final m = asMap(AppState.i.me['merchant']);
          final blocked = m['block_kind'] != null;
          return Box(color: due > 0 ? const Color(0xFFFEF2F2) : null, children: [
            if (blocked) ...[
              Row(children: [
                const Icon(Icons.block_rounded, color: cRed),
                const SizedBox(width: 8),
                Expanded(child: Text(t('ju_blocked_${m['block_kind']}'), style: const TextStyle(fontWeight: FontWeight.w900, color: cRed))),
              ]),
              if ('${m['block_note'] ?? ''}'.isNotEmpty) Text('${m['block_note']}'),
              Text(t('ju_blocked_how'), style: const TextStyle(fontSize: 13)),
              const Divider(),
            ] else if (due > 0)
              Text(t('ju_debt_rule'), style: const TextStyle(fontSize: 12.5, color: cMuted)),
            Text(t('ju_my_charges'), style: const TextStyle(fontWeight: FontWeight.w900)),
            if (due > 0) Text(tf('ju_due', {'v': money(due)}), style: const TextStyle(color: cRed, fontWeight: FontWeight.w800)),
            if (due > 0 && '${d['pay_info'] ?? ''}'.trim().isNotEmpty)
              Container(
                margin: const EdgeInsets.symmetric(vertical: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(t('pay_how'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  SelectableText('${d['pay_info']}'),
                ]),
              ),
            if (due > 0)
              waiting
                  ? Padding(padding: const EdgeInsets.only(top: 4), child: Text('⏳ ${t('pay_waiting')}', style: const TextStyle(color: cOrange, fontWeight: FontWeight.w700)))
                  : Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: FilledButton.icon(onPressed: _declare, icon: const Icon(Icons.check_circle_outline), label: Text(t('pay_declare'))),
                    ),
            for (final c in l)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('${c['reason'] ?? ''}'),
                subtitle: Text('${t('ju_ck_${c['kind'] ?? 'lena_fee'}')} · ${when(c['at'])}${c['paid_at'] != null ? ' · ${t('cm_paid')}' : c['declared_at'] != null ? ' · ${t('pay_waiting_short')}' : ''}'),
                trailing: Text(money(c['amount']), style: TextStyle(fontWeight: FontWeight.w900, color: c['paid_at'] == null ? cRed : cGreen)),
              ),
          ]);
        },
      );
}

// ================================================================ Offre de sauvetage (colis refusé / absent)
class RescueBox extends StatefulWidget {
  final Map<String, dynamic> order;
  final VoidCallback onChanged;
  const RescueBox({super.key, required this.order, required this.onChanged});
  @override
  State<RescueBox> createState() => _RescueBoxState();
}

class _RescueBoxState extends State<RescueBox> with AutoReload {
  String get _id => '${widget.order['id']}';
  String get _viewer => '${widget.order['viewer']}';
  String get _status => '${widget.order['status']}';
  late Future<Map<String, dynamic>?> _f = _load();
  Future<Map<String, dynamic>?> _load() async {
    final r = await sb.rpc('mk_order_rescue', params: {'p_order': _id});
    return r == null ? null : asMap(r);
  }

  @override
  void onEvent(Map<String, dynamic> n) {
    if ('${n['kind']}'.startsWith('mk_rescue') && '${asMap(n['data'])['order_id']}' == _id) setState(() => _f = _load());
  }

  void _done() {
    setState(() => _f = _load());
    widget.onChanged();
  }

  @override
  void didUpdateWidget(covariant RescueBox old) {
    super.didUpdateWidget(old);
    _f = _load();
  }

  Future<void> _offer() async {
    final old = (widget.order['cod_expected'] ?? widget.order['total']) as num? ?? 0;
    final ok = await showDialog<Map<String, dynamic>>(context: context, builder: (_) => _OfferDialog(old: old));
    if (ok == null || !mounted) return;
    if (await run(context, () => sb.rpc('mk_merchant_rescue_offer', params: {'p_order': _id, 'p_new_total': ok['v'], 'p_message': ok['m']}), done: t('ju_offer_sent'))) _done();
  }

  Future<void> _answer(bool yes) async {
    if (await run(context, () => sb.rpc('mk_rescue_answer', params: {'p_order': _id, 'p_accept': yes}), done: t('saved'))) _done();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _f,
        builder: (_, s) {
          final r = s.data;
          final canOffer = _viewer == 'merchant' && (_status == 'refused' || _status == 'failed') && r?['status'] != 'pending';
          if (r == null && !canOffer) return const SizedBox.shrink();
          final pending = r?['status'] == 'pending';
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: pending ? const LinearGradient(colors: [Color(0xFFFF7A3D), Color(0xFFFFB37A)]) : null,
              color: pending ? null : Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(26),
              boxShadow: const [BoxShadow(color: Color(0x220B1F3A), blurRadius: 22, offset: Offset(0, 8))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (r != null) ...[
                Row(children: [
                  Icon(Icons.local_offer_rounded, color: pending ? Colors.white : cOrange, size: 28),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t(_viewer == 'client' ? 'ju_rescue_title_client' : 'ju_rescue_title'),
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: pending ? Colors.white : null))),
                  Pill(t('ju_rs_${r['status']}'), fg: pending ? cOrange : cNavy, bg: pending ? Colors.white : cSoft),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Text(money(r['old_total']), style: TextStyle(decoration: TextDecoration.lineThrough, color: pending ? Colors.white70 : cMuted, fontSize: 16)),
                  const SizedBox(width: 10),
                  Text(money(r['new_total']), style: TextStyle(fontWeight: FontWeight.w900, fontSize: 26, color: pending ? Colors.white : cGreen)),
                ]),
                if ('${r['message'] ?? ''}'.isNotEmpty)
                  Padding(padding: const EdgeInsets.only(top: 6), child: Text('« ${r['message']} »', style: TextStyle(color: pending ? Colors.white : null, fontStyle: FontStyle.italic))),
                if (pending && _viewer == 'client') ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(child: OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white)),
                        onPressed: () => _answer(false), child: Text(t('ju_rescue_no')))),
                    const SizedBox(width: 8),
                    Expanded(child: FilledButton(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: cOrange),
                        onPressed: () => _answer(true), child: Text(t('ju_rescue_yes')))),
                  ]),
                ],
                if (pending && (_viewer == 'driver' || _viewer == 'company'))
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('ju_rescue_wait_driver'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
                if (r['status'] == 'accepted' && (_viewer == 'driver' || _viewer == 'company'))
                  Padding(padding: const EdgeInsets.only(top: 8), child: Text(tf('ju_rescue_go', {'v': money(r['new_total'])}), style: const TextStyle(fontWeight: FontWeight.w800, color: cGreen))),
              ],
              if (canOffer) ...[
                if (r != null) const SizedBox(height: 10),
                Text(t('ju_rescue_hint'), style: const TextStyle(color: cMuted)),
                const SizedBox(height: 8),
                FilledButton.icon(onPressed: _offer, icon: const Icon(Icons.local_offer_rounded), label: Text(t('ju_rescue_make'))),
              ],
            ]),
          );
        },
      );
}

class _OfferDialog extends StatefulWidget {
  final num old;
  const _OfferDialog({required this.old});
  @override
  State<_OfferDialog> createState() => _OfferDialogState();
}

class _OfferDialogState extends State<_OfferDialog> {
  late final _v = TextEditingController(text: '${(widget.old * .9).round()}');
  final _m = TextEditingController();
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(t('ju_rescue_make')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('${t('ju_old_price')} : ${money(widget.old)}'),
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final p in const [5, 10, 15, 20])
              ActionChip(label: Text('-$p%'), onPressed: () => setState(() => _v.text = '${(widget.old * (100 - p) / 100).round()}')),
          ]),
          TextField(controller: _v, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: t('ju_new_price'))),
          TextField(controller: _m, maxLength: 200, decoration: InputDecoration(labelText: t('ju_offer_msg'))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(t('cancel'))),
          FilledButton(
            onPressed: () {
              final v = num.tryParse(_v.text.replaceAll(',', '.'));
              if (v == null || v < 0 || v >= widget.old) return toast(context, t('ju_lower'), error: true);
              Navigator.pop(context, {'v': v, 'm': _m.text.trim()});
            },
            child: Text(t('send')),
          ),
        ],
      );
}

/// Alerte forte (son + vibration + fenêtre) quand une offre arrive, où que soit l'utilisateur.
class RescueAlerts {
  static bool _on = false;
  static void install() {
    if (_on) return;
    _on = true;
    AppState.i.events.addListener(() async {
      final n = AppState.i.events.value;
      if (n == null || n['kind'] != 'mk_rescue_offer') return;
      final d = asMap(n['data']);
      for (var i = 0; i < 3; i++) {
        SystemSound.play(SystemSoundType.alert);
        HapticFeedback.heavyImpact();
        await Future.delayed(const Duration(milliseconds: 450));
      }
      final ctx = lenaNav.currentContext;
      if (ctx == null || !ctx.mounted) return;
      showDialog(
        context: ctx,
        builder: (b) => AlertDialog(
          icon: const Icon(Icons.local_offer_rounded, color: cOrange, size: 46),
          title: Text(t('ju_rescue_title_client'), textAlign: TextAlign.center),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${d['number'] ?? ''}', style: const TextStyle(color: cMuted)),
            const SizedBox(height: 8),
            Text(money(d['old']), style: const TextStyle(decoration: TextDecoration.lineThrough, color: cMuted, fontSize: 16)),
            Text(money(d['new']), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 30, color: cGreen)),
            if ('${d['note'] ?? ''}'.isNotEmpty) Text('« ${d['note']} »', textAlign: TextAlign.center),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(b), child: Text(t('later'))),
            FilledButton(
              onPressed: () {
                Navigator.pop(b);
                lenaNav.currentState?.push(MaterialPageRoute(builder: (_) => OrderScreen(id: '${d['order_id']}')));
              },
              child: Text(t('ju_see_offer')),
            ),
          ],
        ),
      );
    });
  }
}

// ================================================================ Client : mes achats
class MyPurchasesScreen extends StatelessWidget {
  const MyPurchasesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('ju_purchases'))),
        body: Fetch(
          id: 'mk_my_purchases',
          load: () => sb.rpc('mk_my_purchases').then(asMap),          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return EmptyState(errText(s.error!));
            final d = s.data ?? {};
            if ((d['orders'] as num? ?? 0) == 0 && (d['post_orders'] as num? ?? 0) == 0) return EmptyState(t('ju_no_purchases'), icon: Icons.shopping_bag_outlined);
            final months = asList(d['months']);
            final maxM = months.fold<num>(1, (a, m) => (m['spent'] as num? ?? 0) > a ? m['spent'] as num : a);
            final lim = (d['limit'] as num? ?? 3).toInt(), ref = (d['refusals'] as num? ?? 0).toInt();
            return ListView(padding: const EdgeInsets.all(16), children: [
              KpiGrid([
                Kpi(money(d['spent']), t('ju_spent'), color: cBlue),
                Kpi(money(d['saved']), t('ju_saved'), color: cGreen),
                Kpi('${d['delivered']} / ${d['orders']}', t('ju_delivered'), color: cOrange),
                Kpi('${d['in_progress']}', t('ju_in_progress'), color: cNavy),
              ]),
              const SizedBox(height: 10),
              Box(children: [
                Row(children: [
                  Icon(ref >= lim ? Icons.block_rounded : Icons.verified_user_rounded, color: ref >= lim ? cRed : (ref == 0 ? cGreen : cOrange)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(tf('ju_refusals', {'n': ref, 'max': lim}), style: const TextStyle(fontWeight: FontWeight.w800))),
                ]),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: lim == 0 ? 0 : (ref / lim).clamp(0, 1).toDouble(), color: ref >= lim - 1 ? cRed : cGreen, backgroundColor: cSoft, minHeight: 8,
                    borderRadius: BorderRadius.circular(8)),
                const SizedBox(height: 6),
                Text('${t('ju_cancelled')} : ${d['cancelled']} · ${t('ju_refused')} : ${d['refused']} · ${t('ju_post_orders')} : ${d['post_orders']}',
                    style: const TextStyle(color: cMuted, fontSize: 13)),
                if (d['since'] != null) Text(tf('ju_since', {'d': when(d['since'])}), style: const TextStyle(color: cMuted, fontSize: 13)),
              ]),
              if (months.isNotEmpty) ...[
                SectionTitle(t('ju_by_month')),
                Box(children: [
                  for (final m in months)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(children: [
                        SizedBox(width: 70, child: Text('${m['month']}', style: const TextStyle(fontSize: 12))),
                        Expanded(
                          child: LinearProgressIndicator(value: ((m['spent'] as num? ?? 0) / maxM).toDouble(), minHeight: 14, color: cBlue, backgroundColor: cSoft,
                              borderRadius: BorderRadius.circular(8)),
                        ),
                        SizedBox(width: 90, child: Text(' ${money(m['spent'])}', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12))),
                      ]),
                    ),
                ]),
              ],
              if (asList(d['shops']).isNotEmpty) ...[
                SectionTitle(t('ju_top_shops')),
                Box(padding: const EdgeInsets.all(6), children: [
                  for (final sh in asList(d['shops']))
                    ListTile(
                      leading: const Icon(Icons.storefront_rounded, color: cOrange),
                      title: Text('${sh['name']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      subtitle: Text(tf('ju_shop_line', {'n': sh['n']})),
                      trailing: Text(money(sh['spent']), style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                ]),
              ],
              if (asList(d['codes']).isNotEmpty) ...[
                SectionTitle(t('ju_my_codes')),
                for (final c in asList(d['codes']))
                  ListTile(
                    tileColor: const Color(0xFFEFFAF3),
                    leading: const Icon(Icons.card_giftcard_rounded, color: cGreen),
                    title: Text('${c['code']}', style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1)),
                    subtitle: Text('${c['kind'] == 'percent' ? '${c['value']} %' : money(c['value'])}${c['ends_at'] != null ? ' · ${tf('ju_until', {'d': when(c['ends_at'])})}' : ''}'),
                    trailing: IconButton(tooltip: t('tt_copy'), 
                      icon: const Icon(Icons.copy_rounded),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: '${c['code']}'));
                        toast(context, t('copied'));
                      },
                    ),
                  ),
              ],
            ]);
          },
        ),
      );
}
