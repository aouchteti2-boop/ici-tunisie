import 'package:flutter/material.dart';
import 'config.dart';
import 'icons.dart';
import 'theme.dart';

/// Photo de la catégorie (ajoutée depuis l'administration). Sans photo : grande icône sur fond coloré.
String? categoryPhotoUrl(Map<String, dynamic> c) {
  final p = c['image_path'] as String?;
  if (p == null || p.isEmpty) return null;
  return supabase.storage.from('category-images').getPublicUrl(p);
}

class CategoryVisual extends StatelessWidget {
  final Map<String, dynamic> category;
  final double size;
  final double radius;
  const CategoryVisual({super.key, required this.category, this.size = 56, this.radius = 14});

  @override
  Widget build(BuildContext context) {
    final url = categoryPhotoUrl(category);
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(radius)),
      child: Icon(iconFor(category['icon'] as String?), color: AppColors.primary, size: size * 0.5),
    );
    if (url == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => fallback,
        loadingBuilder: (context, child, progress) => progress == null ? child : Container(width: size, height: size, color: const Color(0xFFF1F1F3)),
      ),
    );
  }
}
