import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../geo/geo_repo.dart';
import '../search/search_repo.dart';

/// Les erreurs « métier » du serveur (code P0001) sont déjà rédigées pour l'utilisateur.
String rpcErrMsg(Object e) {
  if (e is PostgrestException && e.code == 'P0001') return e.message;
  return tr('error_generic');
}

Color statusColor(String s) {
  switch (s) {
    case 'accepted':
      return AppColors.green;
    case 'submitted':
    case 'offers_received':
    case 'offered':
    case 'sent':
      return AppColors.primary;
    case 'pending':
      return AppColors.warning;
    default:
      return AppColors.textSecondary;
  }
}

String fmtDate(String? iso) {
  if (iso == null) return '';
  final d = DateTime.tryParse(iso)?.toLocal();
  if (d == null) return iso;
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

Future<Map<String, String>> proNames(Iterable<String> ids) async {
  final list = ids.toSet().toList();
  if (list.isEmpty) return {};
  final rows = await SearchRepo.search(SearchFilters(), ids: list, limit: 50);
  return {for (final r in rows) r['user_id'] as String: (r['business_name'] as String?) ?? ''};
}

class RequestsRepo {
  /// Met à jour les demandes et devis expirés (sans erreur visible si cela échoue).
  static Future<void> expire() async {
    try {
      await supabase.rpc('expire_requests');
    } catch (_) {}
  }

  static Future<String> createQuote({
    required String categoryId,
    String? subcategoryId,
    String? serviceType,
    required String description,
    required String urgency,
    required DbRow address,
    DateTime? date,
    String? slot,
    required List<String> proIds,
    required List<Map<String, dynamic>> attachments,
  }) async {
    String? n(dynamic v) => (v is String && v.trim().isNotEmpty) ? v.trim() : null;
    String? day;
    if (date != null) {
      String two(int v) => v.toString().padLeft(2, '0');
      day = '${date.year}-${two(date.month)}-${two(date.day)}';
    }
    final id = await supabase.rpc('create_quote_request', params: {
      'p_category': categoryId,
      'p_subcategory': subcategoryId,
      'p_service_type': n(serviceType),
      'p_description': description,
      'p_urgency': urgency,
      'p_governorate': address['governorate_id'],
      'p_delegation': address['delegation_id'],
      'p_locality': (address['locality'] as String?) ?? '',
      'p_street': address['street'],
      'p_complement': n(address['complement']),
      'p_instructions': n(address['instructions']),
      'p_date': day,
      'p_slot': slot,
      'p_pro_ids': proIds,
      'p_attachments': attachments,
    });
    return id as String;
  }

  static Future<void> submitOffer({
    required String requestId,
    required List<Map<String, dynamic>> items,
    int? delayDays,
    int? validDays,
    String? message,
    String? conditions,
  }) async {
    await supabase.rpc('submit_offer', params: {
      'p_request_id': requestId,
      'p_items': items,
      'p_delay_days': delayDays,
      'p_valid_days': validDays,
      'p_message': message,
      'p_conditions': conditions,
    });
  }

  static Future<void> declineRequest(String requestId, String? reason) =>
      supabase.rpc('decline_request', params: {'p_request_id': requestId, 'p_reason': reason});
  static Future<void> acceptOffer(String offerId) => supabase.rpc('accept_offer', params: {'p_offer_id': offerId});
  static Future<void> declineOffer(String offerId) => supabase.rpc('decline_offer', params: {'p_offer_id': offerId});
  static Future<void> cancelRequest(String requestId) => supabase.rpc('cancel_request', params: {'p_request_id': requestId});
}

/// Photo privée d'une demande (lien signé valable 1 heure).
class SignedImage extends StatelessWidget {
  final String path;
  final double size;
  const SignedImage({super.key, required this.path, this.size = 72});

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: supabase.storage.from('request-files').createSignedUrl(path, 3600),
        builder: (_, s) {
          if (s.hasError) return SizedBox(width: size, height: size, child: const Icon(Icons.broken_image_outlined));
          final url = s.data;
          if (url == null) return SizedBox(width: size, height: size, child: const ColoredBox(color: Color(0xFFE2E2E2)));
          return InkWell(
            onTap: () => showDialog<void>(context: context, builder: (_) => Dialog(child: Image.network(url, fit: BoxFit.contain))),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(url, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => SizedBox(width: size, height: size, child: const Icon(Icons.broken_image_outlined))),
            ),
          );
        },
      );
}

Widget kv(String k, String v) => Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(k, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
        Text(v),
      ]),
    );

Widget sectionTitle(BuildContext context, String t) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(t, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
    );

BoxDecoration cardBox() => BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: const Color(0xFFE2E2E2)));

/// Pastille de statut traduite : prefix = rs (demande), as (destinataire), os (devis).
Widget statusChip(String prefix, String status) => StatusBadge(label: tr('${prefix}_$status'), color: statusColor(status));
