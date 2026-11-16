import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Petit effet « on appuie » : l'élément rétrécit légèrement pendant l'appui.
class Pressable extends StatefulWidget {
  final Widget child;
  final bool enabled;
  final double scale;
  const Pressable({super.key, required this.child, this.enabled = true, this.scale = 0.96});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (!widget.enabled && v) return;
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) => Listener(
        onPointerDown: (_) => _set(true),
        onPointerUp: (_) => _set(false),
        onPointerCancel: (_) => _set(false),
        child: AnimatedScale(
          scale: _down ? widget.scale : 1,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOut,
          child: widget.child,
        ),
      );
}

/// Apparition douce (fondu + léger glissement). [delayMs] permet de décaler plusieurs éléments.
class FadeSlideIn extends StatelessWidget {
  final Widget child;
  final int delayMs;
  final Offset from;
  const FadeSlideIn({super.key, required this.child, this.delayMs = 0, this.from = const Offset(0, 16)});

  @override
  Widget build(BuildContext context) {
    final total = 380 + delayMs;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      curve: Interval(delayMs / total, 1, curve: Curves.easeOutCubic),
      builder: (context, v, c) => Opacity(
        opacity: v.clamp(0.0, 1.0),
        child: Transform.translate(offset: Offset(from.dx * (1 - v), from.dy * (1 - v)), child: c),
      ),
      child: child,
    );
  }
}

/// Vibration légère au toucher (sans effet si le téléphone ne la gère pas).
void tapFeedback() {
  HapticFeedback.lightImpact();
}
