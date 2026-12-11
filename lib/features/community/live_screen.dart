import 'package:ici_tunisie/core/lena_route.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart' show tapFeedback;
import '../../core/art.dart';
import '../../core/glass.dart' show brandGradient, GlassAppBar;
import '../drivers/drivers.dart' show DriversScreen;
import '../../core/theme.dart';
import '../commerce/product_asks.dart' show ProductAskScreen;
import '../plus/daily.dart' show DailyScreen;
import '../plus/my_prefs.dart' show InterestsScreen;
import '../requests/sos_screen.dart' show SosScreen;
import '../../core/widgets.dart';
import '../geo/geo_picker.dart' show LocationChip;
import '../geo/location_controller.dart';
import '../plus/saves.dart' show SavesRepo;
import '../plus/houmti_plus.dart' show ProNowFlashCard;
import '../pro/pro_screens.dart' show ensureProRow;
import '../promos/promos.dart' show MyPromosTab, PromosTab;
import '../search/search_screens.dart' show FavoritesTab;
import '../pro/pro_extras.dart' show publicPhotoUrl, pickAndUploadProPhoto, removeProPhotoQuietly;
import '../requests/requests_common.dart' show rpcErrMsg;
import '../reviews/reviews_common.dart' show showReportDialog;
import '../search/favorites_controller.dart';
import '../search/pro_profile_screen.dart';

/// Houmti Live : le fil du quartier. Seuls les commerçants et pros validés publient ;
/// tout le monde aime, commente, enregistre, suit et signale.

const liveKinds = ['announcement', 'promotion', 'opening', 'availability', 'event', 'sale', 'info', 'alert', 'other'];

String liveKindEmoji(String k) => switch (k) {
      'announcement' => '📣',
      'promotion' => '🔥',
      'opening' => '🎉',
      'availability' => '🔴',
      'event' => '📅',
      'sale' => '🏷️',
      'info' => 'ℹ️',
      'alert' => '⚠️',
      _ => '💬',
    };

String liveKindLabel(String k) => '${liveKindEmoji(k)} ${tr(liveKinds.contains(k) ? 'lk_$k' : 'lk_other')}';

String _ago(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return tr('ago_now');
  if (diff.inMinutes < 60) return '${tr('ago_prefix')} ${diff.inMinutes} min';
  if (diff.inHours < 24) return '${tr('ago_prefix')} ${diff.inHours} h';
  if (diff.inDays < 7) return '${tr('ago_prefix')} ${diff.inDays} ${tr('rem_days')}';
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

Map<String, dynamic> _row(dynamic e) => Map<String, dynamic>.from(e as Map);

// ============================================================ Nouveautés (pastille sur l'onglet)
/// Nombre de publications de ma 7ouma depuis ma dernière visite de Houmti Live.
class LiveUnread extends ValueNotifier<int> {
  LiveUnread._() : super(0);
  static final LiveUnread i = LiveUnread._();
  Timer? _timer;

  void start() {
    _timer ??= Timer.periodic(const Duration(minutes: 2), (_) => refresh());
    LocationController.i.removeListener(refresh);
    LocationController.i.addListener(refresh);
    refresh();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    LocationController.i.removeListener(refresh);
  }

  Future<void> refresh() async {
    try {
      final p = await SharedPreferences.getInstance();
      final seen = DateTime.tryParse(p.getString('live_seen_at') ?? '') ?? DateTime.now().subtract(const Duration(days: 2));
      final loc = LocationController.i;
      final rows = await supabase.rpc('live_feed', params: {
        'p_scope': 'zone',
        'p_governorate': loc.governorateId,
        'p_delegation': loc.delegationId,
        'p_limit': 20,
      }) as List;
      value = rows.where((r) {
        final d = DateTime.tryParse('${(r as Map)['created_at']}');
        return r['mine'] != true && d != null && d.isAfter(seen);
      }).length;
    } catch (_) {}
  }

  Future<void> markSeen() async {
    value = 0;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('live_seen_at', DateTime.now().toUtc().toIso8601String());
    } catch (_) {}
  }
}

