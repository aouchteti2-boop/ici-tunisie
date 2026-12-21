// Lot 4 : discussion par commande, notifications téléphone, bannières d'accueil, guide des tailles.
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core.dart';
import 'launch.dart' show appVisible;
import 'i18n.dart';

// ================================================================ Discussion client ↔ commerçant
class OrderChat extends StatefulWidget {
  final String orderId, title;
  const OrderChat({super.key, required this.orderId, required this.title});
  @override
  State<OrderChat> createState() => _OrderChatState();
}

class _OrderChatState extends State<OrderChat> with AutoReload {
  final _c = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>> _msgs = [];
  bool _loading = true, _sending = false;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 60), (_) { if (appVisible) _load(); }); // secours : les messages arrivent par notification
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  @override
  void onEvent(Map<String, dynamic> n) {
    if ('${asMap(n['data'])['order_id']}' == widget.orderId) _load();
  }

  Future<void> _load() async {
    try {
      final l = asList(await sb.rpc('mk_messages', params: {'p_order': widget.orderId}));
      if (!mounted) return;
      final grew = l.length != _msgs.length;
      setState(() {
        _msgs = l;
        _loading = false;
      });
      if (grew) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        toast(context, errText(e), error: true);
      }
    }
  }

  Future<void> _send({String? image}) async {
    final text = _c.text.trim();
    if (text.isEmpty && image == null) return;
    setState(() => _sending = true);
    final ok = await run(context, () => sb.rpc('mk_message_send', params: {'p_order': widget.orderId, 'p_body': text, 'p_image': image}));
    if (!mounted) return;
    setState(() => _sending = false);
    if (ok) {
      _c.clear();
      _load();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.title)),
        body: Column(children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _msgs.isEmpty
                    ? EmptyState(t('chat_empty'), icon: Icons.chat_bubble_outline_rounded)
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.all(14),
                        itemCount: _msgs.length,
                        itemBuilder: (_, i) {
                          final m = _msgs[i];
                          final mine = m['mine'] == true;
                          return Align(
                            alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                            child: Container(
                              constraints: const BoxConstraints(maxWidth: 320),
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: mine ? cBlue : Theme.of(context).colorScheme.surface,
                                borderRadius: BorderRadius.only(
                                  topLeft: const Radius.circular(16), topRight: const Radius.circular(16),
                                  bottomLeft: Radius.circular(mine ? 16 : 4), bottomRight: Radius.circular(mine ? 4 : 16)),
                              ),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                if (!mine) Text(t(m['role'] == 'client' ? 'customer' : m['role'] == 'admin' ? 'space_admin' : 'merchant'),
                                    style: const TextStyle(color: cOrange, fontSize: 11, fontWeight: FontWeight.w800)),
                                if (m['image'] != null)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: GestureDetector(
                                      onTap: () => openUrl(publicUrl('${m['image']}')),
                                      child: NetImage('${m['image']}', width: 220, height: 220, radius: 12),
                                    ),
                                  ),
                                if ('${m['body'] ?? ''}'.isNotEmpty) Text('${m['body']}', style: TextStyle(color: mine ? Colors.white : null)),
                                const SizedBox(height: 2),
                                Text(when(m['at']).split(' ').last, style: TextStyle(fontSize: 10, color: mine ? const Color(0xCCFFFFFF) : cMuted)),
                              ]),
                            ),
                          );
                        },
                      ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Row(children: [
                IconButton(tooltip: t('tt_photo'), 
                  onPressed: _sending
                      ? null
                      : () async {
                          final p = await pickAndUpload(context);
                          if (p != null) _send(image: p);
                        },
                  icon: const Icon(Icons.photo_camera_outlined, color: cBlue),
                ),
                Expanded(
                  child: TextField(
                    controller: _c,
                    minLines: 1,
                    maxLines: 4,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(hintText: t('chat_hint'), isDense: true),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filled(onPressed: _sending ? null : () => _send(), icon: const Icon(Icons.send_rounded)),
              ]),
            ),
          ),
        ]),
      );
}

