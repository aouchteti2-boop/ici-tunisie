// Outils communs de la nouvelle application LENA : connexion, état, couleurs, petits composants.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show ImageFilter;
import 'package:file_picker/file_picker.dart';
import 'package:image/image.dart' as img;
import 'package:flutter/material.dart';
import 'pipo.dart' show Pipo;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'i18n.dart';
import 'server_msgs.dart';

SupabaseClient get sb => Supabase.instance.client;
const bool kPreview = bool.fromEnvironment('LENA_PREVIEW');
/// Dossier de l'app sur le site : « / » pour l'aperçu, « /app/ » en production (lena.tn/app/).
const String kAppBase = String.fromEnvironment('APP_BASE', defaultValue: '/');

// Couleurs LENA
// Couleurs « Vu ailleurs » : bleu nuit + orange
const cBlue = Color(0xFF16365F);
const cSky = Color(0xFF1565D8);
const cPeach = Color(0xFFFF8A57);
const cOrange = Color(0xFFF2551D);
const cNavy = Color(0xFF0B1F3A);
const cGreen = Color(0xFF16A34A);
const cRed = Color(0xFFDC2626);
const cBg = Color(0xFFF1F4F9);
const cSoft = Color(0xFFFFEDE4);
const cMuted = Color(0xFF6B6B70);
const cLine = Color(0xFFE4E4E7);

Map<String, dynamic> asMap(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> asList(Object? v) => v is List ? [for (final x in v) asMap(x)] : const [];

Future<T> rpc<T>(String fn, [Map<String, dynamic>? params]) async => await sb.rpc(fn, params: params) as T;

String money(Object? v) {
  if (v is! num) return '—';
  final d = v.toDouble();
  return '${d == d.roundToDouble() ? d.toStringAsFixed(0) : d.toStringAsFixed(3)} ${t('tnd')}';
}

String when(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  if (d == null) return '';
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
}

String errText(Object e) {
  if (e is String) return serverMsg(e);
  final raw = e is PostgrestException
      ? e.message
      : e is AuthException
          ? e.message
          : e is StorageException
              ? e.message
              : e.toString();
  if (RegExp(r'SocketException|Failed host lookup|ClientException|XMLHttpRequest|Failed to fetch|Connection (closed|refused|reset)|TimeoutException|Network', caseSensitive: false).hasMatch(raw)) {
    return t('err_network');
  }
  if (raw.contains('mk_one_company_per_driver')) return t('err_driver_taken');
  if (raw.contains('duplicate key value')) return t('err_duplicate');
  if (e is PostgrestException || e is AuthException || e is StorageException) return serverMsg(raw);
  return raw.startsWith('Exception: ') ? serverMsg(raw.substring(11)) : t('error');
}

/// Les messages du serveur sont en français : on les traduit en arabe / anglais si on les connaît.
String serverMsg(String fr) {
  if (I18n.lang == 'fr') return fr;
  final i = I18n.lang == 'ar' ? 0 : 1;
  final exact = kServerMessages[fr];
  if (exact != null) return exact[i];
  for (final en in kServerMessages.entries) {
    if (!en.key.contains('%')) continue;
    final re = RegExp('^${en.key.split('%').map(RegExp.escape).join('(.+?)')}\$');
    final m = re.firstMatch(fr);
    if (m == null) continue;
    var k = 1;
    return en.value[i].replaceAllMapped('%', (_) => m.group(k++) ?? '');
  }
  return fr;
}

void toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? cRed : null, behavior: SnackBarBehavior.floating));
}

/// Lance une action, affiche l'erreur s'il y en a une. Renvoie true si tout s'est bien passé.
Future<bool> run(BuildContext context, Future<void> Function() f, {String? done}) async {
  try {
    await f();
    if (done != null && context.mounted) toast(context, done);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
    return false;
  }
}

/// Dernière photo choisie (pour deviner la couleur du produit)
Uint8List? lastPickedImage;

String publicUrl(String path) => sb.storage.from('mk-public').getPublicUrl(path);

