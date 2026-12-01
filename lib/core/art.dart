import 'package:flutter/cupertino.dart' show CupertinoIcons;
import 'package:flutter/material.dart';
import 'theme.dart';

/// Chemin d'une illustration : « brand/maps » → assets/brand/maps.png, « cafes » → assets/categories/cafes.png
String artPath(String a) => a.contains('/') ? 'assets/$a.png' : 'assets/categories/$a.png';

/// Couleurs « système » façon iOS pour les tuiles d'icônes (pas de vert : la marque est bordeaux)
class IosColors {
  static const blue = Color(0xFF0A84FF);
  static const indigo = Color(0xFF5E5CE6);
  static const purple = Color(0xFFAF52DE);
  static const pink = Color(0xFFFF2D55);
  static const red = Color(0xFFFF3B30);
  static const orange = Color(0xFFFF9500);
  static const yellow = Color(0xFFFFB800);
  static const teal = Color(0xFF30B0C7);
  static const gray = Color(0xFF8E8E93);
  static const brown = Color(0xFFA2845E);
  static const brand = Color(0xFF6D1F37);
}

/// Icône de bouton « style Apple » : symbole blanc fin sur un carré arrondi coloré (comme les Réglages de l'iPhone).
/// On la choisit à partir de l'icône du bouton : `ArtIcon(Icons.x)`. Les icônes de carte sont animées (épingle qui saute).
class ArtIcon extends StatelessWidget {
  final IconData icon;
  final double size;

  /// Gardés pour compatibilité (les illustrations ont laissé place aux symboles Apple)
  final String? asset;
  final String? emoji;
  const ArtIcon(this.icon, {super.key, this.size = 42, this.asset, this.emoji});

