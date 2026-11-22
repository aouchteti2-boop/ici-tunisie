import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';

String _two(int v) => v.toString().padLeft(2, '0');

/// jj/mm/aaaa hh:mm (heure locale du téléphone)
String fmtDateTime(String? iso) {
  final d = DateTime.tryParse(iso ?? '')?.toLocal();
  if (d == null) return '';
  return '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:${_two(d.minute)}';
}

String fmtHm(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

Color bookingColor(String s) {
  switch (s) {
    case 'completed':
    case 'paid':
      return AppColors.green;
    case 'scheduled':
      return AppColors.primary;
    case 'pro_on_way':
    case 'in_progress':
    case 'awaiting_confirmation':
    case 'payment_pending':
      return AppColors.warning;
    case 'disputed':
      return AppColors.error;
    default:
      return AppColors.textSecondary;
  }
}

Widget bookingChip(String status) => StatusBadge(label: tr('bs_$status'), color: bookingColor(status));

class BookingsRepo {
  /// Créneaux libres d'un professionnel sur les 14 prochains jours (heure locale).
  static Future<List<DateTime>> slots(String proId, {int days = 14}) async {
    final now = DateTime.now();
    final from = '${now.year}-${_two(now.month)}-${_two(now.day)}';
    final data = await supabase.rpc('available_slots', params: {'p_professional': proId, 'p_from': from, 'p_days': days, 'p_duration': 120});
    return [for (final r in data as List) DateTime.parse((r as Map)['slot_start'] as String).toLocal()];
  }

  static Future<String> create(String requestId, DateTime startsAt) async {
    final id = await supabase.rpc('create_booking', params: {'p_request_id': requestId, 'p_starts_at': startsAt.toUtc().toIso8601String()});
    return id as String;
  }

  static Future<void> requestReschedule(String bookingId, DateTime startsAt) =>
      supabase.rpc('request_booking_reschedule', params: {
        'p_booking': bookingId,
        'p_new_start': startsAt.toUtc().toIso8601String(),
      });

  static Future<void> rescheduleAction(String requestId, String action) =>
      supabase.rpc('booking_reschedule_action', params: {
        'p_request': requestId,
        'p_action': action,
      });

  static Future<void> action(String bookingId, String action, {String? reason}) =>
      supabase.rpc('booking_action', params: {'p_booking_id': bookingId, 'p_action': action, 'p_reason': reason});
}