/// Choisit une image (5 Mo max) et l'envoie dans le dossier de l'utilisateur. Renvoie le chemin.
/// Réduit une photo à 1280 px de côté max, en JPEG 80 %. Rend null si ce n'est pas une image lisible.
Uint8List? shrinkImage(Uint8List data, {int max = 1280, int quality = 80}) {
  try {
    var im = img.decodeImage(data);
    if (im == null) return null;
    im = img.bakeOrientation(im);
    if (im.width > max || im.height > max) {
      im = im.width >= im.height ? img.copyResize(im, width: max) : img.copyResize(im, height: max);
    }
    final out = img.encodeJpg(im, quality: quality);
    return out.length < data.length ? out : null;
  } catch (_) {
    return null;
  }
}

Future<String?> pickAndUpload(BuildContext context, {String bucket = 'mk-public', bool anyFile = false}) async {
  final uid = sb.auth.currentUser?.id;
  if (uid == null) return null;
  final r = await FilePicker.platform.pickFiles(
    type: anyFile ? FileType.custom : FileType.image,
    allowedExtensions: anyFile ? ['jpg', 'jpeg', 'png', 'webp', 'pdf'] : null,
    withData: true,
  );
  final f = r?.files.firstOrNull;
  if (f == null || f.bytes == null) return null;
  var bytes = f.bytes!;
  var ext = (f.extension ?? 'jpg').toLowerCase();
  // Réseau lent : on réduit les photos (1280 px max, JPEG 80 %) avant l'envoi
  if (ext != 'pdf' && bytes.length > 250 * 1024) {
    // petite fenêtre « préparation » : sur un vieux téléphone la réduction prend quelques secondes
    var shown = false;
    if (context.mounted) {
      shown = true;
      showDialog(context: context, barrierDismissible: false, builder: (_) => AlertDialog(
          content: Row(children: [const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)), const SizedBox(width: 14), Expanded(child: Text(t('photo_prep')))])));
      await Future.delayed(const Duration(milliseconds: 60));
    }
    final small = shrinkImage(bytes);
    if (shown && context.mounted) Navigator.of(context, rootNavigator: true).pop();
    if (small != null) {
      bytes = small;
      ext = 'jpg';
    }
  }
  lastPickedImage = bytes;
  if (bytes.length > 5 * 1024 * 1024) {
    if (context.mounted) toast(context, '5 Mo max', error: true);
    return null;
  }
  final type = switch (ext) { 'png' => 'image/png', 'webp' => 'image/webp', 'pdf' => 'application/pdf', _ => 'image/jpeg' };
  final path = '$uid/${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(99999)}.$ext';
  try {
    await sb.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type, upsert: false));
    return path;
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
    return null;
  }
}

Future<void> openUrl(String url) async {
  final u = Uri.tryParse(url);
  if (u != null) await launchUrl(u, mode: LaunchMode.externalApplication);
}

Future<void> callPhone(String phone) => openUrl('tel:${phone.replaceAll(' ', '')}');
Future<void> openMaps(String address) => openUrl('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}');

// ------------------------------------------------------------------ État de l'application
class CartLine {
  final String productId, merchantId, merchant, name;
  final String? variant, image;
  double price;
  int qty;
  CartLine({required this.productId, required this.merchantId, required this.merchant, required this.name, required this.price, this.variant, this.image, this.qty = 1});
  String get key => '$productId|${variant ?? ''}';
  Map<String, dynamic> toJson() =>
      {'p': productId, 'm': merchantId, 'mn': merchant, 'n': name, 'v': variant, 'i': image, 'pr': price, 'q': qty};
  static CartLine fromJson(Map<String, dynamic> j) => CartLine(
      productId: j['p'], merchantId: j['m'], merchant: j['mn'] ?? '', name: j['n'] ?? '', variant: j['v'], image: j['i'],
      price: (j['pr'] as num).toDouble(), qty: (j['q'] as num).toInt());
}

class AppState extends ChangeNotifier {
  static final i = AppState();
  Map<String, dynamic> me = {};
  int unread = 0;
  bool dark = false;
  bool bigText = false;

