import 'package:flutter/material.dart';
import 'theme.dart';

/// Chemin d'une illustration : « brand/maps » → assets/brand/maps.png, « cafes » → assets/categories/cafes.png
String artPath(String a) => a.contains('/') ? 'assets/$a.png' : 'assets/categories/$a.png';

/// Couleurs « système » façon iOS pour les tuiles d'icônes (pas de vert : la marque est bordeaux)
class IosColors {
  // Marque Houmti : seulement rouge, noir et blanc.
  static const blue = Color(0xFF1C1C1E);
  static const indigo = Color(0xFF1C1C1E);
  static const purple = Color(0xFF1C1C1E);
  static const pink = Color(0xFFE62117);
  static const red = Color(0xFFE62117);
  static const orange = Color(0xFFE62117);
  static const yellow = Color(0xFFE62117);
  static const teal = Color(0xFF1C1C1E);
  static const gray = Color(0xFF1C1C1E);
  static const brown = Color(0xFF1C1C1E);
  static const brand = Color(0xFFE62117);
  static const black = Color(0xFF1C1C1E);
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
    Icons.home_rounded: (Icons.home_rounded, IosColors.brand),
    Icons.home_outlined: (Icons.home_rounded, IosColors.brand),
    Icons.receipt_long_rounded: (Icons.receipt_long_rounded, IosColors.brown),
    Icons.receipt_long_outlined: (Icons.receipt_long_rounded, IosColors.brown),
    Icons.request_quote_outlined: (Icons.request_quote_rounded, IosColors.orange),
    Icons.inbox_rounded: (Icons.inbox_rounded, IosColors.blue),
    Icons.inbox_outlined: (Icons.inbox_rounded, IosColors.blue),
    Icons.person_rounded: (Icons.person_rounded, IosColors.gray),
    Icons.person_outline: (Icons.person_rounded, IosColors.gray),
    Icons.chat_bubble_rounded: (Icons.forum_rounded, IosColors.blue),
    Icons.chat_bubble_outline_rounded: (Icons.forum_rounded, IosColors.blue),
    Icons.chat_rounded: (Icons.chat_bubble_rounded, IosColors.blue),
    Icons.shopping_bag_rounded: (Icons.shopping_bag_rounded, IosColors.brand),
    Icons.shopping_bag_outlined: (Icons.shopping_bag_rounded, IosColors.brand),
    Icons.shopping_basket_outlined: (Icons.shopping_bag_rounded, IosColors.brand),
    Icons.add_shopping_cart_rounded: (Icons.add_shopping_cart_rounded, IosColors.brand),
    Icons.storefront_outlined: (Icons.storefront_rounded, IosColors.brand),
    Icons.storefront_rounded: (Icons.storefront_rounded, IosColors.brand),
    Icons.dynamic_feed_outlined: (Icons.podcasts_rounded, IosColors.brand),
    Icons.dynamic_feed_rounded: (Icons.podcasts_rounded, IosColors.brand),
    Icons.check_circle_outline_rounded: (Icons.check_circle_rounded, IosColors.brand),
    Icons.favorite_border: (Icons.favorite_rounded, IosColors.pink),
    Icons.favorite_border_rounded: (Icons.favorite_rounded, IosColors.pink),
    Icons.favorite_rounded: (Icons.favorite_rounded, IosColors.pink),
    Icons.interests_rounded: (Icons.favorite_rounded, IosColors.pink),
    Icons.location_on_outlined: (Icons.location_on_rounded, IosColors.blue),
    Icons.location_on_rounded: (Icons.location_on_rounded, IosColors.blue),
    Icons.place_outlined: (Icons.location_on_rounded, IosColors.blue),
    Icons.map_outlined: (Icons.map_rounded, IosColors.teal),
    Icons.map_rounded: (Icons.map_rounded, IosColors.teal),
    Icons.notifications_active_outlined: (Icons.notifications_rounded, IosColors.red),
    Icons.notifications_none_rounded: (Icons.notifications_rounded, IosColors.red),
    Icons.notifications_rounded: (Icons.notifications_rounded, IosColors.red),
    Icons.bedtime_outlined: (Icons.dark_mode_rounded, IosColors.indigo),
    Icons.schedule_outlined: (Icons.alarm_rounded, IosColors.orange),
    Icons.alarm_rounded: (Icons.alarm_rounded, IosColors.orange),
    Icons.badge_outlined: (Icons.badge_rounded, IosColors.blue),
    Icons.privacy_tip_outlined: (Icons.lock_rounded, IosColors.gray),
    Icons.lock_outline: (Icons.lock_rounded, IosColors.gray),
    Icons.card_giftcard_rounded: (Icons.card_giftcard_rounded, IosColors.pink),
    Icons.account_balance_wallet_outlined: (Icons.account_balance_wallet_rounded, IosColors.indigo),
    Icons.payments_outlined: (Icons.payments_rounded, IosColors.orange),
    Icons.workspace_premium_outlined: (Icons.workspace_premium_rounded, IosColors.yellow),
    Icons.verified_rounded: (Icons.verified_rounded, IosColors.blue),
    Icons.verified_outlined: (Icons.verified_rounded, IosColors.blue),
    Icons.help_outline_rounded: (Icons.help_rounded, IosColors.blue),
    Icons.rule_outlined: (Icons.receipt_long_rounded, IosColors.gray),
    Icons.warning_amber_rounded: (Icons.warning_rounded, IosColors.orange),
    Icons.star_outline: (Icons.star_rounded, IosColors.yellow),
    Icons.star_rounded: (Icons.star_rounded, IosColors.yellow),
    Icons.event_rounded: (Icons.calendar_month_rounded, IosColors.red),
    Icons.event_available_outlined: (Icons.event_available_rounded, IosColors.red),
    Icons.event_busy_outlined: (Icons.event_busy_rounded, IosColors.gray),
    Icons.calendar_month_outlined: (Icons.calendar_month_rounded, IosColors.red),
    Icons.local_offer_outlined: (Icons.local_offer_rounded, IosColors.pink),
    Icons.local_offer_rounded: (Icons.local_offer_rounded, IosColors.pink),
    Icons.local_shipping_outlined: (Icons.local_shipping_rounded, IosColors.orange),
    Icons.content_cut_outlined: (Icons.content_cut_rounded, IosColors.purple),
    Icons.handyman_outlined: (Icons.handyman_rounded, IosColors.brown),
    Icons.build_outlined: (Icons.handyman_rounded, IosColors.brown),
    Icons.photo_library_outlined: (Icons.photo_library_rounded, IosColors.purple),
    Icons.photo_camera_outlined: (Icons.photo_camera_rounded, IosColors.gray),
    Icons.folder_open_outlined: (Icons.folder_rounded, IosColors.blue),
    Icons.description_outlined: (Icons.description_rounded, IosColors.gray),
    Icons.copy_rounded: (Icons.content_copy_rounded, IosColors.gray),
    Icons.phone_rounded: (Icons.call_rounded, IosColors.blue),
    Icons.call_rounded: (Icons.call_rounded, IosColors.blue),
    Icons.share_rounded: (Icons.ios_share_rounded, IosColors.blue),
    Icons.bolt_rounded: (Icons.bolt_rounded, IosColors.yellow),
    Icons.wb_sunny_rounded: (Icons.wb_sunny_rounded, IosColors.orange),
    Icons.search_rounded: (Icons.search_rounded, IosColors.blue),
    Icons.manage_search_rounded: (Icons.search_rounded, IosColors.blue),
    Icons.sos_rounded: (Icons.sos_rounded, IosColors.red),
    Icons.emergency_rounded: (Icons.sos_rounded, IosColors.red),
    Icons.track_changes_rounded: (Icons.track_changes_rounded, IosColors.red),
    Icons.thumb_up_alt_outlined: (Icons.thumb_up_rounded, IosColors.blue),
    Icons.language_rounded: (Icons.language_rounded, IosColors.blue),
    Icons.dark_mode_rounded: (Icons.dark_mode_rounded, IosColors.indigo),
    Icons.light_mode_rounded: (Icons.wb_sunny_rounded, IosColors.orange),
    Icons.logout_rounded: (Icons.logout_rounded, IosColors.gray),
    Icons.delete_forever_outlined: (Icons.delete_rounded, IosColors.red),
  };

  /// Emoji (anciennes tuiles) → (symbole Apple, couleur)
  static const Map<String, (IconData, Color)> _emoji = {
    '🛒': (Icons.shopping_cart_rounded, IosColors.brand),
    '📅': (Icons.calendar_month_rounded, IosColors.red),
    '📞': (Icons.call_rounded, IosColors.blue),
    '📥': (Icons.inbox_rounded, IosColors.blue),
    '✔️': (Icons.check_circle_rounded, IosColors.brand),
    '🛍️': (Icons.shopping_bag_rounded, IosColors.brand),
    '✂️': (Icons.content_cut_rounded, IosColors.purple),
    '🕘': (Icons.schedule_rounded, IosColors.orange),
    '🧰': (Icons.handyman_rounded, IosColors.brown),
    '🧾': (Icons.receipt_long_rounded, IosColors.brown),
    '🗓️': (Icons.calendar_month_rounded, IosColors.red),
    '📊': (Icons.bar_chart_rounded, IosColors.indigo),
    '⭐': (Icons.star_rounded, IosColors.yellow),
    '💰': (Icons.payments_rounded, IosColors.orange),
    '🔎': (Icons.search_rounded, IosColors.blue),
    '🎁': (Icons.card_giftcard_rounded, IosColors.pink),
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
  Widget build(BuildContext context) {
    // Tuile noire en mode sombre : on l'éclaircit un peu pour qu'elle se détache du fond noir.
    final isBlack = color.computeLuminance() < 0.03;
    final c = isBlack && AppTheme.dark ? const Color(0xFF3A3A3C) : color;
    final r = BorderRadius.circular(size * 0.27);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color.lerp(c, Colors.white, isBlack ? 0.14 : 0.2)!, c],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: 0.22), width: 0.8),
        boxShadow: [BoxShadow(color: c.withValues(alpha: 0.28), blurRadius: size * 0.22, offset: Offset(0, size * 0.08))],
      ),
      child: Stack(alignment: Alignment.center, children: [
        // reflet « verre » en haut de la tuile
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: size * 0.5,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.vertical(top: Radius.circular(size * 0.27)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white.withValues(alpha: 0.28), Colors.white.withValues(alpha: 0.0)],
              ),
            ),
          ),
        ),
        Icon(icon, size: size * 0.56, color: Colors.white),
      ]),
    );
  }
}