/// Icône de l'onglet « Live » avec la pastille des nouveautés.
class LiveTabIcon extends StatelessWidget {
  final bool selected;
  const LiveTabIcon({super.key, this.selected = false});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: LiveUnread.i,
        builder: (_, n, __) => Badge(
          isLabelVisible: n > 0,
          label: Text(n > 9 ? '9+' : '$n'),
          child: Icon(selected ? Icons.podcasts_rounded : Icons.podcasts_rounded),
        ),
      );
}

// ============================================================ Écran principal
class LiveScreen extends StatefulWidget {
  /// Compte commerçant / pro : bouton « Publier », onglets « Mes publications » et « Mes promos ».
  final bool isPro;

  /// Affiché comme onglet de l'accueil (sans titre ni retour).
  final bool embedded;

  /// Ouvrir directement les promos (client : « Promos », pro : « Mes promos »).
  final bool openPromos;
  const LiveScreen({super.key, this.isPro = false, this.embedded = false, this.openPromos = false});
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> with SingleTickerProviderStateMixin {
  String? _kind;
  int _tick = 0;
  late final TabController _tabs = TabController(
      length: 4, vsync: this, initialIndex: widget.openPromos ? (widget.isPro ? 3 : 2) : 0);

  /// Onglets « fil » (Ma 7ouma, Suivis, Mes publications) : filtres par type affichés
  bool get _onFeed => _tabs.index < (widget.isPro ? 3 : 2);
  bool get _onPromos => !_onFeed;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging && mounted) setState(() {});
    });
    LiveUnread.i.markSeen();
  }

  @override
  void dispose() {
    _tabs.dispose();
    LiveUnread.i.markSeen();
    super.dispose();
  }

  Future<void> _compose() async {
    final done = await Navigator.push<bool>(context, LenaRoute(builder: (_) => const LiveComposer()));
    if (done == true && mounted) setState(() => _tick++);
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      Tab(text: tr('live_tab_zone')),
      Tab(text: tr('live_tab_following')),
      if (widget.isPro) Tab(text: tr('live_tab_mine')),
      if (widget.isPro) Tab(text: tr('my_promos')),
      if (!widget.isPro) Tab(text: tr('promos_tab')),
      if (!widget.isPro) Tab(text: tr('favorites')),
    ];
    final bar = TabBar(
      controller: _tabs,
      tabs: tabs,
      isScrollable: tabs.length > 2,
      tabAlignment: tabs.length > 2 ? TabAlignment.start : null,
    );
    return Scaffold(
      appBar: widget.embedded
          ? GlassAppBar(automaticallyImplyLeading: false, toolbarHeight: 0, bottom: bar)
          : GlassAppBar(title: Text(tr('live_title')), bottom: bar),
      floatingActionButton: widget.isPro && !_onPromos
          ? FloatingActionButton.extended(
              backgroundColor: AppColors.accent,
              foregroundColor: AppColors.onAccent,
              onPressed: _compose,
              icon: const Icon(Icons.edit_rounded),
              label: Text(tr('live_publish')),
            )
          : null,
      body: Column(children: [
        if (!_onPromos)
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: ChoiceChip(
                    label: Text(tr('live_all')),
                    selected: _kind == null,
                    onSelected: (_) => setState(() => _kind = null),
                  ),
                ),
                for (final k in liveKinds)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      label: Text(liveKindLabel(k)),
                      selected: _kind == k,
                      onSelected: (_) => setState(() => _kind = _kind == k ? null : k),
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: TabBarView(controller: _tabs, children: [
            LiveFeed(
                key: ValueKey('zone$_kind$_tick'),
                scope: 'zone',
                kind: _kind,
                // Pro : « Je suis en ligne » et « Mes offres flash » en haut du Live
                top: widget.isPro ? const _ProLiveTools() : null),
            LiveFeed(key: ValueKey('following$_kind$_tick'), scope: 'following', kind: _kind),
            if (widget.isPro) LiveFeed(key: ValueKey('mine$_kind$_tick'), scope: 'mine', kind: _kind),
            if (widget.isPro) const MyPromosTab(),
            if (!widget.isPro) const PromosTab(),
            if (!widget.isPro) const FavoritesTab(),
          ]),
        ),
      ]),
    );
  }
}