  /// icône Material → (symbole Apple, couleur)
  static final Map<IconData, (IconData, Color)> _map = {
    Icons.home_rounded: (CupertinoIcons.house_fill, IosColors.brand),
    Icons.home_outlined: (CupertinoIcons.house_fill, IosColors.brand),
    Icons.receipt_long_rounded: (CupertinoIcons.doc_text_fill, IosColors.brown),
    Icons.receipt_long_outlined: (CupertinoIcons.doc_text_fill, IosColors.brown),
    Icons.request_quote_outlined: (CupertinoIcons.doc_plaintext, IosColors.orange),
    Icons.inbox_rounded: (CupertinoIcons.tray_fill, IosColors.blue),
    Icons.inbox_outlined: (CupertinoIcons.tray_fill, IosColors.blue),
    Icons.person_rounded: (CupertinoIcons.person_fill, IosColors.gray),
    Icons.person_outline: (CupertinoIcons.person_fill, IosColors.gray),
    Icons.chat_bubble_rounded: (CupertinoIcons.chat_bubble_2_fill, IosColors.blue),
    Icons.chat_bubble_outline_rounded: (CupertinoIcons.chat_bubble_2_fill, IosColors.blue),
    Icons.chat_rounded: (CupertinoIcons.chat_bubble_fill, IosColors.blue),
    Icons.shopping_bag_rounded: (CupertinoIcons.bag_fill, IosColors.brand),
    Icons.shopping_bag_outlined: (CupertinoIcons.bag_fill, IosColors.brand),
    Icons.shopping_basket_outlined: (CupertinoIcons.bag_fill, IosColors.brand),
    Icons.add_shopping_cart_rounded: (CupertinoIcons.cart_fill_badge_plus, IosColors.brand),
    Icons.storefront_outlined: (CupertinoIcons.building_2_fill, IosColors.brand),
    Icons.storefront_rounded: (CupertinoIcons.building_2_fill, IosColors.brand),
    Icons.dynamic_feed_outlined: (CupertinoIcons.dot_radiowaves_left_right, IosColors.brand),
    Icons.dynamic_feed_rounded: (CupertinoIcons.dot_radiowaves_left_right, IosColors.brand),
    Icons.check_circle_outline_rounded: (CupertinoIcons.checkmark_circle_fill, IosColors.brand),
    Icons.favorite_border: (CupertinoIcons.heart_fill, IosColors.pink),
    Icons.favorite_border_rounded: (CupertinoIcons.heart_fill, IosColors.pink),
    Icons.favorite_rounded: (CupertinoIcons.heart_fill, IosColors.pink),
    Icons.interests_rounded: (CupertinoIcons.heart_fill, IosColors.pink),
    Icons.location_on_outlined: (CupertinoIcons.location_solid, IosColors.blue),
    Icons.location_on_rounded: (CupertinoIcons.location_solid, IosColors.blue),
    Icons.place_outlined: (CupertinoIcons.location_solid, IosColors.blue),
    Icons.map_outlined: (CupertinoIcons.map_fill, IosColors.teal),
    Icons.map_rounded: (CupertinoIcons.map_fill, IosColors.teal),
    Icons.notifications_active_outlined: (CupertinoIcons.bell_fill, IosColors.red),
    Icons.notifications_none_rounded: (CupertinoIcons.bell_fill, IosColors.red),
    Icons.notifications_rounded: (CupertinoIcons.bell_fill, IosColors.red),
    Icons.bedtime_outlined: (CupertinoIcons.moon_fill, IosColors.indigo),
    Icons.schedule_outlined: (CupertinoIcons.alarm_fill, IosColors.orange),
    Icons.alarm_rounded: (CupertinoIcons.alarm_fill, IosColors.orange),
    Icons.badge_outlined: (CupertinoIcons.person_crop_rectangle_fill, IosColors.blue),
    Icons.privacy_tip_outlined: (CupertinoIcons.lock_fill, IosColors.gray),
    Icons.lock_outline: (CupertinoIcons.lock_fill, IosColors.gray),
    Icons.card_giftcard_rounded: (CupertinoIcons.gift_fill, IosColors.pink),
    Icons.account_balance_wallet_outlined: (CupertinoIcons.creditcard_fill, IosColors.indigo),
    Icons.payments_outlined: (CupertinoIcons.money_dollar_circle_fill, IosColors.orange),
    Icons.workspace_premium_outlined: (CupertinoIcons.rosette, IosColors.yellow),
    Icons.verified_rounded: (CupertinoIcons.checkmark_seal_fill, IosColors.blue),
    Icons.verified_outlined: (CupertinoIcons.checkmark_seal_fill, IosColors.blue),
    Icons.help_outline_rounded: (CupertinoIcons.question_circle_fill, IosColors.blue),
    Icons.rule_outlined: (CupertinoIcons.doc_text_fill, IosColors.gray),
    Icons.warning_amber_rounded: (CupertinoIcons.exclamationmark_triangle_fill, IosColors.orange),
    Icons.star_outline: (CupertinoIcons.star_fill, IosColors.yellow),
    Icons.star_rounded: (CupertinoIcons.star_fill, IosColors.yellow),
    Icons.event_rounded: (CupertinoIcons.calendar, IosColors.red),
    Icons.event_available_outlined: (CupertinoIcons.calendar_badge_plus, IosColors.red),
    Icons.event_busy_outlined: (CupertinoIcons.calendar_badge_minus, IosColors.gray),
    Icons.calendar_month_outlined: (CupertinoIcons.calendar, IosColors.red),
    Icons.local_offer_outlined: (CupertinoIcons.tag_fill, IosColors.pink),
    Icons.local_offer_rounded: (CupertinoIcons.tag_fill, IosColors.pink),
    Icons.local_shipping_outlined: (CupertinoIcons.car_fill, IosColors.orange),
    Icons.content_cut_outlined: (CupertinoIcons.scissors, IosColors.purple),
    Icons.handyman_outlined: (CupertinoIcons.hammer_fill, IosColors.brown),
    Icons.build_outlined: (CupertinoIcons.hammer_fill, IosColors.brown),
    Icons.photo_library_outlined: (CupertinoIcons.photo_fill_on_rectangle_fill, IosColors.purple),
    Icons.photo_camera_outlined: (CupertinoIcons.camera_fill, IosColors.gray),
    Icons.folder_open_outlined: (CupertinoIcons.folder_fill, IosColors.blue),
    Icons.description_outlined: (CupertinoIcons.doc_fill, IosColors.gray),
    Icons.copy_rounded: (CupertinoIcons.doc_on_doc_fill, IosColors.gray),
    Icons.phone_rounded: (CupertinoIcons.phone_fill, IosColors.blue),
    Icons.call_rounded: (CupertinoIcons.phone_fill, IosColors.blue),
    Icons.share_rounded: (CupertinoIcons.square_arrow_up, IosColors.blue),
    Icons.bolt_rounded: (CupertinoIcons.bolt_fill, IosColors.yellow),
    Icons.wb_sunny_rounded: (CupertinoIcons.sun_max_fill, IosColors.orange),
    Icons.search_rounded: (CupertinoIcons.search, IosColors.blue),
    Icons.manage_search_rounded: (CupertinoIcons.search, IosColors.blue),
    Icons.sos_rounded: (CupertinoIcons.exclamationmark_circle_fill, IosColors.red),
    Icons.emergency_rounded: (CupertinoIcons.exclamationmark_circle_fill, IosColors.red),
    Icons.track_changes_rounded: (CupertinoIcons.scope, IosColors.red),
    Icons.thumb_up_alt_outlined: (CupertinoIcons.hand_thumbsup_fill, IosColors.blue),
    Icons.language_rounded: (CupertinoIcons.globe, IosColors.blue),
    Icons.dark_mode_rounded: (CupertinoIcons.moon_fill, IosColors.indigo),
    Icons.light_mode_rounded: (CupertinoIcons.sun_max_fill, IosColors.orange),
    Icons.logout_rounded: (CupertinoIcons.square_arrow_right, IosColors.gray),
    Icons.delete_forever_outlined: (CupertinoIcons.trash_fill, IosColors.red),
  };

