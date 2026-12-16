import 'package:ici_tunisie/core/lena_route.dart' show AccountOnly;
import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/config.dart';
import '../../core/theme.dart';

/// Conversation avec l'équipe Lena (messages envoyés depuis le tableau de bord admin, réponses de l'utilisateur).
class LenaChatScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_messages';

  const LenaChatScreen({super.key});
  @override
  State<LenaChatScreen> createState() => _LenaChatScreenState();
}

class _LenaChatScreenState extends State<LenaChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _msgs = [];
  bool _loading = true, _sending = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    // La réponse de l'équipe arrive sans avoir à quitter l'écran
    _timer = Timer.periodic(const Duration(seconds: 12), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    try {
      final r = await supabase.rpc('my_lena_messages') as List;
      if (!mounted) return;
      final before = _msgs.length;
      setState(() {
        _msgs = [for (final m in r) Map<String, dynamic>.from(m as Map)];
        _loading = false;
      });
      if (_msgs.length != before) _toBottom();
    } catch (_) {
      if (mounted && !quiet) setState(() => _loading = false);
    }
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });

  Future<void> _send() async {
    final v = _text.text.trim();
    if (v.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await supabase.rpc('send_lena_message', params: {'p_body': v});
      _text.clear();
      await _load(quiet: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('lc_error'))));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _time(Object? iso) {
    final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
    if (d == null) return '';
    final hm = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final now = DateTime.now();
    if (d.year == now.year && d.month == now.month && d.day == now.day) return hm;
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')} $hm';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('lc_title'))),
      body: Column(children: [
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _msgs.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.support_agent_rounded, size: 56, color: AppColors.primary),
                          const SizedBox(height: 12),
                          Text(tr('lc_empty'),
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 15, color: AppColors.textSecondary, height: 1.4)),
                        ]),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                      itemCount: _msgs.length,
                      itemBuilder: (_, i) {
                        final m = _msgs[i];
                        final lena = m['from_admin'] == true;
                        return Align(
                          alignment: lena ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
                          child: Container(
                            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
                            decoration: BoxDecoration(
                              color: lena ? AppColors.card : AppColors.primary,
                              border: lena ? Border.all(color: AppColors.border) : null,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              if (lena)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 3),
                                  child: Text(tr('lc_team'),
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: AppColors.primary)),
                                ),
                              Text('${m['body'] ?? ''}',
                                  style: TextStyle(fontSize: 15, height: 1.35, color: lena ? AppColors.text : Colors.white)),
                              const SizedBox(height: 4),
                              Text(_time(m['created_at']),
                                  style: TextStyle(fontSize: 11, color: lena ? AppColors.textSecondary : Colors.white70)),
                            ]),
                          ),
                        );
                      },
                    ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 5,
                  maxLength: 2000,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(hintText: tr('lc_hint'), counterText: ''),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                icon: _sending
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.send_rounded),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