// ============================================================ Outils du pro dans Live
/// « Je suis en ligne » + « Mes offres flash » (seulement quand le dossier est approuvé).
class _ProLiveTools extends StatefulWidget {
  const _ProLiveTools();
  @override
  State<_ProLiveTools> createState() => _ProLiveToolsState();
}

class _ProLiveToolsState extends State<_ProLiveTools> {
  bool _approved = false;

  @override
  void initState() {
    super.initState();
    ensureProRow().then((p) {
      if (mounted) setState(() => _approved = p['status'] == 'approved');
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) => _approved ? const ProNowFlashCard() : const SizedBox.shrink();
}

// ============================================================ Raccourcis (client, page d'accueil)
/// Daily, « Qui a ce produit ? », SOS et Mes centres d'intérêt.
class HomeShortcuts extends StatelessWidget {
  const HomeShortcuts({super.key});

  void _open(BuildContext context, Widget page) {
    tapFeedback();
    Navigator.push(context, LenaRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final items = [
      ArtTile(
          icon: Icons.wb_sunny_rounded,
          title: tr('daily_title'),
          subtitle: tr('daily_sub'),
          onTap: () => _open(context, const DailyScreen())),
      ArtTile(
          icon: Icons.manage_search_rounded,
          title: tr('pa_title'),
          subtitle: tr('pa_entry_sub'),
          onTap: () => _open(context, const ProductAskScreen())),
      ArtTile(
          icon: Icons.sos_rounded,
          title: tr('sos_title'),
          subtitle: tr('sos_entry_sub'),
          onTap: () => _open(context, const SosScreen())),
      ArtTile(
          icon: Icons.two_wheeler_rounded,
          title: tr('drv_title'),
          subtitle: tr('drivers_tile_sub'),
          onTap: () => _open(context, const DriversScreen())),
      ArtTile(
          icon: Icons.interests_rounded,
          title: tr('interests_title'),
          subtitle: tr('interests_tile_sub'),
          onTap: () => _open(context, const InterestsScreen())),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(tr('live_shortcuts'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
      const SizedBox(height: 8),
      LayoutBuilder(builder: (_, c) {
        final two = c.maxWidth >= 340;
        final w = two ? (c.maxWidth - 10) / 2 : c.maxWidth;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final t in items) SizedBox(width: w, height: 92, child: t),
        ]);
      }),
    ]);
  }
}

// ============================================================ Fil (une portée)
class LiveFeed extends StatefulWidget {
  final String scope;
  final String? kind;

  /// Bloc affiché tout en haut du fil (client : raccourcis du jour, SOS, centres d'intérêt…).
  final Widget? top;
  const LiveFeed({super.key, required this.scope, this.kind, this.top});
  @override
  State<LiveFeed> createState() => _LiveFeedState();
}

class _LiveFeedState extends State<LiveFeed> with AutomaticKeepAliveClientMixin {
  final List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  bool _more = true;
  bool _failed = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    if (widget.scope == 'zone') LocationController.i.addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    if (widget.scope == 'zone') LocationController.i.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    _posts.clear();
    _more = true;
    await _fetch();
  }