  /// Emoji (anciennes tuiles) → (symbole Apple, couleur)
  static const Map<String, (IconData, Color)> _emoji = {
    '🛒': (CupertinoIcons.cart_fill, IosColors.brand),
    '📅': (CupertinoIcons.calendar, IosColors.red),
    '📞': (CupertinoIcons.phone_fill, IosColors.blue),
    '📥': (CupertinoIcons.tray_fill, IosColors.blue),
    '✔️': (CupertinoIcons.checkmark_circle_fill, IosColors.brand),
    '🛍️': (CupertinoIcons.bag_fill, IosColors.brand),
    '✂️': (CupertinoIcons.scissors, IosColors.purple),
    '🕘': (CupertinoIcons.clock_fill, IosColors.orange),
    '🧰': (CupertinoIcons.hammer_fill, IosColors.brown),
    '🧾': (CupertinoIcons.doc_text_fill, IosColors.brown),
    '🗓️': (CupertinoIcons.calendar, IosColors.red),
    '📊': (CupertinoIcons.chart_bar_alt_fill, IosColors.indigo),
    '⭐': (CupertinoIcons.star_fill, IosColors.yellow),
    '💰': (CupertinoIcons.money_dollar_circle_fill, IosColors.orange),
    '🔎': (CupertinoIcons.search, IosColors.blue),
    '🎁': (CupertinoIcons.gift_fill, IosColors.pink),
  };

  /// Le symbole et la couleur d'une icône (null si inconnue)
  static (IconData, Color)? look(IconData icon) => _map[icon];
  static (IconData, Color)? lookEmoji(String e) => _emoji[e];

  @override
  Widget build(BuildContext context) {
    if (icon == Icons.map_outlined || icon == Icons.map_rounded) return AnimatedMapsIcon(size: size);
    final m = (emoji != null ? _emoji[emoji!] : null) ?? _map[icon];
    return IosTile(icon: m?.$1 ?? appleGlyph(icon), color: m?.$2 ?? IosColors.brand, size: size);
  }
}

/// Carré arrondi coloré (dégradé léger, reflet en haut) avec un symbole blanc : la tuile d'icône iOS
class IosTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  const IosTile({super.key, required this.icon, required this.color, this.size = 42});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.27),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color.lerp(color, Colors.white, 0.18)!, color],
          ),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.28), blurRadius: size * 0.22, offset: Offset(0, size * 0.08))],
        ),
        child: Icon(icon, size: size * 0.56, color: Colors.white),
      );
}

