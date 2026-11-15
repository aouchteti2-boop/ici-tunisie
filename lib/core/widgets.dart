import 'package:flutter/material.dart';
import 'theme.dart';

class Logo extends StatelessWidget {
  const Logo({super.key});
  @override
  Widget build(BuildContext context) => Column(children: [
        Container(
          width: 88,
          height: 88,
          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(24)),
          alignment: Alignment.center,
          child: const Text('ICI', style: TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 10),
        const Text('TUNISIE', style: TextStyle(color: AppColors.goldDark, fontWeight: FontWeight.w700, letterSpacing: 3)),
      ]);
}

class AppButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final bool secondary;
  const AppButton({super.key, required this.label, this.onPressed, this.loading = false, this.secondary = false});

  @override
  Widget build(BuildContext context) {
    final cb = loading ? null : onPressed;
    final child = loading
        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : Text(label);
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: secondary ? OutlinedButton(onPressed: cb, child: child) : FilledButton(onPressed: cb, child: child),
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
            Icon(icon, size: 56, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
          ]),
        ),
      );
}

void showMsg(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? AppColors.error : AppColors.green));
}
