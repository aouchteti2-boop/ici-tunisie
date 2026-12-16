import '../guest/visitor.dart' show requireAccount;
import 'package:flutter/material.dart';
import '../../core/config.dart';
import '../../core/acting_shop.dart';

/// Favoris du client connecté (C37).
class FavoritesController extends ChangeNotifier {
  FavoritesController._();
  static final FavoritesController i = FavoritesController._();

  final Set<String> ids = {};
  String? _uid;
  bool _loaded = false;

  bool isFav(String proId) => ids.contains(proId);

  Future<void> ensureLoaded() async {
    final uid = myUidOrNull;
    if (uid == null) {
      ids.clear();
      _uid = null;
      _loaded = false;
      return;
    }
    if (_uid == uid && _loaded) return;
    final data = await supabase.from('favorites').select('professional_id').eq('user_id', uid);
    ids.clear();
    for (final r in data) {
      ids.add(r['professional_id'] as String);
    }
    _uid = uid;
    _loaded = true;
    notifyListeners();
  }

  Future<void> toggle(String proId) async {
    // Visiteur : les favoris demandent un compte
    if (myUidOrNull == null) {
      await requireAccount(null, 'acc_why_fav');
      return;
    }
    final uid = myUid;
    if (ids.contains(proId)) {
      await supabase.from('favorites').delete().eq('user_id', uid).eq('professional_id', proId);
      ids.remove(proId);
    } else {
      await supabase.from('favorites').insert({'user_id': uid, 'professional_id': proId});
      ids.add(proId);
    }
    notifyListeners();
  }
}