  Future<void> setBigText(bool v) async {
    bigText = v;
    (await SharedPreferences.getInstance()).setBool('mk_big', v);
    notifyListeners();
  }

  Future<void> setDark(bool v) async {
    dark = v;
    (await SharedPreferences.getInstance()).setBool('mk_dark', v);
    notifyListeners();
  }
  /// Change à chaque nouvelle notification : les écrans ouverts se rechargent
  final ValueNotifier<Map<String, dynamic>?> events = ValueNotifier(null);
  RealtimeChannel? _channel;
  String? _channelUser;
  Map<String, dynamic> settings = {};
  final List<CartLine> cart = [];

  /// Connecté avec un vrai compte (la session invité pour lire un post ne compte pas)
  bool get signedIn => sb.auth.currentSession != null && sb.auth.currentUser?.isAnonymous != true;
  Map<String, dynamic> get account => asMap(me['account']);
  bool get phoneVerified => account['phone_verified_at'] != null;
  /// Vérification du numéro par code SMS exigée pour commander (réglage LENA « platform.require_phone_verification »)
  bool get needPhoneCode => asMap(settings['platform'])['require_phone_verification'] != false;
  /// Le client peut commander : numéro vérifié, ou simplement indiqué quand la vérification est coupée
  bool get phoneOk => phoneVerified || (!needPhoneCode && '${account['phone'] ?? ''}'.trim().isNotEmpty);
  List<String> get governorates => [for (final g in (settings['governorates'] as List? ?? const [])) '$g'];
  int get cartCount => cart.fold(0, (a, l) => a + l.qty);

  Future<void> boot() async {
    final p = await SharedPreferences.getInstance();
    I18n.lang = p.getString('mk_lang') ?? 'fr';
    dark = p.getBool('mk_dark') ?? false;
    bigText = p.getBool('mk_big') ?? false;
    try {
      cart.addAll([for (final x in (jsonDecode(p.getString('mk_cart') ?? '[]') as List)) CartLine.fromJson(asMap(x))]);
    } catch (e, st) { logError(e, 'core', st); }
    // Réglages et compte en même temps (au lieu de l'un après l'autre)
    await Future.wait([
      () async {
        try {
          settings = asMap(await sb.rpc('mk_settings'));
        } catch (e) {
          logError(e, 'boot.settings');
        }
      }(),
      refresh(),
    ]);
  }

  Future<void> refresh() async {
    if (!signedIn) {
      me = {};
      unread = 0;
    } else {
      await Future.wait([
        () async {
          try {
            me = asMap(await sb.rpc('mk_me'));
          } catch (e) {
            logError(e, 'refresh.me');
          }
        }(),
        _countUnread(),
      ]);
    }
    _listen();
    notifyListeners();
  }

  Future<void> _countUnread() async {
    try {
      // Seulement le nombre (pas les lignes)
      final r = await sb.from('notifications').select('id').eq('user_id', sb.auth.currentUser!.id).like('kind', 'mk_%').eq('is_read', false).count(CountOption.exact);
      unread = r.count.clamp(0, 99);
    } catch (e, st) { logError(e, 'core', st); }
  }

  void _listen() {
    final uid = sb.auth.currentUser?.id;
    if (uid == _channelUser) return;
    final old = _channel;
    _channel = null;
    _channelUser = uid;
    if (old != null) sb.removeChannel(old);
    if (uid == null) return;
    _channel = sb
        .channel('mk-notif-$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'notifications',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'user_id', value: uid),
          callback: (p) {
            final n = Map<String, dynamic>.from(p.newRecord);
            if (!'${n['kind']}'.startsWith('mk_')) return;
            unread++;
            events.value = n;
            notifyListeners();
            // rôle ou statut changé (boutique approuvée, livreur ajouté…)
            if (const ['mk_merchant_review', 'mk_company_review', 'mk_driver_added', 'mk_subscription_decided', 'mk_upgrade_decided', 'mk_merchant_blocked', 'mk_merchant_unblocked', 'mk_team_added', 'mk_team_removed'].contains(n['kind'])) refresh();
          },
        )
        .subscribe();
  }

