import 'package:flutter/material.dart';

import '../../core/l10n.dart';
import '../../core/lena_route.dart';
import '../../core/theme.dart';
import '../../core/motion.dart';
import 'search_screens.dart';

/// La même barre de recherche partout (Accueil, Carte, Commandes) :
/// un seul endroit pour chercher boutiques, produits et pros.
class LenaSearchBar extends StatelessWidget {
  final bool compact;
  const LenaSearchBar({super.key, this.compact = false});

  static const _blue = Color(0xFF1565D8);

  @override
  Widget build(BuildContext context) {
    final h = compact ? 46.0 : 54.0;
    return Semantics(
      button: true,
      label: tr('ch_search'),
      child: Pressable(
        scale: 0.98,
        child: GestureDetector(
          onTap: () {
            tapFeedback();
            Navigator.push(context, LenaRoute(builder: (_) => const SearchScreen(initial: '')));
          },
          child: Container(
            height: h,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(h / 2),
              border: Border.all(color: _blue.withValues(alpha: 0.25), width: 1.5),
              boxShadow: [BoxShadow(color: _blue.withValues(alpha: 0.10), blurRadius: 14, offset: const Offset(0, 4))],
            ),
            child: Row(children: [
              const Icon(Icons.search_rounded, color: _blue),
              const SizedBox(width: 10),
              Expanded(
                child: Text(tr('ch_search'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: compact ? 15 : 16, color: AppColors.textSecondary)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