  Future<void> _fetch() async {
    if (mounted) setState(() => _loading = true);
    try {
      final loc = LocationController.i;
      final rows = await supabase.rpc('live_feed', params: {
        'p_scope': widget.scope,
        'p_governorate': widget.scope == 'zone' ? loc.governorateId : null,
        'p_delegation': widget.scope == 'zone' ? loc.delegationId : null,
        'p_kind': widget.kind,
        'p_before': _posts.isEmpty ? null : _posts.last['created_at'],
        'p_limit': 20,
      }) as List;
      if (!mounted) return;
      setState(() {
        _posts.addAll(rows.map(_row));
        _more = rows.length == 20;
        _failed = false;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    if (_failed && _posts.isEmpty) {
      return Center(child: FilledButton(onPressed: _reload, child: Text(tr('retry'))));
    }
    final header = widget.scope == 'zone'
        ? Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (widget.top != null) ...[widget.top!, const SizedBox(height: 12)],
              const LocationChip(),
              Text(tr('live_zone_hint'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              // Comme Facebook : des nouveautés sont arrivées → un appui pour les voir
              ValueListenableBuilder<int>(
                valueListenable: LiveUnread.i,
                builder: (_, n, __) => n <= 0
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Center(
                          child: FilledButton.icon(
                            onPressed: () {
                              tapFeedback();
                              LiveUnread.i.markSeen();
                              _reload();
                            },
                            icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                            label: Text('${tr('live_new_posts')} ($n)'),
                          ),
                        ),
                      ),
              ),
            ]),
          )
        : null;
    if (_posts.isEmpty) {
      if (_loading) return const Center(child: CircularProgressIndicator());
      return RefreshIndicator(
        onRefresh: _reload,
        child: ListView(children: [
          if (header != null) header,
          const SizedBox(height: 60),
          EmptyState(
            icon: Icons.dynamic_feed_outlined,
            message: tr(switch (widget.scope) {
              'following' => 'live_empty_following',
              'mine' => 'live_empty_mine',
              _ => 'live_empty_zone',
            }),
          ),
        ]),
      );
    }
    return RefreshIndicator(
      onRefresh: _reload,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (_more && !_loading && n.metrics.pixels > n.metrics.maxScrollExtent - 400) _fetch();
          return false;
        },
        child: ListView.builder(
          padding: (const EdgeInsets.only(bottom: 90)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
          itemCount: _posts.length + (header == null ? 0 : 1) + 1,
          itemBuilder: (_, i) {
            if (header != null) {
              if (i == 0) return header;
              i--;
            }
            if (i == _posts.length) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                    child: _loading
                        ? const CircularProgressIndicator()
                        : (_more ? const SizedBox.shrink() : Text(tr('live_end'), style: TextStyle(color: AppColors.textSecondary)))),
              );
            }
            final p = _posts[i];
            return Padding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
              child: LivePostCard(
                post: p,
                compact: true,
                onChanged: (np) => setState(() => _posts[i] = np),
                onDeleted: () => setState(() => _posts.removeAt(i)),
              ),
            );
          },
        ),
      ),
    );
  }
}

// ============================================================ Carte d'une publication
class LivePostCard extends StatefulWidget {
  final Map<String, dynamic> post;
  final bool compact;
  final ValueChanged<Map<String, dynamic>>? onChanged;
  final VoidCallback? onDeleted;
  const LivePostCard({super.key, required this.post, this.compact = false, this.onChanged, this.onDeleted});
  @override
  State<LivePostCard> createState() => _LivePostCardState();
}

class _LivePostCardState extends State<LivePostCard> {
  late Map<String, dynamic> p = Map.of(widget.post);
  bool _liking = false;

  @override
  void didUpdateWidget(covariant LivePostCard old) {
    super.didUpdateWidget(old);
    if (old.post != widget.post) p = Map.of(widget.post);
  }

  void _set(Map<String, dynamic> np) {
    if (!mounted) return;
    setState(() => p = np);
    widget.onChanged?.call(np);
  }

  Future<void> _like() async {
    if (_liking || p['mine'] == true) return;
    _liking = true;
    tapFeedback();
    final was = p['liked'] == true;
    final n = (p['likes_count'] as num? ?? 0).toInt();
    _set({...p, 'liked': !was, 'likes_count': was ? n - 1 : n + 1});
    try {
      final r = _row(await supabase.rpc('live_toggle_like', params: {'p_post': p['id']}));
      _set({...p, 'liked': r['liked'] == true, 'likes_count': r['count']});
    } catch (e) {
      _set({...p, 'liked': was, 'likes_count': n});
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      _liking = false;
    }
  }

  Future<void> _save() async {
    tapFeedback();
    final r = await SavesRepo.i.toggle('post', p['id'] as String);
    if (!mounted) return;
    if (r == null) {
      showMsg(context, tr('error_generic'), error: true);
    } else {
      _set({...p, 'saved': r});
      showMsg(context, r ? tr('live_saved') : tr('removed_fav'));
    }
  }