  Future<void> markRead() async {
    unread = 0;
    notifyListeners();
    try {
      await sb.rpc('mk_notifications_read');
    } catch (_) {
      try {
        await sb.from('notifications').update({'is_read': true}).eq('user_id', sb.auth.currentUser!.id).like('kind', 'mk_%');
      } catch (e, st) { logError(e, 'core', st); }
    }
  }

  Future<void> setLang(String l) async {
    I18n.lang = l;
    (await SharedPreferences.getInstance()).setString('mk_lang', l);
    if (signedIn && account.isNotEmpty) {
      try {
        await sb.rpc('mk_save_profile', params: {'p_name': account['full_name'] ?? '', 'p_phone': account['phone'] ?? '', 'p_language': l});
      } catch (e, st) { logError(e, 'core', st); }
    }
    notifyListeners();
  }

  Future<void> _saveCart() async => (await SharedPreferences.getInstance()).setString('mk_cart', jsonEncode([for (final l in cart) l.toJson()]));

  void addToCart(CartLine l) {
    final ex = cart.where((x) => x.key == l.key).firstOrNull;
    if (ex != null) {
      ex.qty = min(50, ex.qty + l.qty);
    } else {
      cart.add(l);
    }
    _saveCart();
    notifyListeners();
  }

  void setQty(CartLine l, int q) {
    if (q <= 0) {
      cart.remove(l);
    } else {
      l.qty = min(50, q);
    }
    _saveCart();
    notifyListeners();
  }

  /// Met le panier à jour avec les prix et stocks actuels. Renvoie les changements à montrer.
  Future<List<String>> checkCart() async {
    if (cart.isEmpty) return const [];
    final msgs = <String>[];
    try {
      final rows = {for (final r in asList(await sb.rpc('mk_cart_check', params: {'p_ids': cart.map((l) => l.productId).toSet().toList()}))) '${r['id']}': r};
      for (final l in [...cart]) {
        final r = rows[l.productId];
        if (r == null || r['available'] != true || (r['stock'] as num? ?? 0) <= 0) {
          cart.remove(l);
          msgs.add('${l.name} : ${t('out_stock')}');
          continue;
        }
        final v = asList(r['variants']).where((x) => x['label'] == l.variant).firstOrNull;
        var price = ((v?['price'] as num?) ?? (r['price'] as num)).toDouble();
        final fl = r['flash'] == null ? null : asMap(r['flash'])['price'] as num?;
        if (fl != null && fl < price) price = fl.toDouble();
        if ((price - l.price).abs() > .0005) {
          msgs.add('${l.name} : ${money(l.price)} → ${money(price)}');
          l.price = price;
        }
        final stock = (r['stock'] as num).toInt();
        if (l.qty > stock) {
          l.qty = stock;
          msgs.add('${l.name} : ${tf('left_n', {'n': stock})}');
        }
      }
      if (msgs.isNotEmpty) {
        _saveCart();
        notifyListeners();
      }
    } catch (e, st) { logError(e, 'core', st); }
    return msgs;
  }

  void clearMerchant(String merchantId) {
    cart.removeWhere((l) => l.merchantId == merchantId);
    _saveCart();
    notifyListeners();
  }
}

// ------------------------------------------------------------------ Petits composants
class Pill extends StatelessWidget {
  final String text;
  final Color fg, bg;
  final IconData? icon;
  const Pill(this.text, {super.key, this.fg = cNavy, this.bg = cSoft, this.icon});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
          Text(text, style: TextStyle(color: fg, fontWeight: FontWeight.w800, fontSize: 11.5)),
        ]),
      );
}

class VerifiedBadge extends StatelessWidget {
  final bool small;
  const VerifiedBadge({super.key, this.small = false});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: t('verified_note'),
        child: Pill(small ? '✓' : t('verified'), fg: Colors.white, bg: cGreen, icon: small ? null : Icons.verified_rounded),
      );
}

