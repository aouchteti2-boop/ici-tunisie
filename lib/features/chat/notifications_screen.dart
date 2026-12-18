import '../protection/protection.dart' show ReturnOfferScreen, ReturnOrderScreen, ReturnedParcelsScreen;
import '../social/social_screens.dart' show SocialOrderScreen;
import 'package:ici_tunisie/core/lena_route.dart';
import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/acting_shop.dart';
import '../../core/l10n.dart';
import '../../core/art.dart' show IosTile, appleGlyph;
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../bookings/booking_screens.dart';
import '../bookings/bookings_common.dart';
import '../pro/pro_screens.dart' show DossierScreen;
import '../requests/client_requests.dart';
import '../requests/pro_requests.dart';
import '../reviews/review_screens.dart';
import '../subscription/subscription_screens.dart';
import '../commerce/commerce_bookings.dart' show CommerceBookingsScreen;
import '../calls/calls.dart' show LenaCalls;
import '../commerce/commerce_orders.dart'
    show CommerceOrdersScreen, CommerceReviewsScreen, CommerceChatScreen;
import 'chat_screens.dart';
import '../promos/promos.dart' show MyPromosTab, PromosTab;
import '../search/pro_profile_screen.dart' show ProProfileScreen;
import '../plus/reminders.dart' show RemindersScreen;
import '../commerce/cart_screen.dart' show openFlashOfferById;
import '../community/live_screen.dart' show LivePostScreen;
import '../commerce/rewards.dart' show MerchantRewardsScreen, MyRedemptionsScreen;
import '../commerce/product_asks.dart' show ShopProductAsksScreen, ProductAskScreen;
import '../../core/glass.dart';
import '../drivers/drivers.dart' show DeliveryDetailScreen, DriverSetupScreen;
import '../drivers/delivery_extras.dart' show DriverCashScreen;
import '../commerce/team.dart' show staffRoleLabel;
import '../commerce/shop_growth.dart' show DailyReportScreen;
import '../commerce/commerce_products.dart' show CommerceProductsScreen;
import 'lena_chat.dart';
import '../commerce/group_recurring.dart' show GroupOrderScreen, RecurringOrdersScreen;
import '../plus/quartier_plus.dart' show MaintenanceScreen, BundlesScreen, EventsScreen;

/// Messages (discussions devis et boutiques) : ils vont dans « Messages », pas dans les notifications.
bool isChatNotification(String? kind) => kind == 'message' || kind == 'commerce_message' || kind == 'delivery_message';

Stream<List<Map<String, dynamic>>> _notifStream() => supabase
    .from('notifications')
    .stream(primaryKey: ['id'])
    .eq('user_id', myUid)
    .order('created_at', ascending: false)
    .limit(50)
    // Les notifications de plus de 30 jours disparaissent (le serveur les supprime aussi chaque nuit)
    .map((list) {
      final limit = DateTime.now().subtract(const Duration(days: 30));
      return list.where((n) {
        if ('${n['kind']}'.startsWith('mk_')) return false; // nouvelle app LENA
        final d = DateTime.tryParse('${n['created_at']}');
        return d == null || d.isAfter(limit);
      }).toList();
    });

/// Cloche avec le nombre de notifications non lues (mise à jour en temps réel).
class NotificationsBell extends StatefulWidget {
  const NotificationsBell({super.key});
  @override
  State<NotificationsBell> createState() => _NotificationsBellState();
}

class _NotificationsBellState extends State<NotificationsBell> {
  late final Stream<List<Map<String, dynamic>>> _stream = _notifStream();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream,
        builder: (_, snap) {
          final unread = (snap.data ?? const <Map<String, dynamic>>[])
              .where((n) => n['is_read'] == false && !isChatNotification(n['kind'] as String?))
              .length;
          return RoundAction(
            tooltip: tr('notifications'),
            icon: Icons.notifications_rounded,
            badge: unread,
            onTap: () => Navigator.push(context,
                LenaRoute(builder: (_) => const NotificationsScreen())),
          );
        },
      );
}

/// Bouton « messages » avec le nombre de messages non lus (en temps réel).
class MessagesButton extends StatefulWidget {
  const MessagesButton({super.key});
  @override
  State<MessagesButton> createState() => _MessagesButtonState();
}

class _MessagesButtonState extends State<MessagesButton> {
  late final Stream<List<Map<String, dynamic>>> _stream = _notifStream();

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream,
        builder: (_, snap) {
          final unread = (snap.data ?? const <Map<String, dynamic>>[])
              .where((n) => n['is_read'] == false && isChatNotification(n['kind'] as String?))
              .length;
          return RoundAction(
            tooltip: tr('messages'),
            icon: Icons.chat_bubble_rounded,
            badge: unread,
            onTap: () => Navigator.push(context,
                LenaRoute(builder: (_) => const ConversationsScreen())),
          );
        },
      );
}