  Future<void> _follow() async {
    try {
      await FavoritesController.i.ensureLoaded();
      await FavoritesController.i.toggle(p['author_id'] as String);
      final on = FavoritesController.i.isFav(p['author_id'] as String);
      _set({...p, 'following': on});
      if (mounted) showMsg(context, on ? tr('live_followed') : tr('live_unfollowed'));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  Future<void> _openDetail() async {
    if (!widget.compact) return;
    final np = await Navigator.push<Map<String, dynamic>?>(
        context, LenaRoute(builder: (_) => LivePostScreen(postId: p['id'] as String, initial: p)));
    if (np == null || !mounted) return;
    if (np['deleted'] == true) {
      widget.onDeleted?.call();
    } else {
      _set(np);
    }
  }

  Future<void> _menu(String v) async {
    switch (v) {
      case 'report':
        await showReportDialog(context, type: 'post', targetId: p['id'] as String);
      case 'edit':
        final done = await Navigator.push<bool>(context, LenaRoute(builder: (_) => LiveComposer(post: p)));
        if (done == true) {
          final rows = await supabase.rpc('live_post', params: {'p_id': p['id']}) as List;
          if (rows.isNotEmpty) _set(_row(rows.first));
        }
      case 'delete':
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('live_delete_q')),
            content: Text(tr('live_delete_sub')),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
              FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.error),
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(tr('delete'))),
            ],
          ),
        );
        if (ok != true) return;
        try {
          await supabase.rpc('live_delete', params: {'p_id': p['id']});
          removeProPhotoQuietly(p['image_path'] as String?);
          if (!mounted) return;
          showMsg(context, tr('live_deleted'));
          widget.onDeleted?.call();
        } catch (e) {
          if (mounted) showMsg(context, rpcErrMsg(e), error: true);
        }
    }
  }

  /// Bouton en pilule grise façon YouTube (J'aime, Commentaires, Enregistrer…)
  Widget _pill({required IconData icon, String? label, Color? color, VoidCallback? onTap}) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: AppColors.surface,
          shape: const StadiumBorder(),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: label == null ? 10 : 14, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 18, color: color ?? AppColors.text),
                if (label != null) ...[
                  const SizedBox(width: 6),
                  Text(label, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.text)),
                ],
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final mine = p['mine'] == true;
    final hidden = p['status'] == 'hidden';
    final photo = p['photo_path'] as String?;
    final img = p['image_path'] as String?;
    final name = '${p['business_name'] ?? ''}';
    final likes = (p['likes_count'] as num? ?? 0).toInt();
    final comments = (p['comments_count'] as num? ?? 0).toInt();
    final liked = p['liked'] == true;
    final saved = p['saved'] == true;
    final title = '${p['title'] ?? ''}';
    final kind = liveKindLabel('${p['kind']}');
    // Grande vignette 16:9 (photo, ou dégradé de la marque avec le titre quand il n'y a pas de photo)
    final thumb = AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(fit: StackFit.expand, children: [
        if (img != null)
          Image.network(publicPhotoUrl(img),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => const DecoratedBox(decoration: BoxDecoration(gradient: brandGradient)))
        else
          DecoratedBox(
            decoration: const BoxDecoration(gradient: brandGradient),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Center(
                child: Text(title,
                    textAlign: TextAlign.center,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900, height: 1.2)),
              ),
            ),
          ),
        // Étiquette du type en bas à droite (comme la durée d'une vidéo)
        PositionedDirectional(
          end: 8,
          bottom: 8,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.72), borderRadius: BorderRadius.circular(6)),
            child: Text(kind, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
          ),
        ),
      ]),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: widget.compact ? _openDetail : null,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ClipRRect(borderRadius: BorderRadius.circular(18), child: thumb),
            if (hidden)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: AppColors.error.withValues(alpha: .1), borderRadius: BorderRadius.circular(12)),
                child: Text(tr('live_hidden'), style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
              ),
            // Avatar + titre + infos, puis le menu « ⋮ » (comme sous une vidéo YouTube)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 10, 0, 0),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => Navigator.push(
                      context, LenaRoute(builder: (_) => ProProfileScreen(proId: p['author_id'] as String))),
                  child: CircleAvatar(
                    radius: 19,
                    backgroundColor: AppColors.soft,
                    backgroundImage: photo == null ? null : NetworkImage(publicPhotoUrl(photo)),
                    child: photo == null
                        ? Text(name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                            style: const TextStyle(fontWeight: FontWeight.w900))
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (img != null)
                      Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, height: 1.25)),
                    const SizedBox(height: 2),
                    Text(
                      '$name · ${_ago(p['created_at'] as String?)}'
                      '${likes > 0 ? ' · $likes ♥' : ''}'
                      '${p['updated_at'] != null ? ' · ${tr('live_edited')}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                    ),
                    if ('${p['body'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('${p['body'] ?? ''}',
                          maxLines: widget.compact ? 3 : null,
                          overflow: widget.compact ? TextOverflow.ellipsis : null,
                          style: TextStyle(height: 1.35, color: AppColors.text.withValues(alpha: 0.9))),
                    ],
                  ]),
                ),
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert_rounded, size: 20, color: AppColors.textSecondary),
                  onSelected: _menu,
                  itemBuilder: (_) => [
                    if (mine && !hidden) PopupMenuItem(value: 'edit', child: Text(tr('live_edit'))),
                    if (mine) PopupMenuItem(value: 'delete', child: Text(tr('delete'))),
                    if (!mine) PopupMenuItem(value: 'report', child: Text(tr('report'))),
                  ],
                ),
              ]),
            ),
            // Actions en pilules
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(children: [
                  _pill(
                    icon: liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: liked ? IosColors.pink : null,
                    label: '$likes',
                    onTap: hidden ? null : _like,
                  ),
                  _pill(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: p['comments_disabled'] == true ? tr('live_comments_off') : '$comments',
                    onTap: hidden ? null : (widget.compact ? _openDetail : null),
                  ),
                  if (!mine && p['following'] != true)
                    _pill(icon: Icons.person_add_alt_1_rounded, label: tr('live_follow'), onTap: _follow),
                  if (!mine && !hidden)
                    _pill(
                      icon: saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                      color: saved ? AppColors.accentDark : null,
                      label: tr('live_save'),
                      onTap: _save,
                    ),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

// ============================================================ Détail + commentaires
class LivePostScreen extends StatefulWidget {
  final String postId;
  final Map<String, dynamic>? initial;
  const LivePostScreen({super.key, required this.postId, this.initial});
  @override
  State<LivePostScreen> createState() => _LivePostScreenState();
}

class _LivePostScreenState extends State<LivePostScreen> {
  Map<String, dynamic>? _post;
  List<Map<String, dynamic>>? _comments;
  bool _missing = false;
  bool _sending = false;
  bool _deleted = false;
  final _text = TextEditingController();

  @override
  void initState() {
    super.initState();
    _post = widget.initial;
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final rows = await supabase.rpc('live_post', params: {'p_id': widget.postId}) as List;
      if (rows.isEmpty) {
        if (mounted) setState(() => _missing = true);
        return;
      }
      final post = _row(rows.first);
      List<Map<String, dynamic>> cs = [];
      if (post['status'] == 'approved') {
        cs = (await supabase.rpc('live_comments', params: {'p_post': widget.postId}) as List).map(_row).toList();
      }
      if (mounted) {
        setState(() {
          _post = post;
          _comments = cs;
        });
      }
    } catch (_) {
      if (mounted && _post == null) setState(() => _missing = true);
    }
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await supabase.rpc('live_comment', params: {'p_post': widget.postId, 'p_body': body});
      _text.clear();
      if (!mounted) return;
      FocusScope.of(context).unfocus();
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _deleteComment(Map<String, dynamic> c) async {
    try {
      await supabase.rpc('live_delete_comment', params: {'p_id': c['id']});
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        Navigator.pop(context, _deleted ? {'deleted': true} : _post);
      },
      child: Scaffold(
        appBar: GlassAppBar(title: Text(tr('live_post'))),
        body: _missing
            ? EmptyState(icon: Icons.visibility_off_outlined, message: tr('live_missing'))
            : post == null
                ? const Center(child: CircularProgressIndicator())
                : Column(children: [
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _load,
                        child: ListView(padding: (const EdgeInsets.all(12)).add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)), children: [
                          LivePostCard(
                            post: post,
                            onChanged: (np) => _post = np,
                            onDeleted: () {
                              _deleted = true;
                              Navigator.pop(context, {'deleted': true});
                            },
                          ),
                          const SizedBox(height: 16),
                          Text('${tr('live_comments')} (${_comments?.length ?? post['comments_count'] ?? 0})',
                              style: const TextStyle(fontWeight: FontWeight.w900)),
                          const SizedBox(height: 8),
                          if (_comments == null)
                            const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
                          else if (_comments!.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                  post['comments_disabled'] == true ? tr('live_comments_closed') : tr('live_no_comments'),
                                  style: TextStyle(color: AppColors.textSecondary)),
                            )
                          else
                            for (final c in _comments!) _CommentTile(c: c, onDelete: () => _deleteComment(c)),
                        ]),
                      ),
                    ),
                    if (post['status'] == 'approved' && post['comments_disabled'] != true)
                      SafeArea(
                        top: false,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                          decoration: BoxDecoration(
                              color: AppColors.card, border: Border(top: BorderSide(color: AppColors.border))),
                          child: Row(children: [
                            Expanded(
                              child: TextField(
                                controller: _text,
                                maxLength: 500,
                                minLines: 1,
                                maxLines: 4,
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _send(),
                                decoration: InputDecoration(
                                    hintText: tr('live_comment_hint'), counterText: '', isDense: true),
                              ),
                            ),
                            IconButton.filled(
                              style: IconButton.styleFrom(
                                  backgroundColor: AppColors.accent, foregroundColor: AppColors.onAccent),
                              onPressed: _sending ? null : _send,
                              icon: _sending
                                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.send_rounded),
                            ),
                          ]),
                        ),
                      ),
                  ]),
      ),
    );
  }
}

