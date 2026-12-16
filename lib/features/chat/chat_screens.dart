import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import '../../core/acting_shop.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/notifier.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../requests/requests_common.dart';
import '../reviews/reviews_common.dart';
import 'chat_repo.dart';
import '../commerce/commerce_orders.dart' show CommerceChatScreen;
import '../drivers/drivers.dart' show DeliveryChatScreen;
import '../calls/call_history.dart' show CallHistoryScreen;
import 'lena_chat.dart' show LenaChatScreen;
import '../../core/image_shrink.dart';
import '../../core/glass.dart';

/// Ouvre la conversation d'une demande avec un professionnel puis affiche le chat.
Future<void> openChat(BuildContext context, String requestId, String proId, String title) async {
  try {
    final id = await ChatRepo.open(requestId, proId);
    if (!context.mounted) return;
    Navigator.push(context, LenaRoute(builder: (_) => ChatScreen(conversationId: id, title: title)));
  } catch (e) {
    if (context.mounted) showMsg(context, rpcErrMsg(e), error: true);
  }
}

// ----------------------------------------------------------------------------------------------
// Outils
// ----------------------------------------------------------------------------------------------
String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).toList();
  if (parts.isEmpty) return '?';
  return parts.map((w) => w.characters.first.toUpperCase()).join();
}