IconData notificationIcon(String kind) {
  if (kind.startsWith('social_')) return Icons.share_rounded;
  if (kind == 'flash_return' || kind.startsWith('return_')) return Icons.bolt_rounded;
  if (kind == 'client_blocked' || kind == 'admin_client_blocked' || kind == 'order_refused_recorded') return Icons.shield_rounded;
  if (kind == 'staff_added') return Icons.groups_2_outlined;
  if (kind == 'role_changed') return Icons.manage_accounts_outlined;
  if (kind.startsWith('delivery_') || kind.startsWith('driver_')) return Icons.two_wheeler_outlined;
  if (kind.startsWith('recurring_order')) return Icons.event_repeat_rounded;
  if (kind.startsWith('maintenance_')) return Icons.build_circle_outlined;
  if (kind.startsWith('bundle_')) return Icons.handshake_outlined;
  if (kind == 'price_drop') return Icons.trending_down_rounded;
  if (kind == 'shop_event') return Icons.event_outlined;
  if (kind == 'errand_receipt') return Icons.receipt_long_outlined;
  if (kind == 'delivery_stale') return Icons.timer_off_outlined;
  if (kind.startsWith('driver_cash')) return Icons.account_balance_wallet_outlined;
  if (kind.startsWith('group_order')) return Icons.groups_rounded;
  switch (kind) {
    case 'message':
      return Icons.chat_bubble_outline;
    case 'booking_created':
    case 'booking_status':
    case 'booking_reminder':
    case 'booking_reschedule_requested':
    case 'booking_reschedule_updated':
      return Icons.event_available_outlined;
    case 'offer_received':
    case 'offer_accepted':
    case 'offer_declined':
      return Icons.request_quote_outlined;
    case 'subscription_activated':
    case 'subscription_expiring':
    case 'subscription_expired':
      return Icons.workspace_premium_outlined;
    case 'review_received':
    case 'commerce_review_received':
      return Icons.star_outline;
    case 'dispute_resolved':
      return Icons.gavel_outlined;
    case 'pro_approved':
      return Icons.verified_outlined;
    case 'cbooking_new':
    case 'cbooking_status':
    case 'commerce_order_new':
    case 'commerce_order_status':
      return Icons.event_available_rounded;
    case 'commerce_order_paid':
    case 'commerce_order_paid_online':
      return Icons.payments_rounded;
    case 'flash_offer':
      return Icons.bolt_rounded;
    case 'cbooking_reminder':
      return Icons.alarm_rounded;
    case 'commerce_message':
      return Icons.chat_bubble_rounded;
    case 'live_post':
      return Icons.dynamic_feed_rounded;
    case 'back_in_stock':
      return Icons.inventory_2_rounded;
    case 'sos_request':
      return Icons.sos_rounded;
    case 'campaign':
      return Icons.campaign_rounded;
    case 'reward_redeemed':
    case 'reward_used':
    case 'points_expiring':
      return Icons.card_giftcard_rounded;
    case 'product_ask':
    case 'product_ask_reply':
      return Icons.help_outline_rounded;
    case 'document_expiring':
      return Icons.assignment_late_outlined;
    case 'live_comment':
      return Icons.mode_comment_outlined;
    case 'care_reminder':
      return Icons.notifications_active_outlined;
    case 'offer_nearby':
      return Icons.local_offer_rounded;
    case 'daily_digest':
      return Icons.local_fire_department_rounded;
    case 'commerce_support_new':
    case 'commerce_support_updated':
      return Icons.support_agent_outlined;
    case 'commerce_support_escalated':
    case 'commerce_support_decided':
    case 'admin_dispute':
      return Icons.gavel_rounded;
    case 'driver_statement':
    case 'driver_statement_paid':
      return Icons.receipt_long_rounded;
    case 'winback':
      return Icons.favorite_border_rounded;
    case 'shop_daily_report':
      return Icons.insights_rounded;
    case 'low_stock':
      return Icons.inventory_2_outlined;
    case 'promo_approved':
    case 'promo_rejected':
      return Icons.campaign_outlined;
    case 'pro_correction_requested':
    case 'pro_rejected':
    case 'pro_suspended':
      return Icons.assignment_late_outlined;
    default:
      return Icons.inbox_outlined;
  }
}