class _CommentTile extends StatelessWidget {
  final Map<String, dynamic> c;
  final VoidCallback onDelete;
  const _CommentTile({required this.c, required this.onDelete});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(14)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${c['author_name'] ?? ''} · ${_ago(c['created_at'] as String?)}',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: AppColors.textSecondary)),
                const SizedBox(height: 2),
                Text('${c['body'] ?? ''}'),
              ]),
            ),
            PopupMenuButton<String>(
              iconSize: 18,
              onSelected: (v) {
                if (v == 'delete') {
                  onDelete();
                } else {
                  showReportDialog(context, type: 'comment', targetId: c['id'] as String);
                }
              },
              itemBuilder: (_) => [
                if (c['can_delete'] == true) PopupMenuItem(value: 'delete', child: Text(tr('delete'))),
                if (c['mine'] != true) PopupMenuItem(value: 'report', child: Text(tr('report'))),
              ],
            ),
          ]),
        ),
      );
}

// ============================================================ Publier / modifier
class LiveComposer extends StatefulWidget {
  final Map<String, dynamic>? post;
  const LiveComposer({super.key, this.post});
  @override
  State<LiveComposer> createState() => _LiveComposerState();
}

class _LiveComposerState extends State<LiveComposer> {
  late String _kind = liveKinds.contains(widget.post?['kind']) ? widget.post!['kind'] as String : 'announcement';
  late final _title = TextEditingController(text: widget.post?['title'] as String?);
  late final _body = TextEditingController(text: widget.post?['body'] as String?);
  late String? _image = widget.post?['image_path'] as String?;
  late bool _commentsOff = widget.post?['comments_disabled'] == true;
  final _form = GlobalKey<FormState>();
  bool _busy = false;