DateTime? _date(dynamic v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
String _two(int v) => v.toString().padLeft(2, '0');
String _hm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';
bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

String _dayLabel(DateTime d) {
  final now = DateTime.now();
  if (_sameDay(d, now)) return tr('today');
  if (_sameDay(d, now.subtract(const Duration(days: 1)))) return tr('yesterday');
  return '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

/// Heure courte pour la liste des conversations : « 14:05 », « Hier », « 12/11 ».
String _shortWhen(DateTime? d) {
  if (d == null) return '';
  final now = DateTime.now();
  if (_sameDay(d, now)) return _hm(d);
  if (_sameDay(d, now.subtract(const Duration(days: 1)))) return tr('yesterday');
  return '${_two(d.day)}/${_two(d.month)}';
}

class _Avatar extends StatelessWidget {
  final String name;
  final double radius;
  const _Avatar({required this.name, this.radius = 18});
  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: radius,
        backgroundColor: AppColors.primary,
        child: Text(_initials(name), style: TextStyle(color: AppColors.onPrimary, fontWeight: FontWeight.w800, fontSize: radius * 0.8)),
      );
}

// ----------------------------------------------------------------------------------------------
// C35 / P21 — Conversation (temps réel, style messagerie)
// ----------------------------------------------------------------------------------------------
class ChatScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_messages';

  final String conversationId;
  final String title;
  const ChatScreen({super.key, required this.conversationId, required this.title});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final String _uid = myUid;
  final _ctrl = TextEditingController();
  late final Stream<List<Map<String, dynamic>>> _stream = supabase
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', widget.conversationId)
      .order('created_at', ascending: false);
  RealtimeChannel? _room;
  String? _lastSeenId;
  DateTime? _otherRead;
  bool _otherTyping = false;
  Timer? _typingTimer;
  DateTime _lastTypingSent = DateTime.fromMillisecondsSinceEpoch(0);
  bool _busy = false;
  bool _hasText = false;

  @override
  void initState() {
    super.initState();
    InAppNotifier.i.activeConversation = widget.conversationId;
    _ctrl.addListener(_onTextChanged);
    _markRead();
    _refreshSeen();
    _joinRoom();
  }

  @override
  void dispose() {
    if (InAppNotifier.i.activeConversation == widget.conversationId) InAppNotifier.i.activeConversation = null;
    _typingTimer?.cancel();
    final r = _room;
    if (r != null) {
      supabase.removeChannel(r).catchError((_) => 'error');
    }
    _ctrl.removeListener(_onTextChanged);
    _ctrl.dispose();
    super.dispose();
  }

  /// Canal léger pour « en train d'écrire… » et « Vu » en direct.
  void _joinRoom() {
    try {
      _room = supabase
          .channel('chat-${widget.conversationId}')
          .onBroadcast(event: 'typing', callback: (m) => _onRoomEvent(m, typing: true))
          .onBroadcast(event: 'read', callback: (m) => _onRoomEvent(m, typing: false))
          .subscribe();
    } catch (_) {}
  }

  void _onRoomEvent(Map<String, dynamic> m, {required bool typing}) {
    final inner = m['payload'];
    final p = inner is Map ? inner : m;
    if (p['uid'] == _uid || !mounted) return;
    if (typing) {
      setState(() => _otherTyping = true);
      _typingTimer?.cancel();
      _typingTimer = Timer(const Duration(seconds: 4), () {
        if (mounted) setState(() => _otherTyping = false);
      });
    } else {
      setState(() => _otherRead = DateTime.now());
    }
  }

  void _broadcast(String event) {
    final r = _room;
    if (r == null) return;
    () async {
      try {
        await r.sendBroadcastMessage(event: event, payload: {'uid': _uid});
      } catch (_) {}
    }();
  }

  void _onTextChanged() {
    final has = _ctrl.text.trim().isNotEmpty;
    if (has != _hasText) setState(() => _hasText = has);
    if (has && DateTime.now().difference(_lastTypingSent).inSeconds >= 2) {
      _lastTypingSent = DateTime.now();
      _broadcast('typing');
    }
  }

  Future<void> _markRead() async {
    await ChatRepo.markRead(widget.conversationId);
    _broadcast('read');
  }

  Future<void> _refreshSeen() async {
    final v = await ChatRepo.otherReadAt(widget.conversationId);
    if (mounted && v != null) setState(() => _otherRead = v.toLocal());
  }

  Future<void> _send({String? attachment, String? text}) async {
    final body = (text ?? _ctrl.text).trim();
    if (body.isEmpty && attachment == null) return;
    tapFeedback();
    setState(() => _busy = true);
    if (text == null) _ctrl.clear();
    try {
      await ChatRepo.send(widget.conversationId, body: body.isEmpty ? null : body, attachment: attachment);
    } catch (e) {
      if (text == null && _ctrl.text.isEmpty) _ctrl.text = body;
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendPhoto() async {
    try {
      final res = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
        withData: true,
      );
      if (!mounted) return;
      if (res == null || res.files.isEmpty) return;
      final f = res.files.first;
      final bytes = f.bytes;
      final nameExtension = f.name.contains('.') ? f.name.split('.').last : '';
      final ext = (f.extension ?? nameExtension).toLowerCase();
      if (bytes == null || !['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
        showMsg(context, tr('photo_formats'), error: true);
        return;
      }
      if (bytes.length > 20 * 1024 * 1024) {
        showMsg(context, tr('photo_too_big'), error: true);
        return;
      }
      final mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
      final path = '${widget.conversationId}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      setState(() => _busy = true);
      final light = await shrinkForUpload(bytes, mime);
      await supabase.storage.from('chat-files').uploadBinary(path, light.$1, fileOptions: FileOptions(contentType: light.$2));
      await _send(attachment: path, text: '');
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onMessages(List<Map<String, dynamic>> msgs) {
    if (msgs.isEmpty) return;
    final newest = msgs.first;
    final id = newest['id'] as String?;
    if (id == null || id == _lastSeenId) return;
    _lastSeenId = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (newest['sender_id'] != _uid) {
        _markRead();
        if (mounted) setState(() => _otherTyping = false);
      } else {
        _refreshSeen();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.title.isEmpty ? tr('messages') : widget.title;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: GlassAppBar(
        titleSpacing: 0,
        title: Row(children: [
          _Avatar(name: name, radius: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _otherTyping
                    ? Text(tr('typing'), key: const ValueKey('t'), style: const TextStyle(fontSize: 12, color: AppColors.green, fontWeight: FontWeight.w600))
                    : const SizedBox(key: ValueKey('n'), height: 0),
              ),
            ]),
          ),
        ]),
        actions: [
          IconButton(tooltip: tr('report'), icon: const Icon(Icons.flag_outlined), onPressed: () => showReportDialog(context, type: 'conversation', targetId: widget.conversationId)),
          BlockMenuButton(conversationId: widget.conversationId, kind: 'quote'),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _stream,
              builder: (_, snap) {
                if (snap.hasError) return Center(child: Text(tr('error_generic')));
                final msgs = snap.data;
                if (msgs == null) return const Center(child: CircularProgressIndicator());
                _onMessages(msgs);
                if (msgs.isEmpty) {
                  return Center(
                    child: FadeSlideIn(
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        _Avatar(name: name, radius: 40),
                        const SizedBox(height: 12),
                        Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(tr('say_hello'), style: TextStyle(color: AppColors.textSecondary)),
                      ]),
                    ),
                  );
                }
                final extra = _otherTyping ? 1 : 0;
                return ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.fromLTRB(10, 12, 10, 8),
                  itemCount: msgs.length + extra,
                  itemBuilder: (_, index) {
                    if (_otherTyping && index == 0) return _TypingBubble(name: name);
                    final i = index - extra;
                    final m = msgs[i];
                    final mine = m['sender_id'] == _uid;
                    final at = _date(m['created_at']) ?? DateTime.now();
                    final older = i + 1 < msgs.length ? msgs[i + 1] : null;
                    final newer = i > 0 ? msgs[i - 1] : null;
                    final olderAt = older == null ? null : _date(older['created_at']);
                    final newerAt = newer == null ? null : _date(newer['created_at']);
                    final groupedWithOlder = older != null && older['sender_id'] == m['sender_id'] && olderAt != null && at.difference(olderAt).inMinutes < 5;
                    final groupedWithNewer = newer != null && newer['sender_id'] == m['sender_id'] && newerAt != null && newerAt.difference(at).inMinutes < 5;
                    final showDay = olderAt == null || !_sameDay(olderAt, at);
                    String? status;
                    if (mine && i == 0) {
                      final seen = _otherRead != null && !_otherRead!.isBefore(at);
                      status = seen ? tr('seen') : tr('sent');
                    }
                    final fresh = DateTime.now().difference(at).inSeconds.abs() < 6;
                    final bubble = _Bubble(
                      msg: m,
                      mine: mine,
                      at: at,
                      name: name,
                      first: !groupedWithOlder,
                      last: !groupedWithNewer,
                      status: status,
                    );
                    return Column(key: ValueKey(m['id']), children: [
                      if (showDay) _DayChip(label: _dayLabel(at)),
                      fresh ? FadeSlideIn(from: Offset(mine ? 30 : -30, 10), child: bubble) : bubble,
                    ]);
                  },
                );
              },
            ),
          ),
          _Composer(
            controller: _ctrl,
            busy: _busy,
            hasText: _hasText,
            onPhoto: _sendPhoto,
            onSend: () => _send(),
            onLike: () => _send(text: '👍'),
          ),
        ]),
      ),
    );
  }
}