(Color, Color) statusTone(String s) => switch (s) {
      'pending_merchant' || 'awaiting_assignment' => (const Color(0xFFC2410C), const Color(0xFFFEEDE6)),
      'delivered' => (cGreen, const Color(0xFFDCFCE7)),
      'rejected' || 'refused' || 'failed' || 'cancelled' || 'disputed' => (cRed, const Color(0xFFFEE2E2)),
      'returning' || 'returned' || 'return_requested' => (const Color(0xFF7C3AED), const Color(0xFFEDE9FE)),
      _ => (cBlue, cSoft),
    };

class StatusPill extends StatelessWidget {
  final String status;
  const StatusPill(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final (fg, bg) = statusTone(status);
    return Pill(t('s_$status'), fg: fg, bg: bg);
  }
}

class Box extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsets padding;
  final Color? color;
  const Box({super.key, required this.children, this.padding = const EdgeInsets.all(16), this.color});
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: padding,
        decoration: BoxDecoration(
          color: color ?? Theme.of(context).colorScheme.surface.withValues(alpha: .86),
          borderRadius: BorderRadius.circular(26),
          border: color == null ? Border.all(color: Colors.white.withValues(alpha: Theme.of(context).brightness == Brightness.dark ? .08 : .9)) : null,
          boxShadow: const [BoxShadow(color: Color(0x140B1F3A), blurRadius: 22, offset: Offset(0, 8))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

class SectionTitle extends StatelessWidget {
  final String text;
  final String? action;
  final VoidCallback? onAction;
  const SectionTitle(this.text, {super.key, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 10),
        child: Row(children: [
          Container(width: 5, height: 20, decoration: BoxDecoration(gradient: const LinearGradient(colors: [cOrange, cPeach], begin: Alignment.topCenter, end: Alignment.bottomCenter), borderRadius: BorderRadius.circular(4))),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 18, letterSpacing: -.2, color: Theme.of(context).colorScheme.onSurface))),
          if (action != null) TextButton(onPressed: onAction, child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w800))),
        ]),
      );
}

class Kpi extends StatelessWidget {
  final String value, label;
  final Color? color;
  const Kpi(this.value, this.label, {super.key, this.color});
  @override
  Widget build(BuildContext context) {
    final c = color ?? cBlue;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: .88),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: Colors.white.withValues(alpha: dark ? .06 : .9)),
        boxShadow: const [BoxShadow(color: Color(0x120B1F3A), blurRadius: 18, offset: Offset(0, 6))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        PositionedDirectional(end: -18, top: -18,
            child: Container(width: 64, height: 64, decoration: BoxDecoration(shape: BoxShape.circle, color: c.withValues(alpha: .10)))),
        PositionedDirectional(start: 0, top: 14, bottom: 14,
            child: Container(width: 4, decoration: BoxDecoration(color: c, borderRadius: const BorderRadiusDirectional.horizontal(end: Radius.circular(4))))),
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
            FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart,
                child: Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 24, color: color ?? Theme.of(context).colorScheme.onSurface, letterSpacing: -.3))),
            const SizedBox(height: 2),
            Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: cMuted, fontSize: 12.5, fontWeight: FontWeight.w600)),
          ]),
        ),
      ]),
    );
  }
}

/// Barre du bas flottante, arrondie, effet verre (même style dans tous les espaces)
Widget floatingNav(BuildContext context, Widget bar) => SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
        child: DecoratedBox(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(30),
              boxShadow: const [BoxShadow(color: Color(0x260B1F3A), blurRadius: 24, offset: Offset(0, 8))]),
          child: Glass(
            radius: 30,
            blur: 20,
            opacity: Theme.of(context).brightness == Brightness.dark ? .12 : .85,
            tint: Theme.of(context).brightness == Brightness.dark ? const Color(0xFF1D3150) : Colors.white,
            child: bar,
          ),
        ),
      ),
    );

