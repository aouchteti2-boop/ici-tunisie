import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/lena_route.dart';
import '../../core/widgets.dart';
import 'call_icons.dart';
import 'calls.dart' show LenaCalls;
import 'callkit.dart';

/// Mes appels : récents, manqués, rappeler, bloquer
class CallHistoryScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_calls';

  const CallHistoryScreen({super.key});
  @override
  State<CallHistoryScreen> createState() => _CallHistoryScreenState();
}

class _CallHistoryScreenState extends State<CallHistoryScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  bool _fullScreenOk = true;

  @override
  void initState() {
    super.initState();
    _load();
    if (CallKit.available) {
      CallKit.canFullScreen().then((ok) {
        if (mounted) setState(() => _fullScreenOk = ok);
      });
    }
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_calls', params: {'p_limit': 80});
      _rows = [for (final x in (r as List)) Map<String, dynamic>.from(x as Map)];
    } catch (e) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _block(Map<String, dynamic> c, bool block) async {
    if (block) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('${tr('call_block')} ${c['other_name']} ?'),
          content: Text(tr('call_block_desc')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(tr('cancel'))),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                onPressed: () => Navigator.pop(d, true),
                child: Text(tr('call_block'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await supabase.rpc('set_user_block', params: {'p_user': c['other_id'], 'p_block': block});
      if (mounted) showMsg(context, tr(block ? 'call_blocked_ok' : 'call_unblocked_ok'));
      _load();
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  String _when(DateTime d) {
    final l = d.toLocal();
    final now = DateTime.now();
    final hm = '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
    if (l.year == now.year && l.month == now.month && l.day == now.day) return hm;
    final y = now.subtract(const Duration(days: 1));
    if (l.year == y.year && l.month == y.month && l.day == y.day) return '${tr('yesterday')} $hm';
    return '${l.day.toString().padLeft(2, '0')}/${l.month.toString().padLeft(2, '0')} $hm';
  }

  String _dur(int s) => '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('calls_title'))),
        body: DesktopPage(
          maxWidth: 640,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 30), children: [
                    if (!_fullScreenOk)
                      Card(
                        color: const Color(0xFFFFF4EE),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(tr('call_fs_title'), style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF0B1F3A))),
                            const SizedBox(height: 4),
                            Text(tr('call_fs_desc'), style: const TextStyle(color: Color(0xFF0B1F3A))),
                            const SizedBox(height: 10),
                            FilledButton(
                              style: FilledButton.styleFrom(backgroundColor: const Color(0xFFF2551D)),
                              onPressed: () async {
                                await CallKit.askFullScreen();
                                final ok = await CallKit.canFullScreen();
                                if (mounted) setState(() => _fullScreenOk = ok);
                              },
                              child: Text(tr('call_fs_btn')),
                            ),
                          ]),
                        ),
                      ),
                    if (_rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 80),
                        child: Column(children: [
                          const CircleAvatar(
                              radius: 34,
                              backgroundColor: Color(0xFFE8F0FC),
                              child: CallIcon(CallGlyph.call, size: 32, color: Color(0xFF1565D8))),
                          const SizedBox(height: 14),
                          Text(tr('calls_empty'), textAlign: TextAlign.center),
                        ]),
                      ),
                    for (final c in _rows) _tile(c),
                  ]),
                ),
        ),
      );

  Widget _tile(Map<String, dynamic> c) {
    final out = c['outgoing'] == true;
    final st = '${c['status']}';
    final secs = (c['seconds'] as num?)?.toInt();
    final answered = secs != null;
    final missedIn = !out && (st == 'missed' || st == 'declined');
    final blocked = c['blocked'] == true;
    final canCall = c['can_call'] == true && !blocked;
    final color = answered ? const Color(0xFF16A34A) : (missedIn ? const Color(0xFFDC2626) : const Color(0xFF64748B));
    final kind = answered
        ? tr(out ? 'call_h_out' : 'call_h_in')
        : (out ? tr('call_h_noanswer') : tr('call_h_missed'));
    final when = DateTime.tryParse('${c['created_at']}') ?? DateTime.now();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.12),
          child: CallIcon(answered || out ? CallGlyph.call : CallGlyph.hangup, size: 20, color: color),
        ),
        title: Text('${c['other_name']}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: FontWeight.w800, color: missedIn ? const Color(0xFFDC2626) : null)),
        subtitle: Text(
            [out ? '↗ $kind' : '↙ $kind', _when(when), if (answered) _dur(secs), if (blocked) tr('call_blocked_tag')].join(' · ')),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (canCall)
            Material(
              color: const Color(0xFF16A34A),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => LenaCalls.call(context, '${c['other_id']}', name: '${c['other_name']}'),
                child: const SizedBox(
                    width: 40, height: 40, child: Center(child: CallIcon(CallGlyph.call, size: 20))),
              ),
            ),
          PopupMenuButton<String>(
            onSelected: (v) => _block(c, v == 'block'),
            itemBuilder: (_) => [
              PopupMenuItem(value: blocked ? 'unblock' : 'block', child: Text(tr(blocked ? 'call_unblock' : 'call_block'))),
            ],
          ),
        ]),
        onTap: canCall ? () => LenaCalls.call(context, '${c['other_id']}', name: '${c['other_name']}') : null,
      ),
    );
  }
}