String notificationText(Map<String, dynamic> n) {
  final kind = n['kind'] as String;
  final data = n['data'] is Map
      ? Map<String, dynamic>.from(n['data'] as Map)
      : <String, dynamic>{};
  if (kind == 'staff_added') {
    return tr('n_staff_added').replaceAll('{shop}', '${data['business'] ?? ''}').replaceAll('{role}', staffRoleLabel(data['role'] as String?));
  }
  if (kind == 'winback') {
    final code = data['coupon_code'] as String?;
    return tr('n_winback').replaceAll('{shop}', '${data['business'] ?? ''}').replaceAll('{message}', '${data['message'] ?? ''}') +
        (code == null || code.isEmpty ? '' : ' · ${tr('n_winback_code').replaceAll('{code}', code)}');
  }
  if (kind == 'shop_daily_report') {
    return tr('n_shop_daily_report')
        .replaceAll('{revenue}', '${((data['revenue'] as num?) ?? 0).toStringAsFixed(3)} ${tr('tnd')}')
        .replaceAll('{orders}', '${data['orders'] ?? 0}');
  }
  if (kind == 'low_stock') {
    return tr('n_low_stock').replaceAll('{title}', '${data['title'] ?? ''}').replaceAll('{stock}', '${data['stock'] ?? 0}');
  }
  if (kind == 'role_changed') return tr('n_role_changed').replaceAll('{role}', tr('role_${data['to']}'));
  final shopPrefix = data['as_shop'] != null && data['shop_name'] != null ? '[${data['shop_name']}] ' : '';
  if (shopPrefix.isNotEmpty && !kind.startsWith('staff_')) {
    return shopPrefix + notificationText({...n, 'data': Map<String, dynamic>.from(data)..remove('as_shop')});
  }
  if (kind == 'booking_status')
    return '${tr('n_booking_status')} ${tr('bs_${data['status']}')}';
  if (kind == 'recurring_order_placed') return tr('n_recurring_order_placed').replaceAll('{shop}', '${data['shop'] ?? ''}');
  if (kind == 'recurring_order_failed') return tr('n_recurring_order_failed').replaceAll('{shop}', '${data['shop'] ?? ''}');
  if (kind == 'group_order_joined') return tr('n_group_order_joined').replaceAll('{name}', '${data['name'] ?? ''}');
  if (kind == 'group_order_placed') {
    final share = (data['share'] as num?)?.toStringAsFixed(3) ?? '';
    return tr('n_group_order_placed').replaceAll('{share}', '$share ${tr('tnd')}');
  }
  if (kind == 'group_order_cancelled') return tr('n_group_order_cancelled');
  String money(dynamic v) => '${(v as num?)?.toStringAsFixed(3) ?? ''} ${tr('tnd')}';
  if (kind == 'price_drop') {
    return tr('n_price_drop').replaceAll('{title}', '${data['title'] ?? ''}').replaceAll('{price}', money(data['price']));
  }
  if (kind == 'credit_entry') {
    return tr(((data['amount'] as num?) ?? 0) > 0 ? 'n_credit_plus' : 'n_credit_minus')
        .replaceAll('{shop}', '${data['shop'] ?? ''}')
        .replaceAll('{amount}', money((data['amount'] as num?)?.abs()))
        .replaceAll('{balance}', money(data['balance']));
  }
  if (kind == 'shop_event') {
    return tr('n_shop_event').replaceAll('{shop}', '${data['business'] ?? ''}').replaceAll('{title}', '${data['title'] ?? ''}');
  }
  if (kind == 'bundle_proposed') return tr('n_bundle_proposed').replaceAll('{shop}', '${data['shop'] ?? ''}');
  if (kind == 'bundle_answered') {
    return tr(data['accepted'] == true ? 'n_bundle_accepted' : 'n_bundle_declined').replaceAll('{shop}', '${data['shop'] ?? ''}');
  }
  if (kind.startsWith('maintenance_')) return tr('n_$kind').replaceAll('{title}', '${data['title'] ?? ''}');
  if (kind == 'delivery_near') return tr('n_delivery_near').replaceAll('{m}', '${data['minutes'] ?? 2}');
  if (kind == 'delivery_arrived') return tr('n_delivery_arrived').replaceAll('{code}', '${data['code'] ?? ''}');
  if (kind == 'driver_statement') return tr('n_driver_statement').replaceAll('{amount}', '${data['amount'] ?? ''}');
  if (kind == 'driver_statement_paid') return tr('n_driver_statement_paid').replaceAll('{amount}', '${data['amount'] ?? ''}');
  if (kind == 'commerce_support_decided') {
    final r = (data['refund'] as num?) ?? 0;
    return tr('n_commerce_support_decided') + (r > 0 ? ' · ${tr('oi_refund')} ${r.toStringAsFixed(3)} DT' : '');
  }
  if (kind == 'driver_cash_settled') {
    return tr('n_driver_cash_settled').replaceAll('{shop}', '${data['business'] ?? ''}').replaceAll('{amount}', '${data['amount'] ?? ''}');
  }
  if (kind == 'driver_cash_due') {
    return tr('n_driver_cash_due').replaceAll('{shop}', '${data['business'] ?? ''}').replaceAll('{amount}', '${data['amount'] ?? ''}');
  }
  if (kind == 'delivery_stale') return tr(data['role'] == 'driver' ? 'n_delivery_stale_driver' : 'n_delivery_stale_requester');
  if (kind == 'errand_receipt') return tr('n_errand_receipt').replaceAll('{total}', money(data['total']));
  if (kind == 'delivery_status') return tr('n_delivery_status_${data['status']}');
  if (kind == 'delivery_new') return '🛵 ${tr('n_delivery_new')}';
  if (kind == 'delivery_message' && data['preview'] != null) return '💬 ${data['preview']}';
  if (kind == 'delivery_cancelled' && data['reason'] != null) return '${tr('n_delivery_cancelled')} : ${data['reason']}';
  if (kind == 'driver_review') return '${tr('n_driver_review')} (★ ${data['rating'] ?? ''})';
  if (kind == 'call_incoming') return '📞 ${tr('n_call_incoming')} ${data['from'] ?? ''}';
  if (kind == 'call_missed') return '📵 ${tr('n_call_missed')} ${data['from'] ?? ''}';
  // Phase 1 et 2 : protection, colis retournés, offres flash
  if (kind == 'flash_return') {
    return '⚡ ${tr('n_flash_return')} ${data['title'] ?? ''} — ${data['price'] ?? ''} ${tr('tnd')}';
  }
  if (kind == 'order_refused_recorded') {
    return tr('n_order_refused_recorded').replaceAll('{n}', '${data['refused'] ?? ''}').replaceAll('{m}', '${data['limit'] ?? 3}');
  }
  if (kind == 'return_order_status') return tr('n_return_order_${data['status']}');
  if (kind == 'return_order_new') return '${tr('n_return_order_new')} ${data['title'] ?? ''}';
  if (kind == 'client_blocked' || kind == 'admin_client_blocked' || kind == 'return_parcel_new') return tr('n_$kind');
  // Achats depuis un post
  if (kind.startsWith('social_')) {
    final ref = '${data['number'] ?? ''}';
    final base = tr('n_$kind');
    final amount = data['total'];
    final total = amount is num ? ' · ${amount.toStringAsFixed(3)} ${tr('tnd')}' : '';
    return '$base${ref.isEmpty ? '' : ' ($ref)'}$total';
  }
  if (kind.startsWith('delivery_') || kind.startsWith('driver_')) return tr('n_$kind');
  if (kind == 'cbooking_status')
    return '${tr('n_cbooking_status')} ${tr('cbs_${data['status']}')}';
  if (kind == 'commerce_order_new') return tr('n_commerce_order_new');
  if (kind == 'commerce_order_paid') return tr('n_commerce_order_paid');
  if (kind == 'commerce_order_paid_online') return tr('n_commerce_order_paid_online');
  if (kind == 'offer_nearby') {
    final flash = data['offer_kind'] == 'flash';
    return '${flash ? '⚡' : '🔥'} ${data['business'] ?? ''} : ${data['title'] ?? tr('n_offer_nearby')}';
  }
  if (kind == 'daily_digest') {
    return '🔥 ${data['count'] ?? ''} ${tr('n_daily_digest')}';
  }
  if (kind == 'care_reminder') {
    final days = (data['days'] as num?)?.toInt() ?? 0;
    return '⏰ ${data['title'] ?? ''} : ${days <= 0 ? tr('rem_today') : '${tr('rem_in')} $days ${tr('rem_days')}'}';
  }
  if (kind == 'flash_offer') {
    return '⚡ ${data['business'] ?? ''} : ${data['title'] ?? tr('n_flash_offer')}';
  }
  if (kind == 'commerce_order_status') {
    return '${tr('n_commerce_order_status')} ${tr('commerce_order_${data['status']}')}';
  }
  if (kind == 'commerce_review_received') return tr('n_review_received');
  if (kind == 'cbooking_reminder' || (kind == 'booking_reminder' && data['step'] != null)) {
    final at = DateTime.tryParse('${data['starts_at']}')?.toLocal();
    final hm = at == null ? '' : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}';
    final when = tr('rem_${data['step'] ?? '24h'}');
    if (data['role'] == 'commerce') return '⏰ ${tr('rem_client_arrives')} $when · $hm';
    final where = [data['service'], data['business']].where((e) => e != null && '$e'.isNotEmpty).join(' · ');
    return '⏰ ${tr('rem_your_booking')}${where.isEmpty ? '' : ' $where'} $when · $hm';
  }
  if (kind == 'back_in_stock') {
    return '📦 ${data['title'] ?? ''} ${tr('n_back_in_stock')} ${data['business'] ?? ''}';
  }
  if (kind == 'sos_request') {
    return '🆘 ${tr('n_sos_request')}${data['category'] == null ? '' : ' : ${data['category']}'}';
  }
  if (kind == 'reward_redeemed') return '🎁 ${tr('n_reward_redeemed')} « ${data['title'] ?? ''} » · ${data['code'] ?? ''}';
  if (kind == 'reward_used') return '✔️ ${tr('n_reward_used')} « ${data['title'] ?? ''} »';
  if (kind == 'points_expiring') return '⌛ ${data['points'] ?? ''} ${tr('n_points_expiring')} ${data['business'] ?? ''}';
  if (kind == 'product_ask') return '🔎 ${tr('n_product_ask')} « ${data['body'] ?? ''} »';
  if (kind == 'product_ask_reply') {
    return '✔️ ${data['business'] ?? ''} ${tr('n_product_ask_reply')} « ${data['body'] ?? ''} »';
  }
  if (kind == 'document_expiring') return '📄 ${tr('n_document_expiring')}';
  if (kind == 'campaign') {
    return '📢 ${data['title'] ?? ''} : ${data['body'] ?? ''}';
  }
  if (kind == 'live_post') {
    return '📣 ${data['business'] ?? ''} : ${data['title'] ?? tr('n_live_post')}';
  }
  if (kind == 'live_comment') {
    return '💬 ${tr('n_live_comment')} « ${data['title'] ?? ''} » : ${data['preview'] ?? ''}';
  }
  if (kind == 'commerce_message') {
    final who = data['from_shop'] == true ? (data['business'] ?? tr('commerce_chat')) : tr('client_word');
    return '💬 $who : ${data['preview'] ?? ''}';
  }
  if (kind == 'booking_reminder' ||
      kind == 'booking_reschedule_requested' ||
      kind == 'booking_reschedule_updated' ||
      kind == 'commerce_support_new' ||
      kind == 'commerce_support_updated') {
    return tr('n_$kind');
  }
  final note = data['note'];
  if ((kind.startsWith('pro_') || kind == 'promo_rejected') &&
      note is String &&
      note.isNotEmpty) return '${tr('n_$kind')} : $note';
  return tr('n_$kind');
}