class KpiGrid extends StatelessWidget {
  final List<Kpi> items;
  const KpiGrid(this.items, {super.key});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, c) {
        final cols = c.maxWidth > 700 ? 4 : 2;
        return GridView.count(
          crossAxisCount: cols,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: cols == 4 ? 2.2 : 2.0,
          children: items,
        );
      });
}

class EmptyState extends StatelessWidget {
  final String text;
  final String? title, action;
  final IconData icon;
  final VoidCallback? onAction;
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined, this.title, this.action, this.onAction});
  @override
  Widget build(BuildContext context) => Center(child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // Pipo, la mascotte, accompagne chaque écran vide ; l'icône reste en petit pour dire de quoi il s'agit
          SizedBox(
            width: 140, height: 132,
            child: Stack(alignment: Alignment.bottomCenter, children: [
              Container(width: 120, height: 120, decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: [Color(0xFFDCE8FB), Color(0xFFFDE6DC)]))),
              const Positioned(top: 0, child: Pipo('sourire', size: 118)),
              PositionedDirectional(end: 4, bottom: 4, child: Container(
                width: 38, height: 38,
                decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x220B1F3A), blurRadius: 8)]),
                child: Icon(icon, size: 20, color: cBlue))),
            ]),
          ),
          const SizedBox(height: 18),
          if (title != null) ...[
            Text(title!, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 6),
          ],
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: cMuted, height: 1.4)),
          if (action != null) ...[
            const SizedBox(height: 18),
            FilledButton(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14)),
              onPressed: onAction,
              child: Text(action!, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          ],
        ]),
      ));
}

class NetImage extends StatelessWidget {
  final String? path;
  final double? width, height;
  final BoxFit fit;
  final double radius;
  const NetImage(this.path, {super.key, this.width, this.height, this.fit = BoxFit.cover, this.radius = 14});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Container(
          width: width,
          height: height,
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE6EEFB), Color(0xFFF4F7FC)])),
          child: (path == null || path!.isEmpty)
              ? const _Placeholder()
              : Image.network(publicUrl(path!), fit: fit,
                  cacheWidth: (width != null && width!.isFinite) ? (width! * MediaQuery.devicePixelRatioOf(context)).round().clamp(64, 1280) : 900,
                  loadingBuilder: (c, w, p) => p == null ? w : const _Placeholder(),
                  errorBuilder: (_, __, ___) => const _Placeholder()),
        ),
      );
}

/// Bouton principal plein largeur
class MainButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final Color color;
  final IconData? icon;
  const MainButton(this.label, {super.key, this.onPressed, this.busy = false, this.color = cBlue, this.icon});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 54,
        width: double.infinity,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: color, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
          onPressed: busy ? null : onPressed,
          icon: busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Icon(icon ?? Icons.check_rounded),
          label: Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
        ),
      );
}

/// Demande un texte (raison, note…)
Future<String?> askText(BuildContext context, String title, {String? label, bool required = true, String? initial}) async {
  final c = TextEditingController(text: initial ?? '');
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
        FilledButton(
          onPressed: () {
            if (required && c.text.trim().length < 3) return;
            Navigator.pop(d, true);
          },
          child: Text(t('confirm')),
        ),
      ],
    ),
  );
  return ok == true ? c.text.trim() : null;
}

/// Liste déroulante des gouvernorats
class GovernorateField extends StatelessWidget {
  final String? value;
  final ValueChanged<String?> onChanged;
  const GovernorateField({super.key, required this.value, required this.onChanged});
  @override
  Widget build(BuildContext context) {
    final govs = AppState.i.governorates;
    return DropdownButtonFormField<String>(
      initialValue: govs.contains(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: t('governorate')),
      items: [for (final g in govs) DropdownMenuItem(value: g, child: Text(g))],
      onChanged: onChanged,
      validator: (v) => v == null ? t('required') : null,
    );
  }
}

String? vPhone(String? v) {
  final d = (v ?? '').replaceAll(RegExp(r'\D'), '');
  final l8 = d.length >= 8 ? d.substring(d.length - 8) : '';
  return RegExp(r'^[2-9]\d{7}$').hasMatch(l8) ? null : t('phone');
}

