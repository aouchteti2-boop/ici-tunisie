import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'art.dart' show appleGlyph;
import 'brand.dart';
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';

/// Logo animé : le pin tombe et rebondit, « Houmti » apparaît, puis le pin flotte doucement.
class Logo extends StatefulWidget {
  final double size;
  const Logo({super.key, this.size = 96});
  @override
  State<Logo> createState() => _LogoState();
}

class _LogoState extends State<Logo> with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final AnimationController _float = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));
  late final Animation<double> _drop = CurvedAnimation(parent: _intro, curve: const Interval(0, 0.55, curve: Curves.bounceOut));
  late final Animation<double> _word = CurvedAnimation(parent: _intro, curve: const Interval(0.45, 0.85, curve: Curves.easeOutBack));
  late final Animation<double> _sub = CurvedAnimation(parent: _intro, curve: const Interval(0.7, 1, curve: Curves.easeOut));

  @override
  void initState() {
    super.initState();
    _intro.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) _float.repeat(reverse: true);
    });
    _intro.forward();
  }

  @override
  void dispose() {
    _intro.dispose();
    _float.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return AnimatedBuilder(
      animation: Listenable.merge([_intro, _float]),
      builder: (context, _) {
        final drop = _drop.value;
        final lift = _float.isAnimating ? Curves.easeInOut.transform(_float.value) * s * 0.07 : 0.0;
        final word = _word.value;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: s,
            height: s * 1.08,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
              Positioned(
                bottom: 0,
                child: Opacity(
                  opacity: (0.18 * drop * (1 - lift / (s * 0.14))).clamp(0.0, 1.0),
                  child: Container(
                    width: s * 0.46 * (0.5 + 0.5 * drop) * (1 - lift / s),
                    height: s * 0.08,
                    decoration: BoxDecoration(color: Colors.black, borderRadius: BorderRadius.circular(s)),
                  ),
                ),
              ),
              Positioned(
                bottom: s * 0.04,
                child: Transform.translate(
                  offset: Offset(0, -(1 - drop) * s * 1.3 - lift),
                  child: ShinyLogo(size: s),
                ),
              ),
            ]),
          ),
          Transform.scale(
            scale: 0.6 + 0.4 * word,
            child: Opacity(
              opacity: word.clamp(0.0, 1.0),
              child: Text(tr('brand'), style: TextStyle(color: AppColors.text, fontSize: s * 0.42, fontWeight: FontWeight.w900, letterSpacing: -0.5, height: 1.15)),
            ),
          ),
          Opacity(
            opacity: _sub.value.clamp(0.0, 1.0),
            child: Text(tr('tagline'), style: TextStyle(color: AppColors.textSecondary, fontSize: s * 0.14, fontWeight: FontWeight.w500)),
          ),
        ]);
      },
    );
  }
}

/// Petit logo pour la barre du haut : le pin saute une fois à l'ouverture.
class LogoMark extends StatelessWidget {
  const LogoMark({super.key});
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 900),
        curve: Curves.bounceOut,
        builder: (context, v, child) => Row(mainAxisSize: MainAxisSize.min, children: [
          Transform.translate(offset: Offset(0, -(1 - v) * 24), child: const ShinyLogo(size: 32)),
          const SizedBox(width: 6),
          Opacity(
            opacity: v.clamp(0.0, 1.0),
            child: Text(tr('brand'), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.3, color: AppColors.text)),
          ),
        ]),
      );
}

/// Bouton principal : grand, clair, avec effet à l'appui et vibration légère.
class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool secondary;
  final IconData? icon;
  const AppButton({super.key, required this.label, this.onPressed, this.loading = false, this.secondary = false, this.icon});

  @override
  Widget build(BuildContext context) {
    final action = onPressed;
    final VoidCallback? cb = (loading || action == null)
        ? null
        : () {
            tapFeedback();
            action();
          };
    final Widget child = AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      child: loading
          ? SizedBox(
              key: const ValueKey('loading'),
              height: 22,
              width: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primary),
            )
          : Row(key: const ValueKey('label'), mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 22), const SizedBox(width: 10)],
              Flexible(child: Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis)),
            ]),
    );
    if (secondary) {
      return Pressable(
        enabled: cb != null,
        child: SizedBox(width: double.infinity, height: 56, child: OutlinedButton(onPressed: cb, child: child)),
      );
    }
    // Bouton principal : vert citron Houmti plein, texte noir gras (bien visible), sans dégradé
    final lit = action != null;
    return Pressable(
      enabled: cb != null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: double.infinity,
        height: 56,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          color: lit ? AppColors.accent : AppColors.border,
          boxShadow: lit ? [BoxShadow(color: AppColors.accentDark.withValues(alpha: 0.35), blurRadius: 14, offset: const Offset(0, 6))] : null,
        ),
        child: FilledButton(
          style: ButtonStyle(
            backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
            shadowColor: const WidgetStatePropertyAll(Colors.transparent),
            elevation: const WidgetStatePropertyAll(0),
            foregroundColor: WidgetStatePropertyAll(lit ? AppColors.onAccent : AppColors.textSecondary),
            textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
            shape: WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: BorderRadius.circular(18))),
          ),
          onPressed: cb,
          child: child,
        ),
      ),
    );
  }
}