// C36 / P22 — Notifications : classées par jour, filtres, sélection multiple pour supprimer
class NotificationsScreen extends StatefulWidget implements AccountOnly {
  @override
  String get accountReason => 'acc_why_notifs';

  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

/// Famille d'une notification (pour le filtre et la couleur).
String notificationGroup(String kind) {
  if (kind == 'message' || kind == 'commerce_message') return 'messages';
  if (kind.startsWith('call_')) return 'calls';
  if (kind == 'campaign') return 'lena';
  if (kind.startsWith('delivery') || kind.startsWith('driver_') || kind == 'errand_receipt') return 'orders';
  if (kind.startsWith('commerce_order') || kind == 'delivery_eta_updated' || kind.startsWith('commerce_support')) {
    return 'orders';
  }
  if (kind.contains('booking') || kind == 'care_reminder') return 'bookings';
  if (kind == 'offer_nearby' || kind == 'flash_offer' || kind == 'daily_digest' || kind.startsWith('promo_')) {
    return 'offers';
  }
  if (kind.startsWith('request') || kind.startsWith('offer_')) return 'requests';
  if (kind.startsWith('live_') || kind == 'back_in_stock' || kind == 'campaign') return 'offers';
  if (kind == 'sos_request' || kind.startsWith('product_ask')) return 'requests';
  if (kind.startsWith('reward_') || kind == 'points_expiring') return 'orders';
  return 'other';
}

Color _groupColor(String g) => switch (g) {
      'messages' => const Color(0xFF1C1C1E),
      'orders' => AppColors.green,
      'bookings' => const Color(0xFFF2551D),
      'offers' => AppColors.accent,
      'requests' => const Color(0xFF1C1C1E),
      'calls' => const Color(0xFF16A34A),
      'lena' => const Color(0xFF1565D8),
      _ => AppColors.textSecondary,
    };

/// Clé de regroupement : tout ce qui vient d'un même endroit (même conversation, commande, réservation,
/// demande, question ou boutique) n'en fait qu'une ; la plus récente est en haut.
/// La même règle est utilisée par la fonction push (sourceKey dans supabase/functions/push/index.ts).
String notificationSourceKey(Map<String, dynamic> n) {
  final raw = n['data'];
  final d = raw is Map ? raw : const {};
  for (final (k, p) in const [
    ('conversation_id', 'c'),
    ('order_id', 'o'),
    ('booking_id', 'b'),
    ('request_id', 'r'),
    ('ask_id', 'a'),
    ('post_id', 'p'),
    ('promotion_id', 'pr'),
    ('owner_id', 'u'),
    ('job_id', 'j'),
  ]) {
    final v = d[k];
    if (v != null && '$v'.isNotEmpty) return '$p:$v';
  }
  return 'n:${n['id']}';
}

String _groupKey(Map<String, dynamic> n) => notificationSourceKey(n);

/// Regroupe (la plus récente d'abord) : chaque groupe = la dernière notification + les autres ids.
List<List<Map<String, dynamic>>> groupNotifications(List<Map<String, dynamic>> items) {
  final out = <List<Map<String, dynamic>>>[];
  final index = <String, int>{};
  for (final n in items) {
    final k = _groupKey(n);
    final i = index[k];
    if (i == null) {
      index[k] = out.length;
      out.add([n]);
    } else {
      out[i].add(n);
    }
  }
  return out;
}

String _ago(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return tr('ago_now');
  if (diff.inMinutes < 60) return '${tr('ago_prefix')} ${diff.inMinutes} min';
  if (diff.inHours < 24) return '${tr('ago_prefix')} ${diff.inHours} h';
  return fmtDateTime(iso);
}

String _dayLabel(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final n = today.difference(day).inDays;
  if (n == 0) return tr('today');
  if (n == 1) return tr('yesterday');
  if (n < 7) return tr('this_week');
  return tr('older');
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final Stream<List<Map<String, dynamic>>> _stream = _notifStream();
  final Set<String> _selected = {};
  bool _selecting = false;
  String _filter = 'all';

  Future<void> _markRead(List<String> ids) async {
    try {
      await supabase.rpc('mark_notifications_read', params: {'p_ids': ids});
    } catch (_) {}
  }

  void _open(Map<String, dynamic> n) => openNotification(context, n);

  Future<void> _deleteIds(List<String> ids) async {
    if (ids.isEmpty) return;
    try {
      await supabase.rpc('delete_notifications', params: {'p_ids': ids});
      if (mounted) {
        setState(() {
          _selected.clear();
          _selecting = false;
        });
        if (ids.length > 1) showMsg(context, '${ids.length} ${tr('notif_deleted_n')}');
      }
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  Future<void> _confirmDelete(List<String> ids) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${tr('delete')} ${ids.length} ${tr('notif_word')} ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('delete')),
          ),
        ],
      ),
    );
    if (ok == true) await _deleteIds(ids);
  }

  /// 3 familles simples : Commandes (commandes, courses, réservations, devis), Appels, Lena (offres, nouveautés, le reste)
  String _bucket(String kind) => switch (notificationGroup(kind)) {
        'orders' || 'bookings' || 'requests' => 'orders',
        'calls' => 'calls',
        _ => 'lena',
      };

  Widget _chip(String key, String label, int count) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: ChoiceChip(
          label: Text(count > 0 ? '$label · $count' : label),
          selected: _filter == key,
          onSelected: (_) => setState(() => _filter = key),
        ),
      );

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream,
        builder: (_, snap) {
          // Les messages restent dans « Messages » (bouton bulle), pas dans cette liste
          final all = snap.data?.where((n) => !isChatNotification(n['kind'] as String?)).toList();
          final items = all == null
              ? null
              : all.where((n) {
                  if (_filter == 'all') return true;
                  if (_filter == 'unread') return n['is_read'] == false;
                  return _bucket(n['kind'] as String) == _filter;
                }).toList();
          final unreadIds = [
            for (final n in all ?? const <Map<String, dynamic>>[])
              if (n['is_read'] == false) n['id'] as String
          ];
          int countOf(String g) => (all ?? const <Map<String, dynamic>>[])
              .where((n) => n['is_read'] == false && _bucket(n['kind'] as String) == g)
              .length;
          final visibleIds = [for (final n in items ?? const <Map<String, dynamic>>[]) n['id'] as String];
          final groups = groupNotifications(items ?? const []);
          return Scaffold(
            appBar: _selecting
                ? GlassAppBar(
                    leading: IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => setState(() {
                              _selecting = false;
                              _selected.clear();
                            })),
                    title: Text('${_selected.length} ${tr('selected_word')}'),
                    actions: [
                      TextButton(
                        onPressed: () => setState(() {
                          if (_selected.length == visibleIds.length) {
                            _selected.clear();
                          } else {
                            _selected
                              ..clear()
                              ..addAll(visibleIds);
                          }
                        }),
                        child: Text(_selected.length == visibleIds.length ? tr('select_none') : tr('select_all')),
                      ),
                      IconButton(
                        tooltip: tr('delete'),
                        onPressed: _selected.isEmpty ? null : () => _confirmDelete(_selected.toList()),
                        icon: Icon(Icons.delete_outline_rounded, color: _selected.isEmpty ? null : AppColors.error),
                      ),
                    ],
                  )
                : GlassAppBar(
                    title: Text(tr('notifications')),
                    actions: [
                      if (unreadIds.isNotEmpty)
                        IconButton(
                            tooltip: tr('mark_all_read'),
                            onPressed: () => _markRead(unreadIds),
                            icon: const Icon(Icons.done_all_rounded)),
                      if ((all ?? const []).isNotEmpty)
                        IconButton(
                          tooltip: tr('select_word'),
                          onPressed: () => setState(() => _selecting = true),
                          icon: const Icon(Icons.checklist_rounded),
                        ),
                    ],
                  ),
            body: snap.hasError
                ? Center(child: Text(tr('error_generic')))
                : items == null
                    ? const Center(child: CircularProgressIndicator())
                    : Column(children: [
                        SizedBox(
                          height: 52,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
                            children: [
                              _chip('all', tr('filter_all'), 0),
                              _chip('unread', tr('filter_unread'), unreadIds.length),
                              _chip('orders', tr('filter_orders'), countOf('orders')),
                              _chip('calls', tr('filter_calls'), countOf('calls')),
                              _chip('lena', tr('filter_lena'), countOf('lena')),
                            ],
                          ),
                        ),
                        Expanded(
                          child: groups.isEmpty
                              ? EmptyState(icon: Icons.notifications_none, message: tr('no_notifications'))
                              : ListView.builder(
                                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                                  itemCount: groups.length,
                                  itemBuilder: (_, i) {
                                    final group = groups[i];
                                    final n = group.first;
                                    final ids = [for (final g in group) g['id'] as String];
                                    final unreadInGroup = [
                                      for (final g in group)
                                        if (g['is_read'] == false) g['id'] as String
                                    ];
                                    final day = _dayLabel(n['created_at'] as String?);
                                    final showHeader =
                                        i == 0 || _dayLabel(groups[i - 1].first['created_at'] as String?) != day;
                                    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                      if (showHeader)
                                        Padding(
                                          padding: EdgeInsets.only(top: i == 0 ? 4 : 16, bottom: 8),
                                          child: Text(day,
                                              style: TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  color: AppColors.textSecondary,
                                                  fontSize: 13)),
                                        ),
                                      _NotifCard(
                                        n: {...n, 'is_read': unreadInGroup.isEmpty},
                                        count: group.length,
                                        older: [for (final g in group.skip(1).take(3)) notificationText(g)],
                                        selecting: _selecting,
                                        selected: ids.every(_selected.contains),
                                        onTap: () {
                                          if (_selecting) {
                                            setState(() {
                                              if (ids.every(_selected.contains)) {
                                                _selected.removeAll(ids);
                                              } else {
                                                _selected.addAll(ids);
                                              }
                                              if (_selected.isEmpty) _selecting = false;
                                            });
                                          } else {
                                            if (unreadInGroup.length > 1) _markRead(unreadInGroup);
                                            _open(n);
                                          }
                                        },
                                        onLongPress: () => setState(() {
                                          _selecting = true;
                                          _selected.addAll(ids);
                                        }),
                                        onDelete: () => _deleteIds(ids),
                                        onRead: unreadInGroup.isEmpty ? null : () => _markRead(unreadInGroup),
                                      ),
                                    ]);
                                  },
                                ),
                        ),
                      ]),
          );
        },
      );
}