class _DayChip extends StatelessWidget {
  final String label;
  const _DayChip({required this.label});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
      );
}

class _Bubble extends StatelessWidget {
  final Map<String, dynamic> msg;
  final bool mine;
  final DateTime at;
  final String name;
  final bool first;
  final bool last;
  final String? status;
  const _Bubble({required this.msg, required this.mine, required this.at, required this.name, required this.first, required this.last, this.status});

  @override
  Widget build(BuildContext context) {
    final body = (msg['body'] as String?) ?? '';
    final photo = msg['attachment_path'] as String?;
    final onlyEmoji = photo == null && body.runes.length <= 3 && RegExp(r'^[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\s]+$', unicode: true).hasMatch(body);
    const big = Radius.circular(20);
    const small = Radius.circular(5);
    final radius = BorderRadiusDirectional.only(
      topStart: mine ? big : (first ? big : small),
      bottomStart: mine ? big : (last ? big : small),
      topEnd: mine ? (first ? big : small) : big,
      bottomEnd: mine ? (last ? big : small) : big,
    );
    final maxW = MediaQuery.of(context).size.width * 0.72;
    Widget content;
    if (onlyEmoji) {
      content = Text(body, style: const TextStyle(fontSize: 40));
    } else {
      content = Container(
        constraints: BoxConstraints(maxWidth: maxW),
        padding: photo != null && body.isEmpty ? const EdgeInsets.all(3) : const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(color: mine ? AppColors.primary : AppColors.surface, borderRadius: radius),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (photo != null) ChatPhoto(path: photo),
          if (body.isNotEmpty)
            Padding(
              padding: EdgeInsets.only(top: photo == null ? 0 : 6),
              child: Text(body, style: TextStyle(color: mine ? AppColors.onPrimary : AppColors.text, fontSize: 16, height: 1.3)),
            ),
        ]),
      );
    }
    final bubble = GestureDetector(
      onLongPress: body.isEmpty
          ? null
          : () {
              Clipboard.setData(ClipboardData(text: body));
              HapticFeedback.mediumImpact();
              showMsg(context, tr('copied'));
            },
      child: Tooltip(message: _hm(at), child: content),
    );
    return Padding(
      padding: EdgeInsets.only(top: first ? 6 : 1.5, bottom: 1.5),
      child: Column(crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        Row(
          mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!mine) ...[
              last ? _Avatar(name: name, radius: 14) : const SizedBox(width: 28),
              const SizedBox(width: 8),
            ],
            Flexible(child: bubble),
          ],
        ),
        if (last)
          Padding(
            padding: EdgeInsetsDirectional.only(top: 3, start: mine ? 0 : 36, end: 4),
            child: Text(status == null ? _hm(at) : '${_hm(at)} · $status',
                style: TextStyle(fontSize: 11, color: status == tr('seen') ? AppColors.text : AppColors.textSecondary, fontWeight: status == null ? FontWeight.w400 : FontWeight.w600)),
          ),
      ]),
    );
  }
}

