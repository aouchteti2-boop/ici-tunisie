import 'package:flutter/material.dart';

// =====================================================================================
// Logo Lena (sac + pin argentés). Image officielle : assets/brand/lena_mark.png
// [withBg] : carré noir arrondi (icône de l'app) ; sinon la marque seule,
//            argentée sur fond sombre, graphite sur fond clair.
// [animate] : entrée (apparition + léger zoom) puis un reflet lumineux qui passe de temps en temps.
// =====================================================================================

class LenaLogo extends StatefulWidget {
  final double size;
  final bool withBg;
  final bool animate;
  const LenaLogo({super.key, this.size = 48, this.withBg = true, this.animate = true});
  @override
  State<LenaLogo> createState() => _LenaLogoState();
}

class _LenaLogoState extends State<LenaLogo> with TickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  late final AnimationController _shine =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 4200));

  @override
  void initState() {
    super.initState();
    final reduce = WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations;
    if (widget.animate && !reduce) {
      _intro.forward().whenComplete(() {
        if (mounted) _shine.repeat();
      });
    } else {
      _intro.value = 1;
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _shine.dispose();
    super.dispose();
  }

  Widget _mark(bool dark) => Image.asset(
        dark ? 'assets/brand/lena_mark.png' : 'assets/brand/lena_mark_dark.png',
        fit: BoxFit.contain,
        filterQuality: FilterQuality.medium,
        gaplessPlayback: true,
      );

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final onDark = widget.withBg || Theme.of(context).brightness == Brightness.dark;
    Widget body = widget.withBg
        ? Container(
            width: s,
            height: s,
            padding: EdgeInsets.all(s * 0.15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(s * 0.23),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF232325), Color(0xFF09090A)],
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.10), width: s > 40 ? 1 : 0.6),
            ),
            child: _mark(true),
          )
        : SizedBox(width: s, height: s, child: _mark(onDark));

    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_intro, _shine]),
        child: body,
        builder: (_, child) {
          final t = Curves.easeOutBack.transform(_intro.value.clamp(0.0, 1.0));
          // Reflet : passe pendant les 25 % premiers de la boucle, puis repos
          final p = _shine.isAnimating ? (_shine.value / 0.25) : 2.0;
          Widget c = child!;
          if (p <= 1.0) {
            c = ShaderMask(
              blendMode: BlendMode.srcATop,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment(-1.6 + 3.2 * p, -1),
                end: Alignment(-0.9 + 3.2 * p, 1),
                colors: [Colors.transparent, Colors.white.withValues(alpha: 0.55), Colors.transparent],
              ).createShader(r),
              child: c,
            );
          }
          return Opacity(
            opacity: _intro.value.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.86 + 0.14 * t, child: c),
          );
        },
      ),
    );
  }
}
