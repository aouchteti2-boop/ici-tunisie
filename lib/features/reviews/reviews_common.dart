import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../requests/requests_common.dart';

/// Étoiles en lecture seule (ex. 4.5 = 4 étoiles et demie).
class Stars extends StatelessWidget {
  final double value;
  final double size;
  const Stars({super.key, required this.value, this.size = 16});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          Icon(value >= i ? Icons.star : (value >= i - 0.5 ? Icons.star_half : Icons.star_border), size: size, color: AppColors.warning),
      ]);
}

/// Sélecteur de note de 1 à 5.
class StarPicker extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const StarPicker({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            iconSize: 36,
            padding: EdgeInsets.zero,
            onPressed: () => onChanged(i),
            icon: Icon(value >= i ? Icons.star : Icons.star_border, color: AppColors.warning),
          ),
      ]);
}

/// Signaler un avis, une conversation ou un professionnel (C35, P25).
Future<void> showReportDialog(BuildContext context, {required String type, required String targetId}) async {
  var reason = 'abusive';
  final details = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('report')),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        DropdownButtonFormField<String>(
          initialValue: reason,
          isExpanded: true,
          decoration: InputDecoration(labelText: tr('report_reason')),
          items: [for (final r in ['abusive', 'spam', 'fraud', 'inappropriate', 'other']) DropdownMenuItem(value: r, child: Text(tr('rr_$r')))],
          onChanged: (v) => reason = v ?? reason,
        ),
        const SizedBox(height: 12),
        TextField(controller: details, maxLines: 3, decoration: InputDecoration(labelText: tr('details_opt'))),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
        TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('send'))),
      ],
    ),
  );
  final text = details.text.trim();
  details.dispose();
  if (ok != true) return;
  try {
    await supabase.rpc('report_content', params: {'p_type': type, 'p_target': targetId, 'p_reason': reason, 'p_details': text.isEmpty ? null : text});
    if (context.mounted) showMsg(context, tr('report_sent'));
  } catch (e) {
    if (context.mounted) showMsg(context, rpcErrMsg(e), error: true);
  }
}
