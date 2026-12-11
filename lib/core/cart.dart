import 'dart:convert';
import 'package:flutter/material.dart';
import 'l10n.dart';
import 'acting_shop.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'config.dart';

/// Un article du panier (un produit d'une boutique).
class CartItem {
  final String commerceId;
  final String commerceName;
  final String productId;
  final String title;
  final num price; // prix au moment de l'ajout (le serveur recalcule à la commande)
  final num? normalPrice; // prix normal quand c'est une vente flash
  final String? image;
  int quantity;

  CartItem({
    required this.commerceId,
    required this.commerceName,
    required this.productId,
    required this.title,
    required this.price,
    this.normalPrice,
    this.image,
    this.quantity = 1,
  });

  num get total => price * quantity;

  Map<String, dynamic> toJson() => {
        'c': commerceId,
        'cn': commerceName,
        'p': productId,
        't': title,
        'pr': price,
        'np': normalPrice,
        'i': image,
        'q': quantity,
      };

  static CartItem? fromJson(Map<String, dynamic> m) {
    try {
      return CartItem(
        commerceId: m['c'] as String,
        commerceName: (m['cn'] as String?) ?? '',
        productId: m['p'] as String,
        title: (m['t'] as String?) ?? '',
        price: (m['pr'] as num?) ?? 0,
        normalPrice: m['np'] as num?,
        image: m['i'] as String?,
        quantity: ((m['q'] as num?) ?? 1).toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}

/// Panier unique du client (toutes les boutiques), gardé sur le téléphone.
/// Une commande est passée boutique par boutique.
class Cart extends ChangeNotifier {
  Cart._();
  static final Cart i = Cart._();

  final List<CartItem> _items = [];
  String? _owner;

  List<CartItem> get items => List.unmodifiable(_items);
  int get count => _items.fold(0, (s, e) => s + e.quantity);
  bool get isEmpty => _items.isEmpty;

  String get _key => 'houmti_cart_${_owner ?? 'anon'}';

  /// Charge le panier du compte connecté (chaque compte a le sien).
  Future<void> load() async {
    final uid = myUidOrNull;
    if (uid == _owner && _items.isNotEmpty) return;
    _owner = uid;
    _items.clear();
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString(_key);
      if (raw != null) {
        for (final e in (jsonDecode(raw) as List)) {
          final it = CartItem.fromJson(Map<String, dynamic>.from(e as Map));
          if (it != null && it.quantity > 0) _items.add(it);
        }
      }
    } catch (_) {}
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      final sp = await SharedPreferences.getInstance();
      await sp.setString(_key, jsonEncode([for (final e in _items) e.toJson()]));
    } catch (_) {}
  }

  int quantityOf(String productId) {
    for (final e in _items) {
      if (e.productId == productId) return e.quantity;
    }
    return 0;
  }

  /// Ajoute (ou met à jour le prix si une vente flash commence / se termine).
  void add(CartItem item, {int quantity = 1}) {
    // Mode client : pas d'achat dans sa propre boutique
    if (item.commerceId == myUidOrNull) {
      rootMessenger.currentState?.showSnackBar(SnackBar(content: Text(tr('cm_own_shop'))));
      return;
    }
    final i = _items.indexWhere((e) => e.productId == item.productId);
    if (i >= 0) {
      final old = _items[i];
      _items[i] = CartItem(
        commerceId: item.commerceId,
        commerceName: item.commerceName.isEmpty ? old.commerceName : item.commerceName,
        productId: item.productId,
        title: item.title,
        price: item.price,
        normalPrice: item.normalPrice,
        image: item.image ?? old.image,
        quantity: (old.quantity + quantity).clamp(1, 999),
      );
    } else {
      item.quantity = quantity.clamp(1, 999);
      _items.add(item);
    }
    _save();
  }

  void setQuantity(String productId, int quantity) {
    final i = _items.indexWhere((e) => e.productId == productId);
    if (i < 0) return;
    if (quantity <= 0) {
      _items.removeAt(i);
    } else {
      _items[i].quantity = quantity.clamp(1, 999);
    }
    _save();
  }

  void remove(String productId) => setQuantity(productId, 0);

  void clearCommerce(String commerceId) {
    _items.removeWhere((e) => e.commerceId == commerceId);
    _save();
  }

  void clear() {
    _items.clear();
    _save();
  }

  /// Articles regroupés par boutique (dans l'ordre d'ajout).
  Map<String, List<CartItem>> get byCommerce {
    final m = <String, List<CartItem>>{};
    for (final e in _items) {
      m.putIfAbsent(e.commerceId, () => []).add(e);
    }
    return m;
  }

  List<Map<String, dynamic>> orderItemsFor(String commerceId) => [
        for (final e in _items)
          if (e.commerceId == commerceId) {'product_id': e.productId, 'quantity': e.quantity},
      ];
}
