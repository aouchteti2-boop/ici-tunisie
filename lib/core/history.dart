import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'config.dart';
import 'l10n.dart';
import 'theme.dart';
import 'widgets.dart';

/// Historique (client, commerçant ou pro) : chacun efface de SON historique un élément terminé,
/// ou tout ce qui est terminé d'un type. Rien n'est supprimé chez l'autre personne.
/// Types : 'order' (commandes), 'cbooking' (réservations commerce), 'booking' (rendez-vous pros),
/// 'request' (demandes de devis du client), 'assignment' (demandes reçues par le pro), 'wallet' (portefeuille).
class ClientHistory {
  ClientHistory._();

  /// Identifiants déjà effacés pour ce type.
  static Future<Set<String>> hidden(String kind) async {
    try {
      final rows = await supabase
          .from('client_hidden_items')
          .select('item_id')
          .eq('user_id', supabase.auth.currentUser!.id)
          .eq('kind', kind);
      return {for (final r in rows) r['item_id'] as String};
    } catch (_) {
      return {};
    }
  }

  static Future<bool> _confirm(BuildContext context, String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(tr('hist_delete')),
          ),
        ],
      ),
    );
    return ok == true;
  }

  /// Efface un élément (après confirmation). true si c'est fait.
  static Future<bool> hide(BuildContext context, String kind, String id) async {
    if (!await _confirm(context, tr('hist_delete_one_title'), tr('hist_delete_one_body'))) return false;
    try {
      await supabase.rpc('hide_from_history', params: {'p_kind': kind, 'p_id': id});
      if (context.mounted) showMsg(context, tr('hist_deleted'));
      return true;
    } catch (e) {
      final m = RegExp(r'message: ([^,]+)').firstMatch(e.toString());
      if (context.mounted) showMsg(context, m?.group(1) ?? tr('error_generic'), error: true);
      return false;
    }
  }

  /// « Tout effacer » (seulement ce qui est terminé ou annulé). true si c'est fait.
  static Future<bool> clear(BuildContext context, String kind) async {
    if (!await _confirm(context, tr('hist_clear_title'), tr('hist_clear_body'))) return false;
    try {
      await supabase.rpc('clear_history', params: {'p_kind': kind});
      if (context.mounted) showMsg(context, tr('hist_cleared'));
      return true;
    } catch (_) {
      if (context.mounted) showMsg(context, tr('error_generic'), error: true);
      return false;
    }
  }
}

/// Petite poubelle « Effacer » pour un élément d'historique.
class HistoryDeleteButton extends StatelessWidget {
  final VoidCallback onPressed;
  const HistoryDeleteButton({super.key, required this.onPressed});
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tr('hist_delete'),
        visualDensity: VisualDensity.compact,
        onPressed: onPressed,
        icon: Icon(CupertinoIcons.trash, color: AppColors.textSecondary, size: 22),
      );
}

/// Barre « Historique · Tout effacer » en haut d'une liste.
class ClearHistoryBar extends StatelessWidget {
  final VoidCallback onClear;
  final String? label;
  const ClearHistoryBar({super.key, required this.onClear, this.label});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Expanded(
            child: Text(label ?? tr('hist_title'),
                style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w700)),
          ),
          TextButton.icon(
            onPressed: onClear,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            icon: const Icon(CupertinoIcons.trash, size: 20),
            label: Text(tr('hist_clear')),
          ),
        ]),
      );
}
