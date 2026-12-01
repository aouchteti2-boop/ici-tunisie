import 'package:flutter/material.dart';
import 'config.dart';
import 'icons.dart';
import 'theme.dart';

/// Photo de la catégorie (ajoutée depuis l'administration). Sans photo : l'illustration Houmti
/// de la catégorie (assets/categories), sinon une icône sur un fond coloré.
String? categoryPhotoUrl(Map<String, dynamic> c) {
  final p = c['image_path'] as String?;
  if (p == null || p.isEmpty) return null;
  return supabase.storage.from('category-images').getPublicUrl(p);
}

const Map<String, (String, Color)> _looks = {
  'plomberie': ('🚰', Color(0xFFE0F2FE)),
  'electricite': ('⚡', Color(0xFFFEF9C3)),
  'climatisation-chauffage': ('❄️', Color(0xFFE0F7FA)),
  'menage-nettoyage': ('🧹', Color(0xFFF3E8FF)),
  'reparation-bricolage': ('🛠️', Color(0xFFFFEDD5)),
  'peinture-decoration': ('🎨', Color(0xFFFCE7F3)),
  'menuiserie': ('🪚', Color(0xFFFEF3C7)),
  'serrurerie': ('🔑', Color(0xFFF1F5F9)),
  'jardinage': ('🌿', Color(0xFFF6E3E8)),
  'demenagement': ('📦', Color(0xFFFFEDD5)),
  'transport-livraison': ('🚚', Color(0xFFE0E7FF)),
  'informatique': ('💻', Color(0xFFE0F2FE)),
  'electromenager': ('🧺', Color(0xFFF1F5F9)),
  'beaute-bien-etre': ('💇', Color(0xFFFCE7F3)),
  'photo-evenements': ('📸', Color(0xFFEDE9FE)),
  'cours-formation': ('📚', Color(0xFFFEF9C3)),
  'services-automobiles': ('🚗', Color(0xFFFEE2E2)),
  'services-domicile': ('🏠', Color(0xFFFDECEC)),
  'travaux-renovation': ('🏗️', Color(0xFFFFEDD5)),
  'autres': ('✨', Color(0xFFF4F4F5)),
  // Commerces
  'restaurants': ('🍽️', Color(0xFFFFEDD5)),
  'cafes': ('☕', Color(0xFFF5E6D3)),
  'patisseries': ('🍰', Color(0xFFFCE7F3)),
  'boulangeries': ('🥖', Color(0xFFFEF3C7)),
  'fruits-legumes': ('🥬', Color(0xFFF6E3E8)),
  'epiceries': ('🛒', Color(0xFFE0F2FE)),
  'supermarches': ('🏬', Color(0xFFE0E7FF)),
  'boucheries': ('🥩', Color(0xFFFEE2E2)),
  'poissonneries': ('🐟', Color(0xFFE0F7FA)),
  'pharmacies': ('💊', Color(0xFFF6E3E8)),
  'lavage-auto': ('🚿', Color(0xFFE0F2FE)),
  'coiffure': ('💈', Color(0xFFF3E8FF)),
  'vetements': ('👕', Color(0xFFFCE7F3)),
  'telephonie': ('📱', Color(0xFFF1F5F9)),
  'quincaillerie': ('🔩', Color(0xFFF1F5F9)),
  'librairies': ('📖', Color(0xFFFEF9C3)),
  'fleuristes': ('💐', Color(0xFFFCE7F3)),
  'autres-commerces': ('🏪', Color(0xFFFDECEC)),
};

/// Émoji et couleur de fond d'une catégorie (par son identifiant).
(String, Color) categoryLook(Map<String, dynamic> c) =>
    _looks[c['slug']] ?? ('🧰', AppColors.soft);

class CategoryVisual extends StatelessWidget {
  final Map<String, dynamic> category;
  final double size;
  final double radius;
  const CategoryVisual(
      {super.key, required this.category, this.size = 56, this.radius = 14});

  @override
  Widget build(BuildContext context) {
    final url = categoryPhotoUrl(category);
    final bg = categoryLook(category).$2;
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppColors.border),
      ),
      child: Icon(
        iconFor(category['icon']?.toString()),
        size: size * 0.4,
        color: AppColors.primary,
      ),
    );
    // Illustration Houmti (assets/categories/<slug>.png) si la catégorie n'a pas de photo réelle
    final slug = category['slug']?.toString();
    final illustration = slug == null || slug.isEmpty
        ? fallback
        : ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Image.asset(
              'assets/categories/$slug.png',
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stack) => fallback,
            ),
          );
    if (url == null) return illustration;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stack) => illustration,
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : Container(width: size, height: size, color: bg),
      ),
    );
  }
}