String? vReq(String? v) => (v ?? '').trim().length < 2 ? t('required') : null;

/// Recharge l'écran quand une notification arrive (commande acceptée, colis affecté…)
mixin AutoReload<T extends StatefulWidget> on State<T> {
  void onEvent(Map<String, dynamic> n);
  void _e() {
    final n = AppState.i.events.value;
    if (n != null && mounted) onEvent(n);
  }

  @override
  void initState() {
    super.initState();
    AppState.i.events.addListener(_e);
  }

  @override
  void dispose() {
    AppState.i.events.removeListener(_e);
    super.dispose();
  }
}

/// Bloc gris animé pendant le chargement
class Skeleton extends StatefulWidget {
  final double? width, height;
  final double radius;
  const Skeleton({super.key, this.width, this.height, this.radius = 16});
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900))..repeat(reverse: true);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
        opacity: Tween(begin: .45, end: 1.0).animate(_c),
        child: Container(width: widget.width, height: widget.height,
            decoration: BoxDecoration(color: const Color(0xFFDCE6F5), borderRadius: BorderRadius.circular(widget.radius))),
      );
}

class _Placeholder extends StatelessWidget {
  const _Placeholder();
  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (_, c) => Center(
          child: Icon(Icons.shopping_bag_outlined, color: const Color(0x591565D8), size: (c.maxWidth.isFinite ? c.maxWidth : 60).clamp(16, 56) * .6),
        ),
      );
}

/// Effet verre dépoli : flou de l'arrière-plan + voile clair + liseré
class Glass extends StatelessWidget {
  final Widget child;
  final double radius, blur, opacity;
  final EdgeInsetsGeometry padding;
  final Color? tint;
  const Glass({super.key, required this.child, this.radius = 22, this.blur = 18, this.opacity = .16, this.padding = EdgeInsets.zero, this.tint});
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: (tint ?? Colors.white).withValues(alpha: opacity),
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: Colors.white.withValues(alpha: .28), width: 1),
            ),
            child: child,
          ),
        ),
      );
}

/// Bas de bandeau en vague
class WaveClipper extends CustomClipper<Path> {
  const WaveClipper();
  @override
  Path getClip(Size s) {
    final p = Path()..lineTo(0, s.height - 34);
    p.quadraticBezierTo(s.width * .25, s.height, s.width * .52, s.height - 22);
    p.quadraticBezierTo(s.width * .80, s.height - 46, s.width, s.height - 12);
    p.lineTo(s.width, 0);
    return p..close();
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Taches de couleur floues derrière le contenu (rendent l'effet verre visible)
class Blobs extends StatelessWidget {
  const Blobs({super.key});
  Widget _b(double size, Color c) => Container(
        width: size, height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)])),
      );
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Stack(children: [
          Positioned(top: 300, left: -90, child: _b(260, const Color(0x331565D8))),
          Positioned(top: 560, right: -100, child: _b(300, const Color(0x2EF2551D))),
          Positioned(top: 980, left: 40, child: _b(240, const Color(0x2216A34A))),
        ]),
      );
}


/// Fond commun de toutes les pages : dégradé doux + taches de couleur (effet verre derrière les cartes)
class PageBackground extends StatelessWidget {
  final Widget child;
  const PageBackground({super.key, required this.child});
  Widget _b(double size, Color c) => Container(
        width: size, height: size,
        decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: 0)])),
      );
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(children: [
      Positioned.fill(
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                colors: dark ? const [Color(0xFF0C1B33), Color(0xFF0A1628)] : const [Color(0xFFEEF2F8), Color(0xFFF7F8FB)]),
          ),
          child: IgnorePointer(
            child: Stack(children: [
              Positioned(top: 80, right: -110, child: _b(300, dark ? const Color(0x331565D8) : const Color(0x2E1565D8))),
              Positioned(top: 420, left: -120, child: _b(300, const Color(0x2EF2551D))),
              Positioned(bottom: -60, right: -40, child: _b(260, const Color(0x2216A34A))),
            ]),
          ),
        ),
      ),
      child,
    ]);
  }
}

