import 'package:flutter/material.dart';

import 'theme.dart';

/// Page de l'app. Sur ordinateur (fenêtre large) la page s'affiche centrée dans une colonne confortable,
/// sur un fond doux ; sur téléphone et tablette, rien ne change.
class LenaRoute<T> extends MaterialPageRoute<T> {
  LenaRoute({required WidgetBuilder builder, super.settings, super.maintainState, super.fullscreenDialog})
      : super(builder: (c) {
          final w = builder(c);
          final wrap = accountWrap;
          final locked = w is AccountOnly && (w as AccountOnly).accountReason != null;
          return DesktopPage(child: locked && wrap != null ? wrap(w) : w);
        });

  /// Rempli par le mode invité : un écran « réservé aux comptes » ouvert par un visiteur
  /// affiche d'abord « Se connecter », puis l'écran lui-même une fois connecté.
  static Widget Function(Widget screen)? accountWrap;
}

/// Écran qui demande un compte (ou une session invité). [accountReason] : clé de traduction
/// de la phrase qui explique pourquoi ; null = ouvert aussi aux invités.
abstract class AccountOnly {
  String? get accountReason;
}

class DesktopPage extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  const DesktopPage({super.key, required this.child, this.maxWidth = 880});

  /// Fenêtre d'ordinateur : à partir de 900 px
  static bool wide(BuildContext context) => MediaQuery.sizeOf(context).width >= 900;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.width < maxWidth + 120) return child;
    return ColoredBox(
      color: AppColors.bg,
      child: Center(
        child: Container(
          width: maxWidth,
          decoration: BoxDecoration(
            color: AppColors.bg,
            boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 30)],
          ),
          child: ClipRect(
            child: MediaQuery(data: mq.copyWith(size: Size(maxWidth, mq.size.height)), child: child),
          ),
        ),
      ),
    );
  }
}
