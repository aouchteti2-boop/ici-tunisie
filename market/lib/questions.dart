// Questions des clients posées sur le site de la boutique (/b/<nom>) : liste, conversation, réponse du commerçant,
// et réglage de LENA IA (répondre à la place du commerçant : jamais, après N minutes, tout de suite, la nuit).
import 'dart:async';
import 'package:flutter/material.dart';
import 'core.dart';
import 'i18n.dart';

class MerchantQuestionsScreen extends StatefulWidget {
  const MerchantQuestionsScreen({super.key});
  @override
  State<MerchantQuestionsScreen> createState() => _MerchantQuestionsScreenState();
}

class _MerchantQuestionsScreenState extends State<MerchantQuestionsScreen> {
  Map<String, dynamic>? _d;
  String? _error;
  Timer? _timer;

  bool get _owner => asMap(AppState.i.me['merchant'])['member_role'] == null;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = asMap(await sb.rpc('mk_merchant_threads'));
      if (mounted) setState(() { _d = d; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    }
  }

  Future<void> _set(String mode, int delay) async {
    if (await run(context, () => sb.rpc('mk_merchant_ai_chat_set', params: {'p_mode': mode, 'p_delay': delay}))) _load();
  }

  Widget _aiCard() {
    final s = asMap(_d!['settings']);
    final mode = '${s['mode'] ?? 'off'}';
    final delay = (s['delay'] as num?)?.toInt() ?? 10;
    final opts = <(String, String)>[
      ('off', t('sq_m_off')),
      ('delay', tf('sq_m_delay', {'n': delay})),
      ('always', t('sq_m_always')),
      ('night', t('sq_m_night')),
    ];
    return Box(children: [
      Row(children: [
        const Icon(Icons.auto_awesome_rounded, color: Color(0xFF6D3BD8)),
        const SizedBox(width: 8),
        Expanded(child: Text(t('sq_ai_t'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
      ]),
      const SizedBox(height: 6),
      Text(t('sq_ai_s'), style: const TextStyle(color: cMuted, height: 1.35)),
      const SizedBox(height: 10),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final o in opts)
          ChoiceChip(
            label: Text(o.$2),
            selected: mode == o.$1,
            onSelected: _owner && mode != o.$1 ? (_) => _set(o.$1, delay) : null,
          ),
      ]),
      if (mode == 'delay' && _owner) ...[
        const SizedBox(height: 6),
        Wrap(spacing: 6, children: [
          for (final n in const [5, 10, 15, 30, 60])
            ActionChip(
              label: Text('$n min'),
              backgroundColor: n == delay ? cSoft : null,
              onPressed: n == delay ? null : () => _set('delay', n),
            ),
        ]),
      ],
      if (!_owner) Padding(padding: const EdgeInsets.only(top: 8), child: Text(t('sq_owner_only'), style: const TextStyle(color: cMuted, fontSize: 12.5))),
      if (((_d!['ai_today'] as num?) ?? 0) > 0)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(tf('sq_ai_today', {'n': _d!['ai_today']}), style: const TextStyle(color: cMuted, fontSize: 12.5))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final threads = _d == null ? const <Map<String, dynamic>>[] : asList(_d!['threads']);
    return Scaffold(
      appBar: AppBar(title: Text(t('sq_title'))),
      body: _error != null && _d == null
          ? EmptyState(_error!)
          : _d == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    _aiCard(),
                    const SizedBox(height: 12),
                    if (threads.isEmpty) EmptyState(t('sq_empty'), icon: Icons.forum_outlined),
                    for (final th in threads) _tile(th),
                  ]),
                ),
    );
  }

  Widget _tile(Map<String, dynamic> th) {
    final last = asMap(th['last']);
    final unread = th['unread'] == true, waiting = th['waiting'] == true;
    final name = '${th['name'] ?? ''}'.trim().isEmpty ? t('sq_client') : '${th['name']}';
    final prefix = last['role'] == 'ai' ? '✦ ' : last['role'] == 'merchant' ? '↩ ' : '';
    return Box(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2), children: [
      ListTile(
        leading: CircleAvatar(
          backgroundColor: unread ? cOrange : cSoft,
          child: Text(name.characters.first.toUpperCase(), style: TextStyle(color: unread ? Colors.white : cNavy, fontWeight: FontWeight.w900)),
        ),
        title: Row(children: [
          Expanded(child: Text(name, style: TextStyle(fontWeight: unread ? FontWeight.w900 : FontWeight.w700), overflow: TextOverflow.ellipsis)),
          if (waiting) Pill(t('sq_waiting'), fg: cOrange, bg: const Color(0xFFFFF1E8)),
        ]),
        subtitle: Text(
          '${th['product'] != null ? '${th['product']} · ' : ''}$prefix${last['body'] ?? ''}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        onTap: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => MerchantThreadScreen(id: '${th['id']}', name: name)));
          _load();
        },
      ),
    ]);
  }
}

