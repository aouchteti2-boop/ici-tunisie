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
  'plomberie': ('🚰', Color(0xFFF2F2F2)),
  'electricite': ('⚡', Color(0xFFFDECEA)),
  'climatisation-chauffage': ('❄️', Color(0xFFF2F2F2)),
  'menage-nettoyage': ('🧹', Color(0xFFF2F2F2)),
  'reparation-bricolage': ('🛠️', Color(0xFFFDECEA)),
  'peinture-decoration': ('🎨', Color(0xFFFDECEA)),
  'menuiserie': ('🪚', Color(0xFFFDECEA)),
  'serrurerie': ('🔑', Color(0xFFF2F2F2)),
  'jardinage': ('🌿', Color(0xFFFDECEA)),
  'demenagement': ('📦', Color(0xFFFDECEA)),
  'transport-livraison': ('🚚', Color(0xFFF2F2F2)),
  'informatique': ('💻', Color(0xFFF2F2F2)),
  'electromenager': ('🧺', Color(0xFFF2F2F2)),
  'beaute-bien-etre': ('💇', Color(0xFFFDECEA)),
  'photo-evenements': ('📸', Color(0xFFF2F2F2)),
  'cours-formation': ('📚', Color(0xFFFDECEA)),
  'services-automobiles': ('🚗', Color(0xFFFDECEA)),
  'services-domicile': ('🏠', Color(0xFFFDECEC)),
  'travaux-renovation': ('🏗️', Color(0xFFFDECEA)),
  'autres': ('✨', Color(0xFFF2F2F2)),
  // Commerces
  'restaurants': ('🍽️', Color(0xFFFDECEA)),
  'cafes': ('☕', Color(0xFFFDECEA)),
  'patisseries': ('🍰', Color(0xFFFDECEA)),
  'boulangeries': ('🥖', Color(0xFFFDECEA)),
  'fruits-legumes': ('🥬', Color(0xFFFDECEA)),
  'epiceries': ('🛒', Color(0xFFF2F2F2)),
  'supermarches': ('🏬', Color(0xFFF2F2F2)),
  'boucheries': ('🥩', Color(0xFFFDECEA)),
  'poissonneries': ('🐟', Color(0xFFF2F2F2)),
  'pharmacies': ('💊', Color(0xFFFDECEA)),
  'lavage-auto': ('🚿', Color(0xFFF2F2F2)),
  'coiffure': ('💈', Color(0xFFF2F2F2)),
  'vetements': ('👕', Color(0xFFFDECEA)),
  'telephonie': ('📱', Color(0xFFF2F2F2)),
  'quincaillerie': ('🔩', Color(0xFFF2F2F2)),
  'librairies': ('📖', Color(0xFFFDECEA)),
  'fleuristes': ('💐', Color(0xFFFDECEA)),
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
