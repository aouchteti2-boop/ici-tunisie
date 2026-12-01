import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';

import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart' show tapFeedback;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../bookings/booking_screens.dart' show BookingDetailScreen;
import '../commerce/cart_screen.dart' show openFlashOfferById;
import '../commerce/commerce_bookings.dart' show CommerceBookingsScreen;
import '../community/live_screen.dart' show LivePostScreen, LiveScreen, liveKindEmoji;
import '../geo/geo_picker.dart' show LocationChip;
import '../geo/location_controller.dart';
import '../pro/pro_extras.dart' show publicPhotoUrl;
import '../search/pro_profile_screen.dart';
import '../commerce/rewards.dart' show MyRedemptionsScreen;
import 'houmti_plus.dart' show AllFlashScreen;

/// Phase 4 — Houmti Daily (ce qui se passe aujourd'hui dans ma 7ouma) et Mes points (boutique par boutique).

String _dt(num v) => '${v.toStringAsFixed(3)} ${tr('tnd')}';
String _hm(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

// ============================================================ Daily
class DailyScreen extends StatefulWidget {
  const DailyScreen({super.key});
  @override
  State<DailyScreen> createState() => _DailyScreenState();
}

class _DailyScreenState extends State<DailyScreen> {
  Map<String, dynamic>? _d;
  bool _failed = false;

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
      final r = await supabase.rpc('my_daily', params: {
        'p_governorate': loc.governorateId,
        'p_delegation': loc.delegationId,
      });
      if (mounted) {
        setState(() {
          _d = Map<String, dynamic>.from(r as Map);
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  List<Map<String, dynamic>> _list(String k) =>
      ((_d?[k] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  void _push(Widget w) {
    tapFeedback();
    Navigator.push(context, MaterialPageRoute(builder: (_) => w));
  }

  Widget _section(String emoji, String title, {VoidCallback? onAll}) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
        child: Row(children: [
          Text('$emoji  $title', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
          const Spacer(),
          if (onAll != null) TextButton(onPressed: onAll, child: Text(tr('see_all'))),
        ]),
      );

  Widget _tile({required Widget leading, required String title, String? sub, Widget? trailing, VoidCallback? onTap}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration:
                  BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
              child: Row(children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                    if (sub != null && sub.isNotEmpty)
                      Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                  ]),
                ),
                if (trailing != null) trailing,
              ]),
            ),
          ),
        ),
      );

  Widget _thumb(String? path, String emoji) => ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 52,
          height: 52,
          child: path == null
              ? ColoredBox(color: AppColors.soft, child: Center(child: Text(emoji, style: const TextStyle(fontSize: 24))))
              : Image.network(publicPhotoUrl(path),
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) =>
                      ColoredBox(color: AppColors.soft, child: Center(child: Text(emoji, style: const TextStyle(fontSize: 24))))),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final now = DateTime.now();
    final today = _list('my_today');
    final flash = _list('flash');
    final daily = _list('daily_products');
    final ending = _list('ending_today');
    final promos = _list('promos');
    final posts = _list('posts');
    final shops = _list('new_shops');
    final points = d?['points'] is Map ? Map<String, dynamic>.from(d!['points'] as Map) : null;
    final empty = today.isEmpty && daily.isEmpty && ending.isEmpty && flash.isEmpty && promos.isEmpty && posts.isEmpty && shops.isEmpty;
    return Scaffold(
      appBar: AppBar(title: Text(tr('daily_title'))),
      body: _failed && d == null
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : d == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
                    Text('${tr('daily_hello')} · ${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 6),
                    const LocationChip(),
                    if (points != null && ((points['total'] as num?) ?? 0) > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: _tile(
                          leading: const Text('🎁', style: TextStyle(fontSize: 30)),
                          title: '${points['total']} ${tr('points_word')} · ${points['shops']} ${tr('points_shops')}',
                          sub: tr('points_see'),
                          trailing: const Icon(CupertinoIcons.chevron_forward),
                          onTap: () => _push(const MyPointsScreen()),
                        ),
                      ),
                    if (today.isNotEmpty) ...[
                      _section('📅', tr('daily_my_today')),
                      for (final b in today)
                        _tile(
                          leading: const Text('⏰', style: TextStyle(fontSize: 28)),
                          title: '${_hm(b['starts_at'] as String?)} · ${b['business_name'] ?? ''}',
                          trailing: const Icon(CupertinoIcons.chevron_forward),
                          onTap: () => _push(b['kind'] == 'booking'
                              ? BookingDetailScreen(bookingId: b['id'] as String)
                              : const CommerceBookingsScreen(asCommerce: false)),
                        ),
                    ],
                    if (daily.isNotEmpty) ...[
                      _section('☀️', tr('daily_products')),
                      for (final p in daily)
                        _tile(
                          leading: _thumb(p['image_path'] as String?, '☀️'),
                          title: '${p['title'] ?? ''}',
                          sub: '${p['business_name'] ?? ''}',
                          trailing: Text(_dt(((p['flash_price'] ?? p['price']) as num?) ?? 0),
                              style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.green)),
                          onTap: () => _push(ProProfileScreen(proId: p['commerce_id'] as String)),
                        ),
                    ],
                    if (ending.isNotEmpty) ...[
                      _section('⏳', tr('daily_ending')),
                      for (final p in ending)
                        _tile(
                          leading: _thumb(p['image_path'] as String?, '⏳'),
                          title: '${p['title'] ?? ''}',
                          sub: '${p['business_name'] ?? ''} · ${tr('daily_last_day')}',
                          trailing: const Icon(CupertinoIcons.chevron_forward),
                          onTap: () => _push(ProProfileScreen(proId: p['owner_id'] as String)),
                        ),
                    ],
                    if (flash.isNotEmpty) ...[
                      _section('⚡', tr('daily_flash'), onAll: () => _push(const AllFlashScreen())),
                      for (final f in flash)
                        _tile(
                          leading: _thumb(f['image_path'] as String?, '⚡'),
                          title: '${f['product_title'] ?? f['title'] ?? ''}',
                          sub: [
                            '${f['business_name'] ?? ''}',
                            if (f['left_count'] is num) '${tr('flash_only_left')} ${f['left_count']}',
                            '${tr('daily_until')} ${_hm(f['ends_at'] as String?)}',
                          ].join(' · '),
                          trailing: f['flash_price'] is num
                              ? Text(_dt(f['flash_price'] as num),
                                  style: const TextStyle(fontWeight: FontWeight.w900, color: AppColors.green))
                              : null,
                          onTap: () => openFlashOfferById(context, f['id'] as String?, f['owner_id'] as String?),
                        ),
                    ],
                    if (promos.isNotEmpty) ...[
                      _section('🔥', tr('daily_promos')),
                      for (final p in promos)
                        _tile(
                          leading: _thumb(p['image_path'] as String?, '🔥'),
                          title: '${p['title'] ?? ''}',
                          sub: '${p['business_name'] ?? ''}',
                          trailing: const Icon(CupertinoIcons.chevron_forward),
                          onTap: () => _push(ProProfileScreen(proId: p['owner_id'] as String)),
                        ),
                    ],
                    if (posts.isNotEmpty) ...[
                      _section('📣', tr('daily_live'), onAll: () => _push(const LiveScreen())),
                      for (final p in posts)
                        _tile(
                          leading: Text(liveKindEmoji('${p['kind']}'), style: const TextStyle(fontSize: 26)),
                          title: '${p['title'] ?? ''}',
                          sub: '${p['business_name'] ?? ''}',
                          trailing: const Icon(CupertinoIcons.chevron_forward),
                          onTap: () => _push(LivePostScreen(postId: p['id'] as String)),
                        ),
                    ],
                    if (shops.isNotEmpty) ...[
                      _section('🆕', tr('daily_new_shops')),
                      for (final s in shops)
                        _tile(
                          leading: _thumb(s['photo_path'] as String?, s['account_kind'] == 'commerce' ? '🏪' : '🛠️'),
                          title: '${s['business_name'] ?? ''}',
                          sub: tr(s['account_kind'] == 'commerce' ? 'kind_commerce' : 'kind_pro'),
                          trailing: const Icon(CupertinoIcons.chevron_forward),
                          onTap: () => _push(ProProfileScreen(proId: s['user_id'] as String)),
                        ),
                    ],
                    if (empty)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: EmptyState(icon: Icons.wb_sunny_outlined, message: tr('daily_empty')),
                      ),
                  ]),
                ),
    );
  }
}

