/// Recherche « comme on parle » : mots en français, en arabe et en derja (lettres latines)
/// pour retrouver la bonne catégorie (ex. « nghassel karhba » → Lavage auto).

/// Mots-clés par identifiant de catégorie (slug). Tout est déjà en minuscules et sans accents.
const Map<String, List<String>> categoryWords = {
  // Services
  'plomberie': ['plomb', 'robinet', 'fuite', 'tuyau', 'canalisation', 'robini', 'sbouba', 'chauffe eau', 'سباك', 'سباكة', 'حنفية', 'تسرب', 'ماء'],
  'electricite': ['electri', 'courant', 'prise', 'lampe', 'trisinti', 'trisiti', 'kahraba', 'dhaw', 'كهرب', 'ضو', 'ضوء'],
  'climatisation-chauffage': ['clim', 'climatis', 'chauffage', 'klim', 'kliim', 'mkayef', 'مكيف', 'تكييف', 'كليماتيزور', 'تدفئة'],
  'menage-nettoyage': ['menage', 'nettoy', 'femme de menage', 'tandhif', 'ndhafa', 'm3ina', 'تنظيف', 'معينة', 'نظافة'],
  'reparation-bricolage': ['bricol', 'repar', 'sla7', 'tasli7', 'sale7', 'تصليح', 'صيانة', 'اصلاح'],
  'peinture-decoration': ['peint', 'decor', 'dhahan', 'dahhan', 'boya', 'دهان', 'دهن', 'طلاء', 'ديكور'],
  'menuiserie': ['menuis', 'bois', 'porte', 'fenetre', 'najjar', 'njar', 'نجار', 'نجارة', 'خشب'],
  'serrurerie': ['serrur', 'cle ', 'cles', 'clef', 'mfte7', 'mafte7', 'قفال', 'مفتاح', 'قفل'],
  'jardinage': ['jardin', 'gazon', 'jnina', 'arbre', 'حديقة', 'جنينة', 'بستاني'],
  'demenagement': ['demenag', 'tar7il', 'ترحيل', 'نقل الاثاث'],
  'transport-livraison': ['livr', 'transport', 'camion', 'coursier', 'tawsil', 'توصيل', 'نقل', 'شاحنة'],
  'informatique': ['informat', 'ordinat', 'pc', 'laptop', 'wifi', 'internet', 'imprimante', 'حاسوب', 'كمبيوتر', 'اعلامية'],
  'electromenager': ['electromenager', 'frigo', 'refrigerateur', 'machine a laver', 'machina', 'frijider', 'four', 'ثلاجة', 'غسالة', 'فرن'],
  'beaute-bien-etre': ['beaute', 'esthetique', 'massage', 'manucure', 'hammam', 'tajmil', 'تجميل', 'مساج', 'حمام'],
  'photo-evenements': ['photo', 'mariage', 'video', '3ors', 'ors', 'fete', 'تصوير', 'مصور', 'عرس'],
  'cours-formation': ['cours', 'prof', 'formation', 'soutien', '9raya', 'qraya', 'دروس', 'أستاذ', 'استاذ', 'تكوين', 'قراية'],
  'services-automobiles': ['garage', 'mecani', 'voiture', 'auto', 'pneu', 'vidange', 'karhba', 'krahb', 'كرهبة', 'سيارة', 'ميكانيك'],
  'services-domicile': ['domicile', 'maison', 'dar ', 'منزل', 'دار'],
  'travaux-renovation': ['travaux', 'renov', 'macon', 'carrel', 'bennay', 'bni', 'بناء', 'بناي', 'ترميم', 'ليوت'],
  // Commerces
  'restaurants': ['restau', 'resto', 'manger', 'dejeuner', 'diner', 'pizza', 'sandwich', 'makla', 'mat3am', 'مطعم', 'ماكلة', 'أكل', 'اكل'],
  'cafes': ['cafe', '9ahwa', 'kahwa', 'qahwa', 'ahwa', 'the ', 'tay', 'capucin', 'express', 'قهوة', 'مقهى', 'شاي'],
  'patisseries': ['patiss', 'gateau', 'cake', 'ched9a', '7loua', '7lou', 'helou', 'mlabes', 'حلويات', 'مرطبات', 'قاتو', 'ڨاتو'],
  'boulangeries': ['boulang', 'pain', 'baguette', 'khobz', 'tabouna', 'خبز', 'مخبزة', 'طابونة'],
  'fruits-legumes': ['fruit', 'legume', 'khodhra', 'khodra', 'ghala', 'ghalla', 'خضرة', 'غلة', 'خضر', 'فواكه'],
  'epiceries': ['epicer', '3attar', 'attar', 'hanout', '7anout', 'عطار', 'حانوت', 'بقالة'],
  'supermarches': ['supermarche', 'superette', 'magasin general', 'monoprix', 'carrefour', 'aziza', 'geant', 'سوبرماركت', 'مغازة'],
  'boucheries': ['bouch', 'viande', 'agneau', 'poulet', 'l7am', 'lham', 'jazzar', 'لحم', 'جزار', 'قصاب', 'دجاج'],
  'poissonneries': ['poisson', '7out', 'hout', 'crevette', 'حوت', 'سمك'],
  'pharmacies': ['pharma', 'medicament', 'dwa', 'dwe', 'صيدلية', 'دواء'],
  'lavage-auto': ['lavage', 'laver', 'nghassel', 'ghassel', 'ghasil', 'karhba', 'غسيل', 'نغسل'],
  'coiffure': ['coiff', 'barbier', 'salon', '7jem', '7ajjem', 'hajjem', 'حجام', 'حلاق', 'كوافير'],
  'vetements': ['vetement', 'habit', 'mode', 'chaussure', '7wayej', 'hwayej', 'lebsa', 'ملابس', 'حوايج', 'لبسة'],
  'telephonie': ['telephon', 'portable', 'smartphone', 'recharge', 'puce', 'tilifoun', 'هاتف', 'تليفون', 'شحن'],
  'quincaillerie': ['quincaill', 'outil', 'vis ', 'boulon', 'kinkaya', 'عدد', 'كنكاية'],
  'librairies': ['librair', 'livre', 'cahier', 'papeterie', 'ktab', 'kraris', 'كتاب', 'مكتبة', 'كراس'],
  'fleuristes': ['fleur', 'bouquet', 'nwar', 'ward', 'ورد', 'نوار', 'زهور'],
};