class BgTransitions extends PageTransitionsBuilder {
  final PageTransitionsBuilder inner;
  const BgTransitions(this.inner);
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> animation, Animation<double> secondaryAnimation, Widget child) =>
      inner.buildTransitions(route, context, animation, secondaryAnimation, PageBackground(child: child));
}


/// Nom de couleur dans la langue de l'utilisateur (les couleurs des posts arrivent en français)
String colorName(String fr) {
  const m = {
    'Noir': ['أكحل', 'Black'], 'Blanc': ['أبيض', 'White'], 'Gris': ['رمادي', 'Grey'], 'Beige': ['بيج', 'Beige'],
    'Marron': ['قهوي', 'Brown'], 'Rouge': ['أحمر', 'Red'], 'Rose': ['وردي', 'Pink'], 'Orange': ['برتقالي', 'Orange'],
    'Jaune': ['أصفر', 'Yellow'], 'Vert': ['أخضر', 'Green'], 'Bleu': ['أزرق', 'Blue'], 'Bleu marine': ['كحلي', 'Navy'],
    'Violet': ['بنفسجي', 'Purple'], 'Bordeaux': ['بوردو', 'Burgundy'], 'Doré': ['ذهبي', 'Gold'], 'Argenté': ['فضي', 'Silver'],
  };
  final v = m[fr];
  if (v == null || I18n.lang == 'fr') return fr;
  return I18n.lang == 'ar' ? v[0] : v[1];
}

/// Listes longues : on affiche 20 par 20 (plus léger sur un téléphone ou un réseau lent)
class MoreButton extends StatelessWidget {
  final int shown, total;
  final VoidCallback onMore;
  const MoreButton({super.key, required this.shown, required this.total, required this.onMore});
  @override
  Widget build(BuildContext context) => total <= shown
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(46)),
            onPressed: onMore,
            icon: const Icon(Icons.expand_more_rounded),
            label: Text(tf('more_n', {'n': total - shown})),
          ),
        );
}

/// Comme FutureBuilder, mais la requête n'est lancée qu'une fois (et relancée seulement si `id` change),
/// au lieu d'être relancée à chaque redessin de l'écran.
class Fetch<T> extends StatefulWidget {
  final String id;
  final Future<T> Function() load;
  final AsyncWidgetBuilder<T> builder;
  const Fetch({super.key, required this.id, required this.load, required this.builder});
  @override
  State<Fetch<T>> createState() => _FetchState<T>();
}

class _FetchState<T> extends State<Fetch<T>> {
  late Future<T> _f = widget.load();
  DateTime _at = DateTime.now();
  @override
  void didUpdateWidget(covariant Fetch<T> old) {
    super.didUpdateWidget(old);
    // Nouvelle requête si les paramètres changent, ou si l'écran parent se recharge après 20 s (tirer pour actualiser)
    if (old.id != widget.id || DateTime.now().difference(_at) > const Duration(seconds: 20)) {
      _f = widget.load();
      _at = DateTime.now();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(future: _f, builder: widget.builder);
}

/// Erreurs qu'on attrape sans les montrer : on les envoie quand même au journal « Erreurs de l'app » (admin).
void Function(Object e, StackTrace? s, String where)? errorHook;
void logError(Object e, [String where = '', StackTrace? s]) {
  try {
    errorHook?.call(e, s, where);
  } catch (_) {}
}


/// Niveau de stock public : 'out', 'low' ou 'ok'. Le serveur ne donne plus le chiffre exact aux visiteurs
/// (stock = 0 ou 99) ; le propriétaire de la boutique reçoit encore le vrai chiffre.
String stockLevel(Map<String, dynamic> p) {
  final l = p['stock_level'];
  if (l is String && l.isNotEmpty) return l;
  final s = (p['stock'] as num?)?.toInt();
  if (s == null) return 'ok';
  return s <= 0 ? 'out' : (s <= 5 ? 'low' : 'ok');
}