/// Bandeau « Houmti Daily » pour l'accueil client.
class DailyEntryCard extends StatelessWidget {
  const DailyEntryCard({super.key});
  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            tapFeedback();
            Navigator.push(context, MaterialPageRoute(builder: (_) => const DailyScreen()));
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(16)),
                child: const Text('☀️', style: TextStyle(fontSize: 24)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('daily_title'),
                      style: const TextStyle(color: AppColors.onAccent, fontWeight: FontWeight.w900, fontSize: 16)),
                  Text(tr('daily_sub'),
                      maxLines: 2,
                      style: const TextStyle(color: AppColors.onAccent, fontSize: 12.5, height: 1.25)),
                ]),
              ),
              const Icon(CupertinoIcons.arrow_right, color: AppColors.onAccent),
            ]),
          ),
        ),
      );
}

// ============================================================ Mes points (par boutique)
class MyPointsScreen extends StatefulWidget {
  const MyPointsScreen({super.key});
  @override
  State<MyPointsScreen> createState() => _MyPointsScreenState();
}

class _MyPointsScreenState extends State<MyPointsScreen> {
  List<Map<String, dynamic>>? _rows;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await supabase.rpc('my_points') as List;
      if (mounted) {
        setState(() {
          _rows = r.map((e) => Map<String, dynamic>.from(e as Map)).toList();
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final total = rows?.fold<num>(0, (a, r) => a + ((r['points'] as num?) ?? 0)) ?? 0;
    return Scaffold(
      appBar: AppBar(title: Text(tr('points_title')), actions: [
        TextButton.icon(
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const MyRedemptionsScreen())),
          icon: const Icon(Icons.confirmation_number_outlined),
          label: Text(tr('rw_my_codes')),
        ),
      ]),
      body: _failed
          ? Center(child: FilledButton(onPressed: _load, child: Text(tr('retry'))))
          : rows == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(20)),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('$total ${tr('points_word')}',
                            style: const TextStyle(color: AppColors.accent, fontSize: 28, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 4),
                        Text(tr('points_rule'), style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                      ]),
                    ),
                    const SizedBox(height: 14),
                    if (rows.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: EmptyState(icon: Icons.card_giftcard_outlined, message: tr('points_empty')),
                      ),
                    for (final r in rows)
                      Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: AppColors.soft,
                            backgroundImage:
                                r['photo_path'] == null ? null : NetworkImage(publicPhotoUrl(r['photo_path'] as String)),
                            child: r['photo_path'] == null ? const Text('🏪') : null,
                          ),
                          title: Text('${r['business_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w800)),
                          subtitle: Text(
                              '${tr('loyalty_${r['tier'] ?? 'bronze'}')} · ${tr('points_worth')} ${_dt((r['value_dt'] as num?) ?? 0)}'),
                          trailing: Text('${r['points']}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                          onTap: () => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => ProProfileScreen(proId: r['commerce_id'] as String))),
                        ),
                      ),
                  ]),
                ),
    );
  }
}