/// Minuscules, sans accents, espaces simplifiés.
String normalizeSearch(String s) {
  const from = 'àâäáãéèêëíìîïóòôöõúùûüçñœ';
  const to = 'aaaaaeeeeiiiiooooouuuucno';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b
      .toString()
      .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '') // voyelles arabes et tatweel
      .replaceAll(RegExp('[أإآ]'), 'ا')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// Catégories qui correspondent au texte tapé, les plus pertinentes d'abord.
List<Map<String, dynamic>> matchCategories(
    String query, List<Map<String, dynamic>> categories) {
  final q = normalizeSearch(query);
  if (q.length < 2) return [];
  final padded = ' $q ';
  final scored = <(int, Map<String, dynamic>)>[];
  for (final c in categories) {
    var score = 0;
    final names =
        normalizeSearch('${c['name_fr'] ?? ''} ${c['name_ar'] ?? ''} ${c['slug'] ?? ''}');
    if (names.contains(q)) score += 5;
    for (final word in q.split(' ')) {
      if (word.length >= 4 && names.contains(word)) score += 2;
    }
    for (final w in categoryWords[c['slug']] ?? const <String>[]) {
      final key = normalizeSearch(w);
      if (key.isEmpty) continue;
      // Un mot suivi d'une espace (« cle ») doit être un mot entier
      final whole = w.endsWith(' ');
      if ((whole ? padded.contains(' $key ') : q.contains(key)) ||
          (q.length >= 3 && key.startsWith(q))) {
        score += 3;
      }
    }
    if (score > 0) scored.add((score, c));
  }
  scored.sort((a, b) => b.$1.compareTo(a.$1));
  return [for (final s in scored) s.$2];
}
