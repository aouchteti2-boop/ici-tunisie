import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:url_launcher/url_launcher.dart';
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';
import 'widgets.dart';
import 'art.dart';

/// Appeler un commerce (ouvre le téléphone).
Future<void> callPhone(BuildContext context, String? phone) async {
  if (phone == null || phone.isEmpty) return;
  tapFeedback();
  final ok = await launchUrl(Uri(scheme: 'tel', path: phone));
  if (!ok && context.mounted) showMsg(context, tr('error_generic'), error: true);
}

/// Itinéraire vers un commerce (ouvre Google Maps ou l'application de cartes du téléphone, gratuitement).
Future<void> openDirections(BuildContext context, num? lat, num? lng, {String? address}) async {
  final dest = lat != null && lng != null
      ? '$lat,$lng'
      : (address ?? '').trim().isEmpty
          ? null
          : Uri.encodeComponent(address!.trim());
  if (dest == null) return;
  tapFeedback();
  // dir_action=navigate : le guidage démarre tout de suite dans Google Maps
  final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$dest&travelmode=driving&dir_action=navigate');
  final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showMsg(context, tr('error_generic'), error: true);
}

/// Même chose avec Waze (beaucoup de livreurs l'utilisent)
Future<void> openWaze(BuildContext context, num? lat, num? lng, {String? address}) async {
  final q = lat != null && lng != null
      ? 'll=$lat,$lng'
      : (address ?? '').trim().isEmpty
          ? null
          : 'q=${Uri.encodeComponent(address!.trim())}';
  if (q == null) return;
  tapFeedback();
  final ok = await launchUrl(Uri.parse('https://waze.com/ul?$q&navigate=yes'), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showMsg(context, tr('error_generic'), error: true);
}

/// Écrire au commerce sur WhatsApp (commande, question…), gratuit.
Future<void> openWhatsApp(BuildContext context, String? phone) async {
  if (phone == null || phone.isEmpty) return;
  tapFeedback();
  final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
  final ok = await launchUrl(Uri.parse('https://wa.me/$digits'), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showMsg(context, tr('error_generic'), error: true);
}

/// Adresse publique de l'application web (site vitrine sur lena.tn, application sur /app).
const houmtiSiteUrl = 'https://lena.tn/app';

/// Partager un texte (offre, boutique) : WhatsApp ou copier le texte. Sans paquet supplémentaire.
Future<void> shareText(BuildContext context, String text) async {
  tapFeedback();
  final full = '$text\n$houmtiSiteUrl';
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const ArtIcon(Icons.chat_rounded),
            title: Text(tr('share_whatsapp')),
            onTap: () async {
              Navigator.pop(ctx);
              await launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(full)}'),
                  mode: LaunchMode.externalApplication);
            },
          ),
          ListTile(
            leading: const ArtIcon(Icons.copy_rounded),
            title: Text(tr('share_copy')),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: full));
              if (ctx.mounted) Navigator.pop(ctx);
              if (context.mounted) showMsg(context, tr('share_copied'));
            },
          ),
        ]),
      ),
    ),
  );
}

/// Pastille « Ouvert » / « Fermé ».
class OpenBadge extends StatelessWidget {
  final bool open;
  const OpenBadge({super.key, required this.open});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: open ? AppColors.soft : AppColors.surface, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.circle, size: 8, color: open ? AppColors.green : AppColors.textSecondary),
          const SizedBox(width: 4),
          Text(open ? tr('open_now') : tr('closed_now'),
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: open ? AppColors.green : AppColors.textSecondary)),
        ]),
      );
}

/// Boutons d'un commerce : Appeler + Itinéraire.
class CommerceActions extends StatelessWidget {
  final Map<String, dynamic> pro;
  final bool compact;
  const CommerceActions({super.key, required this.pro, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final phone = pro['public_phone'] as String?;
    final exact = pro['is_exact'] == true;
    final h = compact ? 34.0 : 52.0;
    final style = TextStyle(fontSize: compact ? 13 : 15, fontWeight: FontWeight.w800);
    return Row(children: [
      if (phone != null && phone.isNotEmpty)
        Expanded(
          child: SizedBox(
            height: h,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), textStyle: style),
              onPressed: () => callPhone(context, phone),
              icon: Icon(Icons.call_rounded, size: compact ? 16 : 20),
              label: Text(tr('call')),
            ),
          ),
        ),
      if (phone != null && phone.isNotEmpty && !compact) ...[
        const SizedBox(width: 8),
        SizedBox(
          height: h,
          width: h,
          child: IconButton.filled(
            tooltip: 'WhatsApp',
            style: IconButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: AppColors.onAccent),
            onPressed: () => openWhatsApp(context, phone),
            icon: const Icon(Icons.chat_bubble_rounded),
          ),
        ),
      ],
      if (phone != null && phone.isNotEmpty && exact) const SizedBox(width: 8),
      if (exact)
        Expanded(
          child: SizedBox(
            height: h,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10), textStyle: style),
              onPressed: () => openDirections(context, pro['latitude'] as num?, pro['longitude'] as num?),
              icon: Icon(Icons.directions_rounded, size: compact ? 16 : 20),
              label: Text(tr('directions')),
            ),
          ),
        ),
    ]);
  }
}


/// Ajoute un rendez-vous à l'agenda du téléphone (Google Agenda), avec un rappel.
Future<void> addToCalendar(BuildContext context,
    {required String title, required DateTime start, required DateTime end, String details = ''}) async {
  String f(DateTime d) {
    final u = d.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${u.year}${two(u.month)}${two(u.day)}T${two(u.hour)}${two(u.minute)}00Z';
  }

  final uri = Uri.https('calendar.google.com', '/calendar/render', {
    'action': 'TEMPLATE',
    'text': title,
    'dates': '${f(start)}/${f(end)}',
    'details': details,
  });
  try {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) throw 'ko';
  } catch (_) {
    if (context.mounted) showMsg(context, tr('error_generic'), error: true);
  }
}
