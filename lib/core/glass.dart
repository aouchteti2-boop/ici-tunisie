import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'theme.dart';

/// Effet « verre dépoli » (comme iOS) : flou de ce qui est derrière + voile translucide + liseré lumineux.
class Glass extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final double opacity;
  final EdgeInsetsGeometry? padding;
  final Color? tint;
  final bool shadow;
  const Glass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(26)),
    this.blur = 22,
    this.opacity = 0.72,
    this.padding,
    this.tint,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.dark;
    final base = tint ?? (dark ? const Color(0xFF2C2C2E) : Colors.white);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: (dark ? Colors.black : AppColors.accent).withValues(alpha: dark ? 0.45 : 0.12),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  base.withValues(alpha: (opacity + 0.12).clamp(0, 1)),
                  base.withValues(alpha: opacity),
                ],
              ),
              border: Border.all(
                color: dark ? Colors.white.withValues(alpha: 0.10) : Colors.white.withValues(alpha: 0.85),
                width: 1,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Barre du bas flottante en verre, aux bords arrondis.
class GlassNavBar extends StatelessWidget {
  final Widget child;
  const GlassNavBar({super.key, required this.child});

  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 6),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
          child: Glass(
            borderRadius: BorderRadius.circular(30),
            opacity: AppTheme.dark ? 0.78 : 0.82,
            child: MediaQuery.removePadding(context: context, removeBottom: true, child: child),
          ),
        ),
      );
}

/// Dégradé de la marque (bleu nuit, très léger) pour les en-têtes : toujours foncé, texte blanc dessus.
const brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF2F7BEA), Color(0xFF1565D8), Color(0xFF0E4FB0)],
);

/// Dégradé orange (harissa) pour les cartes d'appel à l'action
const warmGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFF7A45), Color(0xFFF2551D), Color(0xFFC2410C)],
);

/// Dégradé bleu nuit
const nightGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF1B3358), Color(0xFF0B1F3A)],
);

/// Arrondi du bas des barres du haut
const appBarRadius = BorderRadius.vertical(bottom: Radius.circular(26));

/// Fond « verre » des barres du haut : bord du bas arrondi ; presque opaque en haut de page,
/// puis transparent (flou) dès que le contenu défile dessous (comme iOS).
class GlassBarFill extends StatefulWidget {
  const GlassBarFill({super.key});
  @override
  State<GlassBarFill> createState() => _GlassBarFillState();
}

class _GlassBarFillState extends State<GlassBarFill> {
  ScrollNotificationObserverState? _obs;
  bool _scrolled = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _obs?.removeListener(_onScroll);
    _obs = ScrollNotificationObserver.maybeOf(context);
    _obs?.addListener(_onScroll);
  }

  @override
  void dispose() {
    _obs?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return;
    final s = n.metrics.extentBefore > 4;
    if (s != _scrolled && mounted) setState(() => _scrolled = s);
  }

  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.dark;
    final top = dark ? const Color(0xFF2C2C2E) : const Color(0xFFFFFFFF);
    final bottom = dark ? const Color(0xFF1C1C1E) : const Color(0xFFFFFFFF);
    final a = _scrolled ? 0.62 : 0.97;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: appBarRadius,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: _scrolled ? 0.10 : 0.05), blurRadius: 18, offset: const Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: appBarRadius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            decoration: BoxDecoration(
              borderRadius: appBarRadius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top.withValues(alpha: a), bottom.withValues(alpha: a - 0.06)],
              ),
              border: Border.all(color: dark ? Colors.white.withValues(alpha: 0.07) : Colors.black.withValues(alpha: 0.05), width: 0.6),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

/// Barre du haut en verre, utilisée partout à la place d'AppBar : bas arrondi, transparente au défilement.
class GlassAppBar extends AppBar {
  GlassAppBar({
    super.key,
    super.title,
    super.actions,
    super.toolbarHeight,
    super.bottom,
    super.titleSpacing,
    super.automaticallyImplyLeading,
    Color? backgroundColor,
    super.foregroundColor,
    super.leading,
  }) : super(
          backgroundColor: backgroundColor ?? Colors.transparent,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          shape: const RoundedRectangleBorder(borderRadius: appBarRadius),
          flexibleSpace: backgroundColor == null ? const GlassBarFill() : null,
        );
}
