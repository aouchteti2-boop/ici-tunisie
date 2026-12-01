import 'package:flutter/material.dart';
import 'theme.dart';

/// Chemin d'une illustration : « brand/maps » → assets/brand/maps.png, « cafes » → assets/categories/cafes.png
String artPath(String a) => a.contains('/') ? 'assets/$a.png' : 'assets/categories/$a.png';

/// Image d'un bouton : une illustration Houmti (assets/categories) ou une image colorée (emoji)
/// posée sur une tuile pastel, dans le même style que les catégories.
/// On la choisit à partir de l'icône du bouton : il suffit de remplacer `Icon(Icons.x)` par `ArtIcon(Icons.x)`.
class ArtIcon extends StatelessWidget {
  final IconData icon;
  final double size;

  /// Forcer une illustration (nom de fichier de assets/categories, sans .png) ou un emoji.
  final String? asset;
  final String? emoji;
  const ArtIcon(this.icon, {super.key, this.size = 42, this.asset, this.emoji});

  static const _peach = Color(0xFFFFEEE4);
  static const _rose = Color(0xFFF6E3E8);
  static const _sky = Color(0xFFE8F1FF);
  static const _lilac = Color(0xFFF0EAFF);
  static const _sand = Color(0xFFFFF1D6);
  static const _grey = Color(0xFFF1F1F3);

  /// icône → (illustration, emoji, fond)
  static final Map<IconData, (String?, String?, Color)> _map = {
    Icons.home_rounded: (null, '🏠', _peach),
    Icons.home_outlined: (null, '🏠', _peach),
    Icons.receipt_long_rounded: (null, '🧾', _grey),
    Icons.inbox_rounded: (null, '📥', _sky),
    Icons.inbox_outlined: (null, '📥', _sky),
    Icons.person_rounded: (null, '👤', _sky),
    Icons.chat_bubble_rounded: (null, '💬', _sky),
    Icons.shopping_bag_rounded: (null, '🛍️', _rose),
    Icons.dynamic_feed_outlined: (null, '📣', _rose),
    Icons.check_circle_outline_rounded: (null, '👌', _sand),
    Icons.favorite_border: (null, '❤️', _rose),
    // lieux / zone
    Icons.location_on_outlined: (null, '📍', _rose),
    Icons.location_on_rounded: (null, '📍', _rose),
    Icons.place_outlined: (null, '📍', _rose),
    Icons.map_outlined: ('brand/maps', null, _sky),
    Icons.map_rounded: ('brand/maps', null, _sky),
    // notifications / rappels
    Icons.notifications_active_outlined: (null, '🔔', _sand),
    Icons.notifications_none_rounded: (null, '🔔', _sand),
    Icons.notifications_rounded: (null, '🔔', _sand),
    Icons.bedtime_outlined: (null, '🌙', _lilac),
    Icons.schedule_outlined: (null, '⏰', _sand),
    Icons.alarm_rounded: (null, '⏰', _sand),
    // compte
    Icons.person_outline: (null, '👤', _sky),
    Icons.badge_outlined: (null, '🪪', _sky),
    Icons.interests_rounded: ('aide-seniors', null, _rose),
    Icons.privacy_tip_outlined: ('serrurerie', null, _grey),
    Icons.lock_outline: ('serrurerie', null, _grey),
    Icons.card_giftcard_rounded: (null, '🎁', _rose),
    Icons.account_balance_wallet_outlined: (null, '👛', _peach),
    Icons.payments_outlined: (null, '💵', _sand),
    Icons.workspace_premium_outlined: (null, '🏅', _sand),
    Icons.verified_rounded: (null, '🏅', _sand),
    Icons.verified_outlined: (null, '🏅', _sand),
    Icons.help_outline_rounded: (null, '🛟', _sky),
    Icons.rule_outlined: (null, '📜', _sand),
    Icons.warning_amber_rounded: (null, '⚠️', _sand),
    Icons.star_outline: (null, '⭐', _sand),
    Icons.star_rounded: (null, '⭐', _sand),
    // agenda / réservations
    Icons.event_rounded: (null, '📅', _sky),
    Icons.event_available_outlined: (null, '📅', _sky),
    Icons.event_busy_outlined: (null, '🗓️', _grey),
    Icons.calendar_month_outlined: (null, '📅', _sky),
    // commerce
    Icons.receipt_long_outlined: (null, '🧾', _grey),
    Icons.request_quote_outlined: (null, '📝', _sand),
    Icons.local_offer_outlined: (null, '🏷️', _rose),
    Icons.local_offer_rounded: (null, '🏷️', _rose),
    Icons.add_shopping_cart_rounded: ('supermarches', null, _rose),
    Icons.shopping_basket_outlined: ('epiceries', null, _rose),
    Icons.shopping_bag_outlined: ('vetements', null, _rose),
    Icons.storefront_outlined: ('autres-commerces', null, _rose),
    Icons.storefront_rounded: ('autres-commerces', null, _rose),
    Icons.local_shipping_outlined: ('transport-livraison', null, _rose),
    Icons.content_cut_outlined: ('coiffure', null, _lilac),
    Icons.handyman_outlined: ('reparation-bricolage', null, _peach),
    Icons.build_outlined: ('reparation-bricolage', null, _peach),
    Icons.photo_library_outlined: ('photo-evenements', null, _sky),
    Icons.photo_camera_outlined: ('photo-evenements', null, _sky),
    Icons.folder_open_outlined: (null, '📂', _sand),
    Icons.description_outlined: (null, '📄', _grey),
    // échanges
    Icons.chat_rounded: (null, '💬', _sky),
    Icons.chat_bubble_outline_rounded: (null, '💬', _sky),
    Icons.copy_rounded: (null, '📋', _grey),
    Icons.phone_rounded: ('telephonie', null, _sky),
    Icons.call_rounded: ('telephonie', null, _sky),
    Icons.share_rounded: (null, '📤', _sky),
    // Live / bons plans
    Icons.dynamic_feed_rounded: (null, '📣', _rose),
    Icons.bolt_rounded: (null, '⚡', _sand),
    Icons.wb_sunny_rounded: (null, '☀️', _sand),
    Icons.search_rounded: (null, '🔎', _sky),
    Icons.manage_search_rounded: (null, '🔎', _sky),
    Icons.sos_rounded: (null, '🚨', _rose),
    Icons.emergency_rounded: (null, '🚨', _rose),
    Icons.track_changes_rounded: (null, '🎯', _rose),
    Icons.thumb_up_alt_outlined: (null, '👍', _sand),
    Icons.favorite_border_rounded: (null, '❤️', _rose),
    Icons.favorite_rounded: (null, '❤️', _rose),
    Icons.language_rounded: (null, '🌍', _sky),
    Icons.dark_mode_rounded: (null, '🌙', _lilac),
    Icons.light_mode_rounded: (null, '☀️', _sand),
    Icons.logout_rounded: (null, '🚪', _grey),
    Icons.delete_forever_outlined: (null, '🗑️', _grey),
  };