  bool get _editing => widget.post != null;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final path = await pickAndUploadProPhoto(context, 'live');
    if (path != null && mounted) setState(() => _image = path);
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate() || _busy) return;
    setState(() => _busy = true);
    try {
      if (_editing) {
        await supabase.rpc('live_update', params: {
          'p_id': widget.post!['id'],
          'p_kind': _kind,
          'p_title': _title.text.trim(),
          'p_body': _body.text.trim(),
          'p_image': _image,
          'p_comments_disabled': _commentsOff,
        });
      } else {
        await supabase.rpc('live_publish', params: {
          'p_kind': _kind,
          'p_title': _title.text.trim(),
          'p_body': _body.text.trim(),
          'p_image': _image,
        });
      }
      if (!mounted) return;
      showMsg(context, tr(_editing ? 'live_updated' : 'live_published'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMsg(context, rpcErrMsg(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr(_editing ? 'live_edit' : 'live_new'))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            // Comme Facebook : l'actualité se renouvelle, les publications restent 30 jours
            Container(
              padding: const EdgeInsets.all(10),
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(color: AppColors.soft, borderRadius: BorderRadius.circular(12)),
              child: Text(tr('live_30_days'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
            ),
            Text(tr('live_category'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in liveKinds)
                ChoiceChip(label: Text(liveKindLabel(k)), selected: _kind == k, onSelected: (_) => setState(() => _kind = k)),
            ]),
            const SizedBox(height: 16),
            TextFormField(
              controller: _title,
              maxLength: 120,
              decoration: InputDecoration(labelText: tr('live_f_title')),
              validator: (v) => (v?.trim().length ?? 0) < 2 ? tr('required') : null,
            ),
            TextFormField(
              controller: _body,
              maxLength: 3000,
              minLines: 4,
              maxLines: 10,
              decoration: InputDecoration(labelText: tr('live_f_body'), alignLabelWithHint: true),
              validator: (v) => (v?.trim().length ?? 0) < 3 ? tr('required') : null,
            ),
            const SizedBox(height: 8),
            if (_image != null)
              Stack(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.network(publicPhotoUrl(_image!), height: 200, width: double.infinity, fit: BoxFit.cover),
                ),
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: IconButton.filled(
                    style: IconButton.styleFrom(backgroundColor: Colors.black54),
                    onPressed: () => setState(() => _image = null),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                  ),
                ),
              ])
            else
              OutlinedButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.add_photo_alternate_outlined),
                label: Text(tr('live_add_photo')),
              ),
            if (_editing)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _commentsOff,
                onChanged: (v) => setState(() => _commentsOff = v),
                title: Text(tr('live_close_comments')),
              ),
            const SizedBox(height: 8),
            Text(tr('live_rules'), style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accent,
                  foregroundColor: AppColors.onAccent,
                  minimumSize: const Size.fromHeight(52)),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(tr(_editing ? 'save' : 'live_publish')),
            ),
          ]),
        ),
      );
}