class MerchantThreadScreen extends StatefulWidget {
  final String id, name;
  const MerchantThreadScreen({super.key, required this.id, required this.name});
  @override
  State<MerchantThreadScreen> createState() => _MerchantThreadScreenState();
}

class _MerchantThreadScreenState extends State<MerchantThreadScreen> {
  Map<String, dynamic>? _d;
  String? _error;
  bool _busy = false;
  Timer? _timer;
  final _c = TextEditingController();
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 8), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _c.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final d = asMap(await sb.rpc('mk_merchant_thread', params: {'p_id': widget.id}));
      final grew = asList(d['messages']).length != asList(_d?['messages']).length;
      if (mounted) setState(() { _d = d; _error = null; });
      if (grew) _toEnd();
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    }
  }

  void _toEnd() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });

  Future<void> _send() async {
    final b = _c.text.trim();
    if (b.isEmpty || _busy) return;
    setState(() => _busy = true);
    final ok = await run(context, () async {
      final d = asMap(await sb.rpc('mk_merchant_reply', params: {'p_id': widget.id, 'p_body': b}));
      if (mounted) setState(() => _d = d);
    });
    if (ok) { _c.clear(); _toEnd(); }
    if (mounted) setState(() => _busy = false);
  }

  Widget _bubble(Map<String, dynamic> m) {
    final role = '${m['role']}';
    final mine = role != 'client';
    final ai = role == 'ai';
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        constraints: const BoxConstraints(maxWidth: 520),
        decoration: BoxDecoration(
          color: ai ? const Color(0xFFF3EEFD) : mine ? cNavy : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: ai ? Border.all(color: const Color(0xFF6D3BD8).withValues(alpha: .35)) : null,
          boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 3, offset: Offset(0, 1))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (ai) Text('✦ ${t('sq_ai')}', style: const TextStyle(color: Color(0xFF6D3BD8), fontSize: 11.5, fontWeight: FontWeight.w800)),
          Text('${m['body']}', style: TextStyle(color: mine && !ai ? Colors.white : cNavy, height: 1.35)),
          if (ai && m['handoff'] == true)
            Padding(padding: const EdgeInsets.only(top: 4), child: Text('→ ${t('sq_handoff')}', style: const TextStyle(color: cOrange, fontSize: 12, fontWeight: FontWeight.w700))),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final msgs = asList(_d?['messages']);
    final prod = asMap(_d?['product']);
    return Scaffold(
      appBar: AppBar(title: Text(widget.name)),
      body: Column(children: [
        if (prod.isNotEmpty)
          Container(
            color: cSoft,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(children: [
              NetImage(prod['image'] as String?, width: 36, height: 36),
              const SizedBox(width: 10),
              Expanded(child: Text(tf('sq_about', {'name': prod['name']}), style: const TextStyle(fontWeight: FontWeight.w700))),
              Text(money(prod['price'])),
            ]),
          ),
        Expanded(
          child: _d == null
              ? (_error != null ? EmptyState(_error!) : const Center(child: CircularProgressIndicator()))
              : ListView(controller: _scroll, padding: const EdgeInsets.all(12), children: [for (final m in msgs) _bubble(m)]),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            decoration: const BoxDecoration(color: Colors.white, border: Border(top: BorderSide(color: Color(0x14000000)))),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(t('sq_no_phone'), style: const TextStyle(color: cMuted, fontSize: 11.5)),
              const SizedBox(height: 6),
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: TextField(
                    controller: _c,
                    minLines: 1,
                    maxLines: 5,
                    maxLength: 2000,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(hintText: t('sq_reply'), counterText: '', isDense: true, border: OutlineInputBorder(borderRadius: BorderRadius.circular(14))),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _busy ? null : _send,
                  icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded),
                ),
              ]),
            ]),
          ),
        ),
      ]),
    );
  }
}