/// Équivalent Apple d'une icône Material courante (sinon l'icône elle-même)
IconData appleGlyph(IconData i) => _glyphs[i] ?? i;
final Map<IconData, IconData> _glyphs = {
  for (final e in ArtIcon._map.entries) e.key: e.value.$1,
  Icons.notifications_none: CupertinoIcons.bell,
  Icons.inbox_outlined: CupertinoIcons.tray,
  Icons.lock_outline: CupertinoIcons.lock,
  Icons.search_off_rounded: CupertinoIcons.search,
  Icons.event_available_outlined: CupertinoIcons.calendar,
  Icons.chat_bubble_outline: CupertinoIcons.chat_bubble,
  Icons.dynamic_feed_outlined: CupertinoIcons.dot_radiowaves_left_right,
  Icons.favorite_border: CupertinoIcons.heart,
  Icons.receipt_long_outlined: CupertinoIcons.doc_text,
  Icons.inventory_2_outlined: CupertinoIcons.cube_box,
  Icons.local_offer_outlined: CupertinoIcons.tag,
  Icons.bookmark_border_rounded: CupertinoIcons.bookmark,
  Icons.photo_library_outlined: CupertinoIcons.photo_on_rectangle,
  Icons.storefront_outlined: CupertinoIcons.building_2_fill,
  Icons.person_search_outlined: CupertinoIcons.person_2,
  Icons.star_border_rounded: CupertinoIcons.star,
  Icons.shopping_bag_outlined: CupertinoIcons.bag,
  Icons.campaign_outlined: CupertinoIcons.speaker_3_fill,
  Icons.campaign_rounded: CupertinoIcons.speaker_3_fill,
  Icons.local_fire_department_rounded: CupertinoIcons.flame_fill,
  Icons.gavel_outlined: CupertinoIcons.hammer_fill,
  Icons.assignment_late_outlined: CupertinoIcons.exclamationmark_square_fill,
  Icons.payments_rounded: CupertinoIcons.money_dollar_circle_fill,
  Icons.event_available_rounded: CupertinoIcons.calendar_badge_plus,
  Icons.inventory_2_rounded: CupertinoIcons.cube_box_fill,
  Icons.support_agent_outlined: CupertinoIcons.question_circle_fill,
  Icons.mode_comment_outlined: CupertinoIcons.chat_bubble_fill,
};

/// Icône Maps animée : carte + épingle bordeaux qui saute doucement (avec son ombre)
class AnimatedMapsIcon extends StatefulWidget {
  final double size;
  const AnimatedMapsIcon({super.key, this.size = 42});
  @override
  State<AnimatedMapsIcon> createState() => _AnimatedMapsIconState();
}

class _AnimatedMapsIconState extends State<AnimatedMapsIcon> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
    ..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return SizedBox(
      width: s,
      height: s,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(s * 0.27),
        child: Stack(alignment: Alignment.center, children: [
          Image.asset('assets/brand/maps_bg.png', width: s, height: s, fit: BoxFit.cover),
          AnimatedBuilder(
            animation: _c,
            builder: (_, __) {
              // Saut pendant les 40 % premiers du cycle, puis repos
              final t = (_c.value / 0.4).clamp(0.0, 1.0);
              final jump = t >= 1 ? 0.0 : Curves.easeOut.transform(1 - (2 * t - 1).abs());
              return Stack(alignment: Alignment.center, children: [
                Positioned(
                  bottom: s * 0.16,
                  child: Container(
                    width: s * (0.30 - 0.10 * jump),
                    height: s * 0.07,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.22 - 0.1 * jump),
                      borderRadius: BorderRadius.circular(s),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: Offset(0, -s * 0.06 - s * 0.16 * jump),
                  child: Icon(CupertinoIcons.location_solid, size: s * 0.6, color: IosColors.brand, shadows: const [
                    Shadow(color: Color(0x40000000), blurRadius: 4, offset: Offset(0, 2)),
                  ]),
                ),
              ]);
            },
          ),
        ]),
      ),
    );
  }
}

/// Grande tuile illustrée (image + titre + petite phrase), pour les raccourcis.
class ArtTile extends StatelessWidget {
  final IconData icon;
  final String? asset;
  final String? emoji;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  const ArtTile(
      {super.key, required this.icon, this.asset, this.emoji, required this.title, this.subtitle, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(children: [
              ArtIcon(icon, size: 52, asset: asset, emoji: emoji),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, height: 1.15)),
                  if (subtitle != null) ...[
                    const SizedBox(height: 3),
                    Text(subtitle!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.textSecondary, fontSize: 11.5, height: 1.2)),
                  ],
                ]),
              ),
            ]),
          ),
        ),
      );
}

/// Symbole seul (sans tuile) en style Apple, dans sa couleur
class ArtGlyph extends StatelessWidget {
  final IconData icon;
  final double size;
  final String? emoji;
  final bool dim;
  const ArtGlyph(this.icon, {super.key, this.size = 24, this.emoji, this.dim = false});

  @override
  Widget build(BuildContext context) {
    if (icon == Icons.map_outlined || icon == Icons.map_rounded) {
      return SizedBox(width: size + 4, height: size + 4, child: Center(child: AnimatedMapsIcon(size: size)));
    }
    final m = ArtIcon.look(icon);
    final w = Icon(m?.$1 ?? appleGlyph(icon), size: size, color: dim ? AppColors.textSecondary : (m?.$2 ?? AppColors.accentDark));
    return SizedBox(width: size + 4, height: size + 4, child: Center(child: w));
  }
}