// ============================================================ Carte d'accès (accueil)
/// Bandeau « Houmti Live » pour l'accueil : montre la dernière publication de la 7ouma.
class LiveEntryCard extends StatefulWidget {
  final bool isPro;
  const LiveEntryCard({super.key, this.isPro = false});
  @override
  State<LiveEntryCard> createState() => _LiveEntryCardState();
}

class _LiveEntryCardState extends State<LiveEntryCard> {
  Map<String, dynamic>? _last;

  @override
  void initState() {
    super.initState();
    LocationController.i.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    LocationController.i.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final loc = LocationController.i;
      final rows = await supabase.rpc('live_feed', params: {
        'p_scope': 'zone',
        'p_governorate': loc.governorateId,
        'p_delegation': loc.delegationId,
        'p_limit': 1,
      }) as List;
      if (mounted) setState(() => _last = rows.isEmpty ? null : _row(rows.first));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final last = _last;
    return Material(
      color: AppColors.ink,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          tapFeedback();
          await Navigator.push(context, LenaRoute(builder: (_) => LiveScreen(isPro: widget.isPro)));
          _load();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.accent, borderRadius: BorderRadius.circular(16)),
              child: const Icon(Icons.podcasts_rounded, color: AppColors.onAccent),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(tr('live_title'),
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(6)),
                    child: const Text('LIVE', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w900)),
                  ),
                ]),
                const SizedBox(height: 2),
                Text(
                  last == null
                      ? tr(widget.isPro ? 'live_pro_hint' : 'live_hint')
                      : '${liveKindEmoji('${last['kind']}')} ${last['business_name'] ?? ''} : ${last['title'] ?? ''}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5, height: 1.25),
                ),
              ]),
            ),
            const Icon(Icons.arrow_forward_rounded, color: AppColors.accent),
          ]),
        ),
      ),
    );
  }
}