/// Équivalent Apple d'une icône Material courante (sinon l'icône elle-même)
IconData appleGlyph(IconData i) => _glyphs[i] ?? i;
final Map<IconData, IconData> _glyphs = {
  for (final e in ArtIcon._map.entries) e.key: e.value.$1,
  Icons.notifications_none: Icons.notifications_none_rounded,
  Icons.inbox_outlined: Icons.inbox_outlined,
  Icons.lock_outline: Icons.lock_outline_rounded,
  Icons.search_off_rounded: Icons.search_rounded,
  Icons.event_available_outlined: Icons.calendar_month_rounded,
  Icons.chat_bubble_outline: Icons.chat_bubble_outline_rounded,
  Icons.dynamic_feed_outlined: Icons.podcasts_rounded,
  Icons.favorite_border: Icons.favorite_border_rounded,
  Icons.receipt_long_outlined: Icons.receipt_long_outlined,
  Icons.inventory_2_outlined: Icons.inventory_2_outlined,
  Icons.local_offer_outlined: Icons.local_offer_outlined,
  Icons.bookmark_border_rounded: Icons.bookmark_border_rounded,
  Icons.photo_library_outlined: Icons.add_photo_alternate_outlined,
  Icons.storefront_outlined: Icons.storefront_rounded,
  Icons.person_search_outlined: Icons.people_alt_outlined,
  Icons.star_border_rounded: Icons.star_border_rounded,
  Icons.shopping_bag_outlined: Icons.shopping_bag_outlined,
  Icons.campaign_outlined: Icons.campaign_rounded,
  Icons.campaign_rounded: Icons.campaign_rounded,
  Icons.local_fire_department_rounded: Icons.local_fire_department_rounded,
  Icons.gavel_outlined: Icons.handyman_rounded,
  Icons.assignment_late_outlined: Icons.report_rounded,
  Icons.payments_rounded: Icons.payments_rounded,
  Icons.event_available_rounded: Icons.event_available_rounded,
  Icons.inventory_2_rounded: Icons.inventory_2_rounded,
  Icons.support_agent_outlined: Icons.help_rounded,
  Icons.mode_comment_outlined: Icons.chat_bubble_rounded,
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
                  child: Icon(Icons.location_on_rounded, size: s * 0.6, color: IosColors.brand, shadows: const [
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