class AppField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final bool obscure;
  final TextInputType? keyboard;
  final bool enabled;
  final int maxLines;
  const AppField({super.key, required this.controller, required this.label, this.validator, this.obscure = false, this.keyboard, this.enabled = true, this.maxLines = 1});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: controller,
          validator: validator,
          obscureText: obscure,
          keyboardType: keyboard,
          enabled: enabled,
          maxLines: obscure ? 1 : maxLines,
          decoration: InputDecoration(labelText: label),
        ),
      );
}

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  const StatusBadge({super.key, required this.label, this.color = AppColors.green});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 12)),
      );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const EmptyState({super.key, required this.icon, required this.message});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(appleGlyph(icon), size: 56, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: TextStyle(color: AppColors.textSecondary)),
          ]),
        ),
      );
}

void showMsg(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? AppColors.error : AppColors.green));
}

/// Bouton rond bien visible (messages, notifications…) avec pastille du nombre de nouveautés.
class RoundAction extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final int badge;
  final VoidCallback onTap;
  const RoundAction({super.key, required this.icon, required this.tooltip, required this.onTap, this.badge = 0});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Tooltip(
          message: tooltip,
          child: Pressable(
            scale: 0.9,
            // Sans cercle de fond : icône fine style iOS + pastille du nombre
            child: Material(
              color: Colors.transparent,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () {
                  tapFeedback();
                  onTap();
                },
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: Center(
                    child: Badge(
                      isLabelVisible: badge > 0,
                      backgroundColor: AppColors.accent,
                      textColor: Colors.white,
                      label: Text(badge > 9 ? '9+' : '$badge', style: const TextStyle(fontWeight: FontWeight.w800)),
                      child: Icon(appleIcon(icon), size: 26, color: AppColors.text),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}


/// Équivalent « Apple » (SF Symbols / Cupertino) des icônes des boutons du haut.
IconData appleIcon(IconData i) {
  if (i == Icons.notifications_rounded || i == Icons.notifications_none_rounded) return CupertinoIcons.bell;
  if (i == Icons.chat_bubble_rounded || i == Icons.chat_bubble_outline_rounded) return CupertinoIcons.chat_bubble_2;
  if (i == Icons.shopping_bag_rounded || i == Icons.shopping_bag_outlined) return CupertinoIcons.bag;
  if (i == Icons.shopping_cart_rounded || i == Icons.shopping_cart_outlined) return CupertinoIcons.cart;
  return i;
}


/// Logo Houmti animé : il « respire » doucement et un reflet lumineux le traverse toutes les quelques secondes.
class ShinyLogo extends StatefulWidget {
  final double size;
  final Color color;
  const ShinyLogo({super.key, this.size = 32, this.color = AppColors.accent});
  @override
  State<ShinyLogo> createState() => _ShinyLogoState();
}

class _ShinyLogoState extends State<ShinyLogo> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 4200))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) {
          final v = _c.value;
          // Respiration : 1 → 1.06 → 1 au début du cycle
          final breathe = v < 0.3 ? 1 + 0.06 * Curves.easeInOut.transform(1 - ((v / 0.15) - 1).abs()) : 1.0;
          // Reflet : passe de gauche à droite entre 30 % et 60 % du cycle
          final shine = ((v - 0.3) / 0.3).clamp(0.0, 1.0);
          return Transform.scale(
            scale: breathe,
            child: ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment(-1.5 + 3 * shine, -0.4),
                end: Alignment(-0.9 + 3 * shine, 0.4),
                colors: shine <= 0 || shine >= 1
                    ? const [Colors.transparent, Colors.transparent]
                    : [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.75), Colors.white.withValues(alpha: 0)],
                stops: shine <= 0 || shine >= 1 ? null : const [0.0, 0.5, 1.0],
              ).createShader(r),
              child: child,
            ),
          );
        },
        child: IciMark(size: widget.size, color: widget.color),
      );
}
