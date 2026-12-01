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
    final base = tint ?? (dark ? const Color(0xFF1C1C1C) : Colors.white);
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

/// Dégradé de la marque (noir → graphite) pour les en-têtes : toujours sombre, texte blanc dessus.
const brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF000000), Color(0xFF1C1C1E), Color(0xFF3A3A3C)],
);

/// Fond « verre » des barres du haut : flou + voile translucide + liseré fin en bas (comme iOS).
class GlassBarFill extends StatelessWidget {
  const GlassBarFill({super.key});
  @override
  Widget build(BuildContext context) {
    final dark = AppTheme.dark;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: dark
                  ? [const Color(0xF2141414), const Color(0xD90F0F0F)]
                  : [const Color(0xF7FFFFFF), const Color(0xE6FFFFFF)],
            ),
            border: Border(
                bottom: BorderSide(color: dark ? Colors.white.withValues(alpha: 0.08) : Colors.black.withValues(alpha: 0.08), width: 0.6)),
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Barre du haut en verre, utilisée partout à la place d'AppBar.
class GlassAppBar extends AppBar {
  GlassAppBar({
    super.key,
    super.title,
    super.actions,
    super.toolbarHeight,
    super.bottom,
    super.titleSpacing,
    super.automaticallyImplyLeading,
    super.backgroundColor,
    super.foregroundColor,
    super.leading,
  }) : super(flexibleSpace: backgroundColor == null ? const GlassBarFill() : null);
}
