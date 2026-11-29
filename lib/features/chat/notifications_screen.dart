import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/history.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../bookings/booking_screens.dart';
import '../bookings/bookings_common.dart';
import '../pro/pro_screens.dart' show DossierScreen;
import '../requests/client_requests.dart';
import '../requests/pro_requests.dart';
import '../requests/requests_common.dart';
import '../reviews/review_screens.dart';
import '../subscription/subscription_screens.dart';
import '../commerce/commerce_bookings.dart' show CommerceBookingsScreen;
import '../commerce/commerce_orders.dart'
    show CommerceOrdersScreen, CommerceReviewsScreen;
import 'chat_screens.dart';
import '../promos/promos.dart' show MyPromosTab, PromosTab;
import '../search/pro_profile_screen.dart' show ProProfileScreen;
import '../plus/reminders.dart' show RemindersScreen;
import '../commerce/cart_screen.dart' show openFlashOfferById;

Stream<List<Map<String, dynamic>>> _notifStream() => supabase
    .from('notifications')
    .stream(primaryKey: ['id'])
    .eq('user_id', supabase.auth.currentUser!.id)
    .order('created_at', ascending: false)
    .limit(50)
    // Les notifications de plus de 30 jours disparaissent (le serveur les supprime aussi chaque nuit)
    .map((list) {
      final limit = DateTime.now().subtract(const Duration(days: 30));
      return list.where((n) {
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
              .where((n) => n['is_read'] == false && n['kind'] != 'message')
              .length;
          return RoundAction(
            tooltip: tr('notifications'),
            icon: Icons.notifications_rounded,
            badge: unread,
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const NotificationsScreen())),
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
              .where((n) => n['is_read'] == false && n['kind'] == 'message')
              .length;
          return RoundAction(
            tooltip: tr('messages'),
            icon: Icons.chat_bubble_rounded,
            badge: unread,
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const ConversationsScreen())),
          );
        },
      );
}

IconData notificationIcon(String kind) {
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
    case 'care_reminder':
      return Icons.notifications_active_outlined;
    case 'offer_nearby':
      return Icons.local_offer_rounded;
    case 'daily_digest':
      return Icons.local_fire_department_rounded;
    case 'commerce_support_new':
    case 'commerce_support_updated':
      return Icons.support_agent_outlined;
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
  if (kind == 'booking_status')
    return '${tr('n_booking_status')} ${tr('bs_${data['status']}')}';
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

// C36 / P22 — Notifications
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final Stream<List<Map<String, dynamic>>> _stream = _notifStream();

  Future<void> _markRead(List<String> ids) async {
    try {
      await supabase.rpc('mark_notifications_read', params: {'p_ids': ids});
    } catch (_) {}
  }

  void _open(Map<String, dynamic> n) => openNotification(context, n);

  Future<void> _delete(String id) async {
    try {
      await supabase.from('notifications').delete().eq('id', id);
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  Future<void> _clearAll() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('hist_clear_notif_title')),
        content: Text(tr('hist_clear_notif_body')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('hist_clear')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await supabase.from('notifications').delete().eq('user_id', supabase.auth.currentUser!.id);
      if (mounted) showMsg(context, tr('hist_cleared'));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream,
        builder: (_, snap) {
          final items = snap.data;
          final unreadIds = [
            for (final n in items ?? const <Map<String, dynamic>>[])
              if (n['is_read'] == false) n['id'] as String
          ];
          return Scaffold(
            appBar: AppBar(
              title: Text(tr('notifications')),
              actions: [
                if (unreadIds.isNotEmpty)
                  TextButton(
                      onPressed: () => _markRead(unreadIds),
                      child: Text(tr('mark_all_read'))),
                if ((items ?? const []).isNotEmpty)
                  IconButton(
                    tooltip: tr('hist_clear'),
                    onPressed: _clearAll,
                    icon: const Icon(Icons.delete_sweep_outlined),
                  ),
              ],
            ),
            body: snap.hasError
                ? Center(child: Text(tr('error_generic')))
                : items == null
                    ? const Center(child: CircularProgressIndicator())
                    : items.isEmpty
                        ? EmptyState(
                            icon: Icons.notifications_none,
                            message: tr('no_notifications'))
                        : ListView.separated(
                            padding: const EdgeInsets.all(16),
                            itemCount: items.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final n = items[i];
                              final unread = n['is_read'] == false;
                              // Glisser vers le côté = supprimer
                              return Dismissible(
                                key: ValueKey(n['id']),
                                direction: DismissDirection.endToStart,
                                background: Container(
                                  alignment: AlignmentDirectional.centerEnd,
                                  padding: const EdgeInsetsDirectional.only(end: 20),
                                  decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(14)),
                                  child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
                                ),
                                onDismissed: (_) => _delete(n['id'] as String),
                                child: Container(
                                decoration: cardBox(),
                                child: ListTile(
                                  leading: Icon(
                                      notificationIcon(n['kind'] as String),
                                      color: unread
                                          ? AppColors.primary
                                          : AppColors.textSecondary),
                                  title: Text(notificationText(n),
                                      style: TextStyle(
                                          fontWeight: unread
                                              ? FontWeight.w700
                                              : FontWeight.w400)),
                                  subtitle: Text(
                                      fmtDateTime(n['created_at'] as String?)),
                                  trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                                    if (unread)
                                      Icon(Icons.circle, size: 10, color: AppColors.primary),
                                    HistoryDeleteButton(onPressed: () => _delete(n['id'] as String)),
                                  ]),
                                  onTap: () => _open(n),
                                ),
                              ),
                              );
                            },
                          ),
          );
        },
      );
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
    case 'offer_nearby':
      if (data['offer_kind'] == 'flash') {
        openFlashOfferById(context, data['offer_id'] as String?, data['owner_id'] as String?);
        return;
      }
      if (data['owner_id'] is String) page = ProProfileScreen(proId: data['owner_id'] as String);
      break;
    case 'daily_digest':
      page = Scaffold(appBar: AppBar(title: Text(tr('promos_tab'))), body: const PromosTab());
      break;
    case 'commerce_support_new':
      page = const CommerceOrdersScreen(merchant: true);
      break;
    case 'commerce_support_updated':
      page = const CommerceOrdersScreen(merchant: false);
      break;
    case 'promo_approved':
    case 'promo_rejected':
      page = Scaffold(
          appBar: AppBar(title: Text(tr('my_promos'))),
          body: const MyPromosTab());
      break;
    case 'message':
      page = ChatScreen(
          conversationId: data['conversation_id'] as String, title: '');
      break;
  }
  if (page != null) {
    final p = page;
    Navigator.push(context, MaterialPageRoute(builder: (_) => p));
  }
}