/// « … » animé pendant que l'autre personne écrit.
class _TypingBubble extends StatefulWidget {
  final String name;
  const _TypingBubble({required this.name});
  @override
  State<_TypingBubble> createState() => _TypingBubbleState();
}

class _TypingBubbleState extends State<_TypingBubble> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeSlideIn(
        from: const Offset(-20, 6),
        child: Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            _Avatar(name: widget.name, radius: 14),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(20)),
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
                  for (var k = 0; k < 3; k++) ...[
                    Transform.translate(
                      offset: Offset(0, -4 * _bounce((_c.value - k * 0.15) % 1)),
                      child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Color(0xFF8A8A8A), shape: BoxShape.circle)),
                    ),
                    if (k < 2) const SizedBox(width: 4),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      );

  double _bounce(double t) => t < 0.3 ? Curves.easeOut.transform(t / 0.3) : (t < 0.6 ? 1 - Curves.easeIn.transform((t - 0.3) / 0.3) : 0);
}

/// Barre de saisie : photo, champ arrondi, bouton envoyer (ou 👍 quand le champ est vide).
class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final bool busy;
  final bool hasText;
  final VoidCallback onPhoto;
  final VoidCallback onSend;
  final VoidCallback onLike;
  const _Composer({required this.controller, required this.busy, required this.hasText, required this.onPhoto, required this.onSend, required this.onLike});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(6, 6, 6, 8),
        decoration: BoxDecoration(color: AppColors.card, border: Border(top: BorderSide(color: AppColors.border))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Pressable(
            child: IconButton(
              tooltip: tr('photo'),
              icon: Icon(Icons.photo_camera_rounded, size: 26, color: AppColors.primary),
              onPressed: busy ? null : onPhoto,
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 5,
              // 1000 caractères maximum (aussi vérifié par le serveur)
              maxLength: 1000,
              buildCounter: (_, {required currentLength, required isFocused, maxLength}) =>
                  currentLength > 900 ? Text('$currentLength/1000', style: const TextStyle(fontSize: 11)) : null,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.newline,
              decoration: InputDecoration(
                hintText: tr('type_message'),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
              ),
            ),
          ),
          const SizedBox(width: 4),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: hasText
                ? Pressable(
                    key: const ValueKey('send'),
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: AppColors.onPrimary),
                        icon: const Icon(Icons.arrow_upward_rounded),
                        onPressed: busy ? null : onSend,
                      ),
                    ),
                  )
                : Pressable(
                    key: const ValueKey('like'),
                    scale: 0.8,
                    child: IconButton(
                      icon: const Text('👍', style: TextStyle(fontSize: 26)),
                      onPressed: busy ? null : onLike,
                    ),
                  ),
          ),
        ]),
      );
}

