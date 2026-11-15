import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../bookings/bookings_common.dart';
import '../geo/geo_repo.dart';
import '../requests/requests_common.dart';
import '../reviews/reviews_common.dart';
import 'chat_repo.dart';

/// Ouvre la conversation d'une demande avec un professionnel puis affiche le chat.
Future<void> openChat(BuildContext context, String requestId, String proId, String title) async {
  try {
    final id = await ChatRepo.open(requestId, proId);
    if (!context.mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(conversationId: id, title: title)));
  } catch (e) {
    if (context.mounted) showMsg(context, rpcErrMsg(e), error: true);
  }
}

// C35 / P21 — Conversation (temps réel)
class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String title;
  const ChatScreen({super.key, required this.conversationId, required this.title});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final String _uid = supabase.auth.currentUser!.id;
  final _ctrl = TextEditingController();
  late final Stream<List<Map<String, dynamic>>> _stream = supabase
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', widget.conversationId)
      .order('created_at', ascending: false);
  String? _marked;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ChatRepo.markRead(widget.conversationId);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send({String? attachment}) async {
    final text = _ctrl.text.trim();
    if (text.isEmpty && attachment == null) return;
    setState(() => _busy = true);
    try {
      await ChatRepo.send(widget.conversationId, body: text.isEmpty ? null : text, attachment: attachment);
      _ctrl.clear();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendPhoto() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
    if (res == null || res.files.isEmpty) return;
    final f = res.files.first;
    final bytes = f.bytes;
    final ext = (f.extension ?? '').toLowerCase();
    if (!mounted) return;
    if (bytes == null || !['jpg', 'jpeg', 'png', 'webp'].contains(ext)) {
      showMsg(context, tr('photo_formats'), error: true);
      return;
    }
    if (bytes.length > 5 * 1024 * 1024) {
      showMsg(context, tr('photo_too_big'), error: true);
      return;
    }
    final mime = ext == 'png' ? 'image/png' : (ext == 'webp' ? 'image/webp' : 'image/jpeg');
    final path = '${widget.conversationId}/${DateTime.now().millisecondsSinceEpoch}.$ext';
    setState(() => _busy = true);
    try {
      await supabase.storage.from('chat-files').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
      await _send(attachment: path);
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Text(widget.title.isEmpty ? tr('messages') : widget.title),
          actions: [IconButton(tooltip: tr('report'), icon: const Icon(Icons.flag_outlined), onPressed: () => showReportDialog(context, type: 'conversation', targetId: widget.conversationId))],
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
                  if (msgs.isNotEmpty && msgs.first['sender_id'] != _uid && _marked != msgs.first['id']) {
                    _marked = msgs.first['id'] as String;
                    WidgetsBinding.instance.addPostFrameCallback((_) => ChatRepo.markRead(widget.conversationId));
                  }
                  return ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(12),
                    itemCount: msgs.length,
                    itemBuilder: (_, i) => _Bubble(msg: msgs[i], mine: msgs[i]['sender_id'] == _uid),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(children: [
                IconButton(icon: const Icon(Icons.add_a_photo_outlined, color: AppColors.primary), onPressed: _busy ? null : _sendPhoto),
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(hintText: tr('type_message')),
                  ),
                ),
                IconButton(icon: const Icon(Icons.send, color: AppColors.primary), onPressed: _busy ? null : () => _send()),
              ]),
            ),
          ]),
        ),
      );
}

class _Bubble extends StatelessWidget {
  final Map<String, dynamic> msg;
  final bool mine;
  const _Bubble({required this.msg, required this.mine});

  @override
  Widget build(BuildContext context) {
    final body = (msg['body'] as String?) ?? '';
    final photo = msg['attachment_path'] as String?;
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: Container(
        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: mine ? AppColors.primary : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: mine ? null : Border.all(color: const Color(0xFFE3E8EF)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          if (photo != null) _ChatPhoto(path: photo),
          if (body.isNotEmpty) Padding(padding: EdgeInsets.only(top: photo == null ? 0 : 6), child: Text(body, style: TextStyle(color: mine ? Colors.white : AppColors.text))),
          const SizedBox(height: 2),
          Text(fmtDateTime(msg['created_at'] as String?), style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : AppColors.textSecondary)),
        ]),
      ),
    );
  }
}

class _ChatPhoto extends StatelessWidget {
  final String path;
  const _ChatPhoto({required this.path});
  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: supabase.storage.from('chat-files').createSignedUrl(path, 3600),
        builder: (_, s) {
          final url = s.data;
          if (url == null) return const SizedBox(width: 160, height: 120, child: ColoredBox(color: Color(0xFFE3E8EF)));
          return InkWell(
            onTap: () => showDialog<void>(context: context, builder: (_) => Dialog(child: Image.network(url, fit: BoxFit.contain))),
            child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.network(url, width: 180, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const Icon(Icons.broken_image_outlined))),
          );
        },
      );
}

// Liste des conversations
class ConversationsScreen extends StatefulWidget {
  const ConversationsScreen({super.key});
  @override
  State<ConversationsScreen> createState() => _ConversationsScreenState();
}

class _ConversationsScreenState extends State<ConversationsScreen> {
  List<DbRow>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await ChatRepo.conversations();
      if (mounted) setState(() { _items = data; _failed = false; });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bar = AppBar(title: Text(tr('messages')));
    if (_failed) return Scaffold(appBar: bar, body: Center(child: FilledButton(onPressed: _load, child: Text(tr('retry')))));
    final items = _items;
    if (items == null) return Scaffold(appBar: bar, body: const Center(child: CircularProgressIndicator()));
    return Scaffold(
      appBar: bar,
      body: RefreshIndicator(
        onRefresh: _load,
        child: items.isEmpty
            ? ListView(children: [SizedBox(height: 360, child: EmptyState(icon: Icons.chat_bubble_outline, message: tr('no_conversations')))])
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final c = items[i];
                  final unread = (c['unread'] as num).toInt();
                  final name = (c['other_name'] as String).isEmpty ? tr('client') : c['other_name'] as String;
                  final last = c['last_photo'] == true && ((c['last_body'] as String?) ?? '').isEmpty ? tr('photo') : (c['last_body'] as String? ?? '');
                  return Container(
                    decoration: cardBox(),
                    child: ListTile(
                      title: Text('$name · ${c['request_number']}', style: TextStyle(fontWeight: unread > 0 ? FontWeight.w800 : FontWeight.w600)),
                      subtitle: Text(last, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: unread > 0 ? CircleAvatar(radius: 11, backgroundColor: AppColors.primary, child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 11))) : null,
                      onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => ChatScreen(conversationId: c['id'] as String, title: name)));
                        _load();
                      },
                    ),
                  );
                },
              ),
      ),
    );
  }
}