class _NotifCard extends StatelessWidget {
  final Map<String, dynamic> n;
  final int count;

  /// Textes des notifications précédentes du même endroit (la plus récente d'abord)
  final List<String> older;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onDelete;

  /// Glisser vers la droite : marquer comme lu
  final VoidCallback? onRead;
  const _NotifCard(
      {required this.n,
      this.count = 1,
      this.older = const [],
      required this.selecting,
      required this.selected,
      required this.onTap,
      required this.onLongPress,
      required this.onDelete,
      this.onRead});

  @override
  Widget build(BuildContext context) {
    final kind = n['kind'] as String;
    final unread = n['is_read'] == false;
    final color = _groupColor(notificationGroup(kind));
    final card = Material(
      color: selected ? AppColors.accent.withValues(alpha: 0.18) : AppColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? AppColors.accent : (unread ? color.withValues(alpha: 0.5) : AppColors.border)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (selecting)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8, top: 6),
                child: Icon(selected ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                    color: selected ? AppColors.green : AppColors.textSecondary),
              ),
            // Tuile d'icône style Apple, couleur de la famille (commandes, réservations, messages…)
            Badge(
              isLabelVisible: count > 1,
              backgroundColor: AppColors.red,
              textColor: Colors.white,
              label: Text('$count', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 10)),
              child: IosTile(icon: appleGlyph(notificationIcon(kind)), color: color, size: 42),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(notificationText(n),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: unread ? FontWeight.w800 : FontWeight.w500, height: 1.25)),
                for (final o in older)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Container(
                          width: 3,
                          height: 16,
                          margin: const EdgeInsetsDirectional.only(end: 6, top: 1),
                          decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(2))),
                      Expanded(
                        child: Text(o,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 12.5)),
                      ),
                    ]),
                  ),
                const SizedBox(height: 4),
                Text(
                    count > 1
                        ? '${_ago(n['created_at'] as String?)} · ${tr('notif_and')} ${count - 1} ${tr('notif_more')}'
                        : _ago(n['created_at'] as String?),
                    style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ]),
            ),
            if (unread && !selecting)
              Padding(
                padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
                child: Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
              ),
            if (!selecting)
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: tr('delete'),
                onPressed: onDelete,
                icon: Icon(Icons.close_rounded, size: 18, color: AppColors.textSecondary),
              ),
          ]),
        ),
      ),
    );
    if (selecting) return Padding(padding: const EdgeInsets.only(bottom: 8), child: card);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Dismissible(
        key: ValueKey(n['id']),
        direction: onRead == null ? DismissDirection.endToStart : DismissDirection.horizontal,
        // Vers la droite : lu ; vers la gauche : supprimer
        background: onRead == null
            ? Container(
                alignment: AlignmentDirectional.centerEnd,
                padding: const EdgeInsetsDirectional.only(end: 20),
                decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(16)),
                child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
              )
            : Container(
                alignment: AlignmentDirectional.centerStart,
                padding: const EdgeInsetsDirectional.only(start: 20),
                decoration: BoxDecoration(color: const Color(0xFF16A34A), borderRadius: BorderRadius.circular(16)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.done_all_rounded, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(tr('notif_mark_read'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ]),
              ),
        secondaryBackground: onRead == null
            ? null
            : Container(
                alignment: AlignmentDirectional.centerEnd,
                padding: const EdgeInsetsDirectional.only(end: 20),
                decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(16)),
                child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
              ),
        confirmDismiss: (d) async {
          if (d == DismissDirection.startToEnd) {
            onRead?.call();
            return false;
          }
          return true;
        },
        onDismissed: (_) => onDelete(),
        child: card,
      ),
    );
  }
}

