// Favoris, vus récemment, liens de partage, suivi visuel de commande, graphiques commerçant.
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core.dart';
import 'i18n.dart';

const kSiteUrl = String.fromEnvironment('SITE_URL', defaultValue: 'https://houmti-d71f3--market-dwb4h8g2.web.app');

/// Favoris et produits vus récemment (gardés sur l'appareil)
class Saved extends ChangeNotifier {
  static final i = Saved();
  final Map<String, Map<String, dynamic>> favorites = {};
  final List<Map<String, dynamic>> recent = [];

  static Map<String, dynamic> card(Map<String, dynamic> p) {
    final m = asMap(p['merchant']);
    return {
      'id': p['id'], 'name': p['name'], 'price': p['price'], 'old_price': p['old_price'],
      'image': p['image'] ?? (p['images'] as List?)?.firstOrNull, 'stock': p['stock'],
      'merchant': p['merchant'] is Map ? m['name'] : p['merchant'], 'verified': p['merchant'] is Map ? m['verified'] : p['verified'],
    };
  }

  Future<void> load() async {
    final sp = await SharedPreferences.getInstance();
    try {
      for (final x in jsonDecode(sp.getString('mk_fav') ?? '[]') as List) {
        final m = asMap(x);
        favorites['${m['id']}'] = m;
      }
      recent.addAll(asList(jsonDecode(sp.getString('mk_recent') ?? '[]')));
    } catch (e, st) { logError(e, 'more', st); }
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    sp.setString('mk_fav', jsonEncode(favorites.values.toList()));
    sp.setString('mk_recent', jsonEncode(recent));
    notifyListeners();
  }

  bool isFav(String id) => favorites.containsKey(id);
  void toggleFav(Map<String, dynamic> p) {
    final id = '${p['id']}';
    final on = !isFav(id);
    on ? favorites[id] = card(p) : favorites.remove(id);
    _save();
    // Alerte baisse de prix pour les favoris (compte connecté)
    if (sb.auth.currentUser != null) sb.rpc('mk_price_watch', params: {'p_product': id, 'p_on': on}).catchError((_) => null);
  }

  void seen(Map<String, dynamic> p) {
    recent.removeWhere((x) => x['id'] == p['id']);
    recent.insert(0, card(p));
    if (recent.length > 12) recent.removeRange(12, recent.length);
    _save();
  }
}

void shareLink(BuildContext context, String kind, String id, String title) {
  // Pages /p/<id>/ et /s/<id>/ : aperçu avec photo, nom et prix sur WhatsApp et Facebook
  final url = '$kSiteUrl/$kind/$id/';
  Clipboard.setData(ClipboardData(text: '$title\n$url'));
  toast(context, t('link_copied'));
}

// ------------------------------------------------------------------ Suivi visuel de la commande
const _steps = ['pending_merchant', 'accepted', 'assigned_company', 'picked_up', 'out_for_delivery', 'delivered'];
int _stepOf(String s) => switch (s) {
      'pending_merchant' => 0,
      'accepted' || 'awaiting_assignment' => 1,
      'assigned_company' || 'assigned_driver' => 2,
      'picked_up' || 'in_transit' => 3,
      'out_for_delivery' => 4,
      'delivered' || 'return_requested' || 'returning' || 'returned' => 5,
      _ => -1,
    };

class OrderProgress extends StatelessWidget {
  final String status;
  const OrderProgress(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final cur = _stepOf(status);
    if (cur < 0) return const SizedBox.shrink();
    const icons = [Icons.hourglass_top_rounded, Icons.thumb_up_alt_rounded, Icons.local_shipping_rounded, Icons.inventory_2_rounded,
      Icons.delivery_dining_rounded, Icons.home_rounded];
    return Box(padding: const EdgeInsets.fromLTRB(10, 14, 10, 10), children: [
      Row(children: [
        for (var i = 0; i < _steps.length; i++) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            width: i == cur ? 38 : 30,
            height: i == cur ? 38 : 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < cur ? cGreen : i == cur ? cBlue : cLine,
              boxShadow: i == cur ? const [BoxShadow(color: Color(0x551565D8), blurRadius: 12)] : null,
            ),
            child: Icon(i < cur ? Icons.check_rounded : icons[i], color: i <= cur ? Colors.white : cMuted, size: i == cur ? 20 : 16),
          ),
          if (i < _steps.length - 1) Expanded(child: Container(height: 3, color: i < cur ? cGreen : cLine)),
        ],
      ]),
      const SizedBox(height: 10),
      Text(t('s_${_steps[cur]}'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w900, color: cNavy)),
    ]);
  }
}

// ------------------------------------------------------------------ Graphique des ventes (14 jours)
class SalesBars extends StatelessWidget {
  final List<Map<String, dynamic>> days;
  const SalesBars(this.days, {super.key});
  @override
  Widget build(BuildContext context) {
    final maxV = days.fold<num>(0, (a, d) => (d['sales'] as num? ?? 0) > a ? d['sales'] as num : a);
    final total = days.fold<num>(0, (a, d) => a + (d['sales'] as num? ?? 0));
    final orders = days.fold<num>(0, (a, d) => a + (d['orders'] as num? ?? 0));
    return Box(children: [
      Row(children: [
        Text(t('sales_14d'), style: const TextStyle(fontWeight: FontWeight.w900)),
        const Spacer(),
        Text('${money(total)} · $orders ${t('m_k_total')}', style: const TextStyle(color: cBlue, fontWeight: FontWeight.w800)),
      ]),
      const SizedBox(height: 14),
      SizedBox(
        height: 120,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final d in days)
            Expanded(
              child: Tooltip(
                message: '${'${d['day']}'.substring(5)} · ${money(d['sales'])} · ${d['orders']}',
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 500),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: maxV == 0 ? 4 : 4 + 100 * ((d['sales'] as num? ?? 0) / maxV),
                    decoration: BoxDecoration(
                      color: d == days.last ? cOrange : cBlue,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text('${'${d['day']}'.substring(8)}', style: const TextStyle(fontSize: 9, color: cMuted)),
                ]),
              ),
            ),
        ]),
      ),
    ]);
  }
}