  @override
  Widget build(BuildContext context) {
    final m = _map[icon];
    final a = asset ?? (emoji == null ? m?.$1 : null);
    final e = emoji ?? m?.$2;
    final bg = m?.$3 ?? AppColors.soft;
    final r = BorderRadius.circular(size * 0.3);
    if (a != null) {
      return ClipRRect(
        borderRadius: r,
        child: Image.asset(artPath(a), width: size, height: size, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
      );
    }
    final dark = AppTheme.dark;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: r,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? [Color.lerp(bg, Colors.black, 0.72)!, Color.lerp(bg, Colors.black, 0.82)!]
              : [bg, Color.lerp(bg, Colors.white, 0.55)!],
        ),
        border: Border.all(color: dark ? Colors.white10 : Colors.black.withValues(alpha: 0.04)),
      ),
      child: e != null
          ? Text(e,
              style: TextStyle(fontSize: size * 0.5, height: 1, shadows: const [
                Shadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 2)),
              ]))
          : Icon(icon, size: size * 0.52, color: AppColors.accent),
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

/// Image seule (sans tuile) pour une icône : emoji / illustration de la table d'ArtIcon, sinon l'icône.
class ArtGlyph extends StatelessWidget {
  final IconData icon;
  final double size;
  final String? emoji;
  final bool dim;
  const ArtGlyph(this.icon, {super.key, this.size = 24, this.emoji, this.dim = false});

  @override
  Widget build(BuildContext context) {
    final m = ArtIcon._map[icon];
    final e = emoji ?? m?.$2;
    final a = emoji == null ? m?.$1 : null;
    Widget w;
    if (e != null) {
      w = Text(e,
          style: TextStyle(fontSize: size * 0.92, height: 1.1, shadows: const [
            Shadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1.5)),
          ]));
    } else if (a != null) {
      w = ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.25),
          child: Image.asset(artPath(a), width: size, height: size, fit: BoxFit.cover));
    } else {
      w = Icon(icon, size: size, color: AppColors.accent);
    }
    return SizedBox(
      width: size + 4,
      height: size + 4,
      child: Center(child: dim ? Opacity(opacity: 0.55, child: w) : w),
    );
  }
}