// ================================================================ Notifications téléphone (Firebase)
class MarketPush {
  static final i = MarketPush();
  static const _apiKey = String.fromEnvironment('FIREBASE_WEB_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_WEB_APP_ID');
  static const _androidAppId = String.fromEnvironment('FIREBASE_MARKET_ANDROID_APP_ID');
  static const _androidKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _sender = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const _project = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const _vapid = String.fromEnvironment('FIREBASE_VAPID_KEY');
  final state = ValueNotifier<String>('off'); // off | on | denied | unsupported
  bool _listening = false;

  bool get available => kIsWeb
      ? _apiKey.isNotEmpty && _appId.isNotEmpty && _sender.isNotEmpty && _project.isNotEmpty && _vapid.isNotEmpty
      : _androidAppId.isNotEmpty && _androidKey.isNotEmpty && _sender.isNotEmpty && _project.isNotEmpty;

  Future<bool> _init() async {
    if (!available) {
      state.value = 'unsupported';
      return false;
    }
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
          options: FirebaseOptions(apiKey: kIsWeb ? _apiKey : _androidKey, appId: kIsWeb ? _appId : _androidAppId, messagingSenderId: _sender, projectId: _project));
    }
    if (kIsWeb && !await FirebaseMessaging.instance.isSupported()) {
      state.value = 'unsupported';
      return false;
    }
    return true;
  }

  /// Au démarrage : si l'autorisation est déjà donnée, on enregistre ce téléphone sans rien demander.
  Future<void> resume() async {
    try {
      if (!AppState.i.signedIn || (await SharedPreferences.getInstance()).getBool('mk_push_on') != true) return;
      if (!await _init()) return;
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      if (s.authorizationStatus == AuthorizationStatus.authorized) await _register();
    } catch (e, st) { logError(e, 'feat4', st); }
  }

  /// Bouton « Activer les notifications »
  Future<String> enable() async {
    try {
      if (!await _init()) return state.value;
      final p = await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      if (p.authorizationStatus != AuthorizationStatus.authorized && p.authorizationStatus != AuthorizationStatus.provisional) {
        state.value = 'denied';
        return 'denied';
      }
      await _register();
      (await SharedPreferences.getInstance()).setBool('mk_push_on', true);
      return state.value;
    } catch (e) {
      state.value = 'unsupported';
      return '$e';
    }
  }

  Future<void> _register() async {
    final tk = await FirebaseMessaging.instance.getToken(vapidKey: kIsWeb ? _vapid : null);
    if (tk == null) return;
    await sb.rpc('mk_push_token_save', params: {'p_token': tk, 'p_platform': kIsWeb ? 'web' : 'android'});
    state.value = 'on';
    if (!_listening) {
      _listening = true;
      FirebaseMessaging.instance.onTokenRefresh.listen((x) => sb.rpc('mk_push_token_save', params: {'p_token': x, 'p_platform': kIsWeb ? 'web' : 'android'}));
    }
  }
}