class ChatPhoto extends StatelessWidget {
  final String path;
  const ChatPhoto({required this.path});
  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: supabase.storage.from('chat-files').createSignedUrl(path, 3600),
        builder: (_, s) {
          final url = s.data;
          if (url == null) {
            return Container(width: 200, height: 150, decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(17)));
          }
          return GestureDetector(
            onTap: () => Navigator.push(
              context,
              LenaRoute(
                builder: (_) => Scaffold(
                  backgroundColor: Colors.black,
                  appBar: GlassAppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
                  body: Center(child: InteractiveViewer(child: Image.network(url, fit: BoxFit.contain))),
                ),
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(17),
              child: Image.network(url, width: 220, fit: BoxFit.cover, errorBuilder: (context, error, stack) => const Icon(Icons.image_outlined)),
            ),
          );
        },
      );
}

// ----------------------------------------------------------------------------------------------
// Liste des conversations
// ----------------------------------------------------------------------------------------------
class ConversationsScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_messages';

  const ConversationsScreen({super.key});
  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  List<DbRow>? _items;
  bool _failed = false;
  RealtimeChannel? _live;

  @override
  void initState() {
    super.initState();
    _load();
    // La liste se met à jour toute seule quand un nouveau message arrive.
    try {
      _live = supabase
          .channel('convs-${myUid}')
          .onPostgresChanges(event: PostgresChangeEvent.insert, schema: 'public', table: 'messages', callback: (_) => _load())
          .subscribe();
    } catch (_) {}
  }

  @override
  void dispose() {
    final l = _live;
    if (l != null) supabase.removeChannel(l).catchError((_) => 'error');
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await ChatRepo.allConversations();
      if (mounted) setState(() { _items = data; _failed = false; });
    } catch (_) {
      if (mounted && _items == null) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = GlassAppBar(title: Text(tr('messages')));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    final items = _items;
    if (items == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    // En haut : mes appels (gratuits) ; puis toutes les discussions
    final callsTile = ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
      leading: const CircleAvatar(
          radius: 28, backgroundColor: Color(0xFF16A34A), child: Icon(Icons.call_rounded, color: Colors.white)),
      title: Text(tr('calls_title'), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      subtitle: Text(tr('calls_sub'), maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary),
      onTap: () => Navigator.push(context, LenaRoute(builder: (_) => const CallHistoryScreen())),
    );
    return Scaffold(
      appBar: bar,
      backgroundColor: AppColors.bg,
      body: RefreshIndicator(
        onRefresh: _load,
        child: items.isEmpty
            ? ListView(children: [callsTile, SizedBox(height: 360, child: EmptyState(icon: Icons.chat_bubble_outline, message: tr('no_conversations')))])
            : ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemCount: items.length + 1,
                itemBuilder: (_, index) {
                  if (index == 0) return callsTile;
                  final i = index - 1;
                  final c = items[i];
                  final unread = (c['unread'] as num? ?? 0).toInt();
                  final kind = '${c['kind']}';
                  final rawName = (c['other_name'] as String? ?? '');
                  final name = kind == 'lena' ? tr('lc_title') : (rawName.isEmpty ? tr(kind == 'delivery' ? 'od_driver' : 'client') : rawName);
                  final tag = switch (kind) { 'shop' => '🛍️ ', 'delivery' => '🛵 ', 'lena' => '💙 ', _ => '🛠️ ' };
                  final lastBody = (c['last_body'] as String?) ?? '';
                  final last = c['last_photo'] == true && lastBody.isEmpty ? '📷 ${tr('photo')}' : lastBody;
                  final when = _shortWhen(_date(c['last_at']));
                  final bold = unread > 0;
                  return FadeSlideIn(
                    delayMs: (i * 40).clamp(0, 400),
                    child: InkWell(
                      onTap: () async {
                        tapFeedback();
                        await Navigator.push(
                            context,
                            LenaRoute(
                                builder: (_) => switch (kind) {
                                      'shop' => CommerceChatScreen(conversationId: c['id'] as String, title: name),
                                      'delivery' => DeliveryChatScreen(jobId: c['id'] as String, title: name),
                                      'lena' => const LenaChatScreen(),
                                      _ => ChatScreen(conversationId: c['id'] as String, title: name),
                                    }));
                        _load();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(children: [
                          _Avatar(name: name, radius: 28),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 16, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
                              const SizedBox(height: 3),
                              Row(children: [
                                Flexible(
                                  child: Text('$tag${last.isEmpty ? (kind == 'delivery' || kind == 'lena' ? '' : '${c['subtitle'] ?? ''}') : last}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: bold ? AppColors.text : AppColors.textSecondary, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
                                ),
                                if (when.isNotEmpty) Text('  ·  $when', style: TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                              ]),
                            ]),
                          ),
                          if (bold)
                            Container(
                              margin: const EdgeInsetsDirectional.only(start: 8),
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(12)),
                              child: Text('$unread', style: TextStyle(color: AppColors.onPrimary, fontSize: 12, fontWeight: FontWeight.w800)),
                            ),
                        ]),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}


/// Menu « ⋮ » d'une discussion : bloquer / débloquer l'autre personne.
class BlockMenuButton extends StatefulWidget {
  final String conversationId;
  final String kind;
  const BlockMenuButton({super.key, required this.conversationId, required this.kind});
  @override
  State<BlockMenuButton> createState() => _BlockMenuButtonState();
}

class _BlockMenuButtonState extends State<BlockMenuButton> {
  bool _blocked = false;

  @override
  void initState() {
    super.initState();
    ChatRepo.blockState(widget.conversationId, widget.kind).then((s) {
      if (mounted) setState(() => _blocked = s['blocked_by_me'] == true);
    }).catchError((_) {});
  }

  Future<void> _toggle() async {
    if (!_blocked) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(tr('block_q')),
          content: Text(tr('block_sub')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(tr('block'))),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      final r = await ChatRepo.toggleBlock(widget.conversationId, widget.kind);
      if (!mounted) return;
      setState(() => _blocked = r);
      showMsg(context, tr(r ? 'blocked_msg' : 'unblocked_msg'));
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
        onSelected: (_) => _toggle(),
        itemBuilder: (_) => [
          PopupMenuItem(
            value: 'block',
            child: Row(children: [
              Icon(_blocked ? Icons.lock_open_rounded : Icons.block_rounded, color: _blocked ? null : AppColors.error),
              const SizedBox(width: 10),
              Text(tr(_blocked ? 'unblock' : 'block')),
            ]),
          ),
        ],
      );
}