/// Ouvre l'écran lié à une notification (aussi utilisé par la bannière en direct).
void openNotification(BuildContext context, Map<String, dynamic> n) {
  final id = n['id'];
  if (id is String) {
    () async {
      try {
        await supabase.rpc('mark_notifications_read', params: {
          'p_ids': [id]
        });
      } catch (_) {}
    }();
  }
  final data = n['data'] is Map
      ? Map<String, dynamic>.from(n['data'] as Map)
      : <String, dynamic>{};
  Widget? page;
  final k = n['kind'] as String;
  // Notification d'une boutique où je travaille : on entre dans la boutique d'abord
  final asShop = data['as_shop'] as String?;
  if (asShop != null && ActingShop.i.id != asShop) {
    () async {
      try {
        final shops = await supabase.rpc('my_shops') as List;
        final s = shops.map((e) => Map<String, dynamic>.from(e as Map)).where((e) => e['commerce_id'] == asShop).toList();
        if (s.isEmpty) return;
        await ActingShop.i.enter(asShop, '${s.first['name']}', '${s.first['role']}');
        if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      } catch (_) {}
    }();
    return;
  }
  // Relance de l'équipe Lena : « Ajoute tes produits » → la page Produits de la boutique
  if (k == 'campaign' && data['action'] == 'lena_chat') {
    Navigator.push(context, LenaRoute(builder: (_) => const LenaChatScreen()));
    return;
  }
  if (k == 'campaign' && data['action'] == 'add_products') {
    Navigator.push(context, LenaRoute(builder: (_) => const CommerceProductsScreen()));
    return;
  }
  if (k.startsWith('driver_cash') || k.startsWith('driver_statement')) {
    Navigator.push(context, LenaRoute(builder: (_) => const DriverCashScreen()));
    return;
  }
  // Offres flash et colis retournés
  if (k == 'flash_return' && data['offer_id'] is String) {
    Navigator.push(context, LenaRoute(builder: (_) => ReturnOfferScreen(id: data['offer_id'] as String)));
    return;
  }
  if (k == 'return_order_status' && data['role'] != 'merchant' && data['order_id'] is String) {
    Navigator.push(context, LenaRoute(builder: (_) => ReturnOrderScreen(id: data['order_id'] as String)));
    return;
  }
  if (k == 'return_order_new' || k == 'return_parcel_new' || (k == 'return_order_status' && data['role'] == 'merchant')) {
    Navigator.push(context, LenaRoute(builder: (_) => ReturnedParcelsScreen(initialTab: k == 'return_parcel_new' ? 0 : 1)));
    return;
  }
  // Achat depuis un post : la demande (côté équipe, l'admin web)
  if (k.startsWith('social_') && data['social_id'] is String &&
      !const ['social_new', 'social_offer_accepted', 'social_seller_answered', 'social_courier_lost'].contains(k)) {
    Navigator.push(context, LenaRoute(builder: (_) => SocialOrderScreen(id: data['social_id'] as String)));
    return;
  }
  // Appels gratuits : décrocher, ou rappeler après un appel manqué
  if (k == 'call_incoming' && data['call_id'] is String) {
    LenaCalls.incoming(data['call_id'] as String);
    return;
  }
  if (k == 'call_missed' && data['caller'] is String) {
    LenaCalls.call(context, data['caller'] as String, name: data['from'] as String?);
    return;
  }
  // Pas de livreur Lena pour une commande : boutique → ses commandes, client → ses commandes
  if (k == 'delivery_no_driver' || k == 'delivery_no_driver_client') {
    Navigator.push(context,
        LenaRoute(builder: (_) => CommerceOrdersScreen(merchant: k == 'delivery_no_driver')));
    return;
  }
  if (k.startsWith('delivery_') || k == 'driver_review') {
    final job = data['job_id'] as String?;
    if (job != null) {
      Navigator.push(context, LenaRoute(builder: (_) => DeliveryDetailScreen(jobId: job)));
    }
    return;
  }
  if (k.startsWith('driver_')) {
    Navigator.push(context, LenaRoute(builder: (_) => const DriverSetupScreen()));
    return;
  }
  if (k.startsWith('maintenance_')) {
    Navigator.push(context, LenaRoute(builder: (_) => const MaintenanceScreen()));
    return;
  }
  if (k.startsWith('bundle_')) {
    Navigator.push(context, LenaRoute(builder: (_) => const BundlesScreen()));
    return;
  }
  if (k == 'shop_event') {
    Navigator.push(context, LenaRoute(builder: (_) => const EventsScreen()));
    return;
  }
  if (k == 'errand_receipt' && data['job_id'] is String) {
    Navigator.push(context, LenaRoute(builder: (_) => DeliveryDetailScreen(jobId: data['job_id'] as String)));
    return;
  }
  if (k.startsWith('group_order') && data['group_code'] is String) {
    Navigator.push(context, LenaRoute(builder: (_) => GroupOrderScreen(code: data['group_code'] as String)));
    return;
  }
  if (k == 'winback' && data['owner_id'] is String) {
    Navigator.push(context, LenaRoute(builder: (_) => ProProfileScreen(proId: data['owner_id'] as String)));
    return;
  }
  if (k == 'shop_daily_report') {
    final d = DateTime.tryParse('${data['date']}');
    Navigator.push(context, LenaRoute(builder: (_) => DailyReportScreen(date: d)));
    return;
  }
  if (k == 'low_stock') {
    Navigator.push(context, LenaRoute(builder: (_) => const CommerceProductsScreen()));
    return;
  }
  if (k == 'recurring_order_failed') {
    Navigator.push(context, LenaRoute(builder: (_) => const RecurringOrdersScreen()));
    return;
  }
  if (k == 'recurring_order_placed') {
    Navigator.push(context, LenaRoute(builder: (_) => const CommerceOrdersScreen(merchant: false)));
    return;
  }
  switch (n['kind'] as String) {
    case 'request_received':
    case 'offer_accepted':
    case 'offer_declined':
    case 'request_cancelled':
      page = ProRequestDetailScreen(requestId: data['request_id'] as String);
      break;
    case 'offer_received':
      page = RequestDetailScreen(requestId: data['request_id'] as String);
      break;
    case 'review_received':
      page = const ProReviewsScreen();
      break;
    case 'commerce_review_received':
      page = const CommerceReviewsScreen();
      break;
    case 'dispute_resolved':
      page = BookingDetailScreen(bookingId: data['booking_id'] as String);
      break;
    case 'booking_created':
    case 'booking_status':
    case 'booking_reminder':
    case 'booking_reschedule_requested':
    case 'booking_reschedule_updated':
      page = BookingDetailScreen(bookingId: data['booking_id'] as String);
      break;
    case 'subscription_activated':
    case 'subscription_expiring':
    case 'subscription_expired':
      page = const SubscriptionScreen();
      break;
    case 'pro_approved':
    case 'pro_correction_requested':
    case 'pro_rejected':
    case 'pro_suspended':
      page = const DossierScreen();
      break;
    case 'cbooking_new':
    case 'cbooking_status':
      page = CommerceBookingsScreen(asCommerce: data['role'] == 'commerce');
      break;
    case 'commerce_order_new':
      page = const CommerceOrdersScreen(merchant: true);
      break;
    case 'commerce_order_status':
      page = CommerceOrdersScreen(merchant: data['role'] == 'merchant');
      break;
    case 'commerce_order_paid':
      page = const CommerceOrdersScreen(merchant: false);
      break;
    case 'commerce_order_paid_online':
      page = const CommerceOrdersScreen(merchant: true);
      break;
    case 'flash_offer':
      openFlashOfferById(context, data['offer_id'] as String?, data['owner_id'] as String?);
      return;
    case 'care_reminder':
      page = const RemindersScreen();
      break;
    case 'cbooking_reminder':
      page = CommerceBookingsScreen(asCommerce: data['role'] == 'commerce');
      break;
    case 'commerce_message':
      if (data['conversation_id'] is String) {
        page = CommerceChatScreen(
            conversationId: data['conversation_id'] as String,
            title: data['from_shop'] == true ? '${data['business'] ?? tr('commerce_chat')}' : tr('commerce_chat'));
      }
      break;
    case 'offer_nearby':
      if (data['offer_kind'] == 'flash') {
        openFlashOfferById(context, data['offer_id'] as String?, data['owner_id'] as String?);
        return;
      }
      if (data['owner_id'] is String) page = ProProfileScreen(proId: data['owner_id'] as String);
      break;
    case 'reward_redeemed':
      page = const MerchantRewardsScreen();
      break;
    case 'reward_used':
    case 'points_expiring':
      page = const MyRedemptionsScreen();
      break;
    case 'product_ask':
      page = const ShopProductAsksScreen();
      break;
    case 'product_ask_reply':
      page = const ProductAskScreen();
      break;
    case 'document_expiring':
      page = const DossierScreen();
      break;
    case 'back_in_stock':
    case 'price_drop':
      if (data['owner_id'] is String) page = ProProfileScreen(proId: data['owner_id'] as String);
      break;
    case 'sos_request':
      if (data['request_id'] is String) page = ProRequestDetailScreen(requestId: data['request_id'] as String);
      break;
    case 'live_post':
    case 'live_comment':
      if (data['post_id'] is String) page = LivePostScreen(postId: data['post_id'] as String);
      break;
    case 'daily_digest':
      page = Scaffold(appBar: GlassAppBar(title: Text(tr('promos_tab'))), body: const PromosTab());
      break;
    case 'commerce_support_new':
      page = const CommerceOrdersScreen(merchant: true);
      break;
    case 'commerce_support_updated':
      page = const CommerceOrdersScreen(merchant: false);
      break;
    case 'commerce_support_escalated':
      page = const CommerceOrdersScreen(merchant: true);
      break;
    case 'commerce_support_decided':
      page = CommerceOrdersScreen(merchant: ActingShop.i.active || data['as_shop'] != null || data['for'] == 'shop');
      break;
    case 'promo_approved':
    case 'promo_rejected':
      page = Scaffold(
          appBar: GlassAppBar(title: Text(tr('my_promos'))),
          body: const MyPromosTab());
      break;
    case 'message':
      page = ChatScreen(
          conversationId: data['conversation_id'] as String, title: '');
      break;
  }
  if (page != null) {
    final p = page;
    Navigator.push(context, LenaRoute(builder: (_) => p));
  }
}