class PushTile extends StatelessWidget {
  const PushTile({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: MarketPush.i.state,
        builder: (_, st, __) => ListTile(
          leading: Icon(st == 'on' ? Icons.notifications_active_rounded : Icons.notifications_off_outlined, color: st == 'on' ? cGreen : cOrange),
          title: Text(t('push_title')),
          subtitle: Text(t('push_$st')),
          trailing: st == 'on'
              ? const Icon(Icons.check_circle_rounded, color: cGreen)
              : FilledButton.tonal(
                  onPressed: () async {
                    final r = await MarketPush.i.enable();
                    if (context.mounted && r != 'on') toast(context, t('push_${const ['denied', 'unsupported'].contains(r) ? r : 'unsupported'}'), error: true);
                  },
                  child: Text(t('enable')),
                ),
        ),
      );
}

// ================================================================ Bannières d'accueil
class BannerCarousel extends StatefulWidget {
  final void Function(Map<String, dynamic>) onTap;
  const BannerCarousel({super.key, required this.onTap});
  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  List<Map<String, dynamic>> _b = [];
  final _pc = PageController();
  int _i = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    sb.rpc('mk_banners').then((v) {
      if (!mounted) return;
      setState(() => _b = asList(v));
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (_b.length > 1 && _pc.hasClients) _pc.animateToPage((_i + 1) % _b.length, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
      });
    }).catchError((_) => null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Color _col(String? h) {
    final v = int.tryParse('${h ?? ''}'.replaceAll('#', ''), radix: 16);
    return v == null ? cBlue : Color(0xFF000000 | v);
  }

  @override
  Widget build(BuildContext context) {
    if (_b.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(children: [
        SizedBox(
          height: 150,
          child: PageView.builder(
            controller: _pc,
            itemCount: _b.length,
            onPageChanged: (i) => setState(() => _i = i),
            itemBuilder: (_, i) {
              final b = _b[i];
              final c = _col(b['color'] as String?);
              return GestureDetector(
                onTap: () => widget.onTap(b),
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: LinearGradient(colors: [c, Color.lerp(c, Colors.black, .25)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  ),
                  child: Stack(fit: StackFit.expand, children: [
                    if (b['image'] != null) Opacity(opacity: .35, child: NetImage('${b['image']}', radius: 0)),
                    Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('${b['title']}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 22)),
                        if ('${b['subtitle'] ?? ''}'.isNotEmpty)
                          Text('${b['subtitle']}', style: const TextStyle(color: Color(0xE6FFFFFF), fontSize: 14), maxLines: 2),
                        if (b['link_type'] != 'none') ...[
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)),
                            child: Text(t('discover'), style: TextStyle(color: c, fontWeight: FontWeight.w900)),
                          ),
                        ],
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
        if (_b.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < _b.length; i++)
                AnimatedContainer(duration: const Duration(milliseconds: 250), width: i == _i ? 18 : 6, height: 6, margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(color: i == _i ? cOrange : cLine, borderRadius: BorderRadius.circular(9))),
            ]),
          ),
      ]),
    );
  }
}

class AdminBanners extends StatefulWidget {
  const AdminBanners({super.key});
  @override
  State<AdminBanners> createState() => _AdminBannersState();
}

class _AdminBannersState extends State<AdminBanners> {
  late Future<List<Map<String, dynamic>>> _f = sb.rpc('mk_admin_banners').then(asList);
  void _reload() => setState(() => _f = sb.rpc('mk_admin_banners').then(asList));

  Future<void> _edit([Map<String, dynamic>? b]) async {
    final title = TextEditingController(text: '${b?['title'] ?? ''}');
    final sub = TextEditingController(text: '${b?['subtitle'] ?? ''}');
    final value = TextEditingController(text: '${b?['link_value'] ?? ''}');
    final sort = TextEditingController(text: '${b?['sort'] ?? 0}');
    final days = TextEditingController(text: '-1');
    var color = '${b?['color'] ?? '#1565D8'}', link = '${b?['link_type'] ?? 'none'}';
    String? image = b?['image'] as String?;
    var active = b?['active'] != false;
    const colors = ['#1565D8', '#F2551D', '#0B1F3A', '#16A34A', '#7C3AED', '#DC2626'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => StatefulBuilder(
        builder: (d, set) => AlertDialog(
          title: Text(t('banner')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              TextField(controller: title, decoration: InputDecoration(labelText: t('banner_title'))),
              TextField(controller: sub, decoration: InputDecoration(labelText: t('banner_sub'))),
              const SizedBox(height: 10),
              Wrap(spacing: 8, children: [
                for (final c in colors)
                  GestureDetector(
                    onTap: () => set(() => color = c),
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: Color(0xFF000000 | int.parse(c.substring(1), radix: 16)),
                      child: color == c ? const Icon(Icons.check, color: Colors.white, size: 16) : null,
                    ),
                  ),
              ]),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () async {
                  final p = await pickAndUpload(d);
                  if (p != null) set(() => image = p);
                },
                icon: Icon(image == null ? Icons.add_photo_alternate_outlined : Icons.check_rounded),
                label: Text(t('banner_image')),
              ),
              DropdownButtonFormField<String>(
                initialValue: link,
                decoration: InputDecoration(labelText: t('banner_link')),
                items: [for (final k in const ['none', 'search', 'category', 'store', 'product', 'url']) DropdownMenuItem(value: k, child: Text(t('bl_$k')))],
                onChanged: (v) => set(() => link = v ?? 'none'),
              ),
              if (link != 'none') TextField(controller: value, decoration: InputDecoration(labelText: t('bl_value_$link'))),
              TextField(controller: sort, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('banner_order'))),
              TextField(controller: days, keyboardType: TextInputType.number, decoration: InputDecoration(labelText: t('banner_days'))),
              SwitchListTile(contentPadding: EdgeInsets.zero, value: active, onChanged: (v) => set(() => active = v), title: Text(t('m_active'))),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(d, true), child: Text(t('save'))),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    if (await run(context, () => sb.rpc('mk_admin_banner_save', params: {
          'p_id': b?['id'], 'p_title': title.text.trim(), 'p_subtitle': sub.text.trim(), 'p_image': image, 'p_color': color,
          'p_link_type': link, 'p_link_value': value.text.trim(), 'p_sort': int.tryParse(sort.text) ?? 0, 'p_active': active,
          'p_days': int.tryParse(days.text) ?? -1,
        }), done: t('saved'))) {
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(onPressed: _edit, icon: const Icon(Icons.add), label: Text(t('banner'))),
        body: FutureBuilder(
          future: _f,
          builder: (_, s) {
            if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (s.hasError) return EmptyState(errText(s.error!));
            final l = s.data ?? [];
            if (l.isEmpty) return EmptyState(t('empty'), icon: Icons.view_carousel_outlined);
            return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), children: [
              for (final b in l)
                Box(padding: const EdgeInsets.all(8), children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(backgroundColor: Color(0xFF000000 | (int.tryParse('${b['color']}'.replaceAll('#', ''), radix: 16) ?? 0x1565D8))),
                    title: Text('${b['title']}', style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('${t('bl_${b['link_type']}')}${b['link_value'] != null ? ' · ${b['link_value']}' : ''}${b['active'] == true ? '' : ' · ⏸'}'),
                    trailing: IconButton(tooltip: t('tt_pause'), 
                      icon: const Icon(Icons.pause_circle_outline),
                      onPressed: () async {
                        if (await run(context, () => sb.rpc('mk_admin_banner_delete', params: {'p_id': b['id']}))) _reload();
                      },
                    ),
                    onTap: () => _edit(b),
                  ),
                ]),
            ]);
          },
        ),
      );
}

// ================================================================ Guide des tailles
void showSizeGuide(BuildContext context, String guide) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Icon(Icons.straighten_rounded, color: cBlue),
              const SizedBox(width: 8),
              Text(t('size_guide'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            ]),
            const SizedBox(height: 12),
            _SizeTable(guide),
          ]),
        ),
      ),
    );

/// Le guide est un texte : chaque ligne « Taille : mesures » devient une ligne du tableau.
class _SizeTable extends StatelessWidget {
  final String guide;
  const _SizeTable(this.guide);
  @override
  Widget build(BuildContext context) {
    final rows = guide.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .6),
      child: SingleChildScrollView(
        child: Column(children: [
          for (var i = 0; i < rows.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              color: i.isEven ? cSoft.withValues(alpha: .6) : null,
              child: rows[i].contains(':')
                  ? Row(children: [
                      SizedBox(width: 90, child: Text(rows[i].substring(0, rows[i].indexOf(':')).trim(), style: const TextStyle(fontWeight: FontWeight.w900))),
                      Expanded(child: Text(rows[i].substring(rows[i].indexOf(':') + 1).trim())),
                    ])
                  : Align(alignment: AlignmentDirectional.centerStart, child: Text(rows[i])),
            ),
        ]),
      ),
    );
  }
}
