import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'share_platform.dart';

/// Lien d'un post partagé vers Lena (menu Partager d'Instagram, Facebook, TikTok, ou « Coller le lien »).
class ShareIntake extends ChangeNotifier {
  ShareIntake._();
  static final ShareIntake i = ShareIntake._();

  static const _ch = MethodChannel('lena/share');

  /// Lien en attente d'ouverture (le premier https:// du partage)
  String? pending;
  String? _last;
  DateTime? _lastAt;

  /// Premier lien https:// trouvé dans url, text ou title
  static String? firstLink(Iterable<String?> parts) {
    final re = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);
    for (final p in parts) {
      if (p == null || p.isEmpty) continue;
      final m = re.firstMatch(p);
      if (m != null) {
        var l = m.group(0)!.replaceAll(RegExp(r'[).,;!?»”]+$'), '');
        if (l.startsWith('http://')) l = 'https://${l.substring(7)}';
        return l;
      }
    }
    return null;
  }

  /// Réseau du lien (instagram / facebook / tiktok), « web » pour un autre site, null si ce n'est pas un lien web
  static String? networkOf(String link) {
    final h = Uri.tryParse(link)?.host.toLowerCase() ?? '';
    bool on(String d) => h == d || h.endsWith('.$d');
    if (on('instagram.com')) return 'instagram';
    if (on('facebook.com') || on('fb.watch') || on('fb.me')) return 'facebook';
    if (on('tiktok.com')) return 'tiktok';
    // Page d'un site (boutique en ligne…) : adresse web publique avec un vrai nom de domaine
    final u = Uri.tryParse(link);
    if (u != null && (u.scheme == 'https' || u.scheme == 'http') && RegExp(r'^[a-z0-9.-]+\.[a-z]{2,}$').hasMatch(h)) return 'web';
    return null;
  }

  void _offer(String? text) {
    final link = firstLink([text]);
    if (link == null) return;
    // même partage reçu deux fois (démarrage + nouvelle intention) : une seule demande
    if (link == _last && _lastAt != null && DateTime.now().difference(_lastAt!) < const Duration(seconds: 20)) return;
    _last = link;
    _lastAt = DateTime.now();
    pending = link;
    notifyListeners();
  }

  /// Au démarrage : partage reçu par la PWA (adresse) ou par l'APK (Android)
  Future<void> init() async {
    if (kIsWeb) {
      // Lu avant que l'app ne change l'adresse, puis on nettoie l'adresse
      final q = Uri.base.queryParameters;
      if (q.containsKey('url') || q.containsKey('text') || q.containsKey('title')) {
        final link = firstLink([q['url'], q['text'], q['title']]);
        cleanShareUrl();
        if (link != null) _offer(link);
      }
      return;
    }
    if (defaultTargetPlatform != TargetPlatform.android) return;
    _ch.setMethodCallHandler((call) async {
      if (call.method == 'shared') await _take();
    });
    await _take();
  }

  Future<void> _take() async {
    try {
      final t = await _ch.invokeMethod<String>('take');
      if (t != null) _offer(t);
    } catch (_) {}
  }

  /// « Coller le lien » (iPhone et tout le monde)
  void paste(String text) => _offer(text);

  String? takePending() {
    final p = pending;
    pending = null;
    return p;
  }
}

/// Ce qu'on devine dans le texte du post : prix, téléphone, produit
class PostGuess {
  final double? price;
  final String? phone;
  final String? product;
  const PostGuess(this.price, this.phone, this.product);

  static PostGuess from(String text) => PostGuess(findPrice(text), findPhone(text), findProduct(text));

  /// Prix : nombre suivi de DT, TND, dinar(s), د.ت ou دينار. « 89,000 DT » = 89 dinars.
  /// « 1 200 DT » est ambigu (1200 ou 200 ?) : on laisse vide.
  static double? findPrice(String t) {
    final re = RegExp(r'(?<![\d.,])(\d[\d.,\s]{0,9}\d|\d)\s*(?:dt|tnd|dinars?|د\.?\s?ت|دينار)(?![a-z])', caseSensitive: false);
    for (final m in re.allMatches(t)) {
      var n = m.group(1)!;
      if (RegExp(r'\d\s+\d').hasMatch(n)) return null; // espace dans le nombre : ambigu
      n = n.replaceAll(' ', '');
      // 89,000 / 89.000 / 89,5 : la virgule ou le point devant 3 chiffres = millimes
      final mm = RegExp(r'^(\d+)[.,](\d{1,3})$').firstMatch(n);
      double? v;
      if (mm != null) {
        final dec = mm.group(2)!;
        v = double.tryParse('${mm.group(1)}.${dec.padRight(3, '0')}');
      } else if (RegExp(r'^\d+$').hasMatch(n)) {
        v = double.tryParse(n);
      }
      if (v != null && v > 0 && v < 100000) return v;
    }
    return null;
  }

  /// Téléphone tunisien : 8 chiffres (2, 4, 5, 7 ou 9…), avec ou sans +216
  static String? findPhone(String t) {
    final re = RegExp(r'(?:\+?216[\s.-]?)?(?<!\d)([2-9]\d)[\s.-]?(\d{3})[\s.-]?(\d{3})(?!\d)');
    final m = re.firstMatch(t);
    if (m == null) return null;
    return '${m.group(1)}${m.group(2)}${m.group(3)}';
  }

  /// Produit : première ligne utile, sans hashtags, liens ni emoji, 90 caractères maximum
  static String? findProduct(String t) {
    for (var line in t.split(RegExp(r'[\n\r]+'))) {
      line = line
          .replaceAll(RegExp(r'https?://\S+'), ' ')
          .replaceAll(RegExp(r'[#@][\w؀-ۿ_.]+'), ' ')
          .replaceAll(RegExp(r'[\u{1F000}-\u{1FFFF}\u{2600}-\u{27BF}\u{FE0F}\u{200D}]', unicode: true), ' ')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();
      if (line.replaceAll(RegExp(r'[^\p{L}]', unicode: true), '').length >= 3) {
        return line.length > 90 ? line.substring(0, 90).trim() : line;
      }
    }
    return null;
  }
}
