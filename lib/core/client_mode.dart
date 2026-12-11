import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'acting_shop.dart' show myUidOrNull;
import 'l10n.dart';
import 'motion.dart';
import 'theme.dart';

/// Mode client : un commerçant (ou un pro) utilise l'app comme un client normal — acheter, réserver, se faire livrer —
/// sans changer de compte. Le choix est gardé sur le téléphone.
class ClientMode extends ChangeNotifier {
  ClientMode._();
  static final ClientMode i = ClientMode._();
  bool _on = false;
  bool get on => _on;

  /// Texte du bouton « retour » du bandeau (Ma boutique / Mon espace pro / Mode livreur)
  String backKey = 'cm_back';

  static String _key(String uid) => 'lena_client_mode_$uid';

  Future<void> load() async {
    final uid = myUidOrNull;
    if (uid == null) return;
    try {
      final p = await SharedPreferences.getInstance();
      final v = p.getBool(_key(uid)) ?? false;
      if (v != _on) {
        _on = v;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> set(bool v) async {
    if (v == _on) return;
    _on = v;
    notifyListeners();
    final uid = myUidOrNull;
    if (uid == null) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(_key(uid), v);
    } catch (_) {}
  }
}

const _blue = Color(0xFF1565D8);
const _orange = Color(0xFFF2551D);
const _ink = Color(0xFF0B1F3A);

/// Feuille « Changer de compte » : boutique (mode commerçant) ou moi (mode client).
Future<void> showAccountSwitch(BuildContext context,
    {required String shopName,
    required String myName,
    IconData workIcon = Icons.storefront_rounded,
    String workSubKey = 'cm_shop_sub',
    String workTitleKey = 'cm_my_shop',
    String backKey = 'cm_back'}) async {
  final toClient = !ClientMode.i.on;
  var pick = toClient ? 1 : 0;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        Widget option(int i, IconData icon, Color c, String title, String sub) {
          final sel = pick == i;
          return GestureDetector(
            onTap: () => setS(() => pick = i),
            child: Container(
              margin: const EdgeInsets.only(top: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: sel ? c.withValues(alpha: 0.08) : null,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: sel ? c : AppColors.border, width: sel ? 2 : 1.5),
              ),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(16)),
                  child: Icon(icon, color: Colors.white, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: AppColors.text)),
                    Text(sub, style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                  ]),
                ),
                if (sel)
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                    child: const Icon(Icons.check_rounded, color: Colors.white, size: 18),
                  ),
              ]),
            ),
          );
        }

        return Padding(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Center(
              child: Container(width: 44, height: 5, decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(3))),
            ),
            const SizedBox(height: 16),
            Text(tr('cm_title'), style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: AppColors.text)),
            const SizedBox(height: 4),
            Text(tr('cm_sub'), style: TextStyle(fontSize: 14, color: AppColors.textSecondary)),
            const SizedBox(height: 8),
            option(0, workIcon, _blue, shopName.isEmpty ? tr(workTitleKey) : shopName, tr(workSubKey)),
            option(1, Icons.shopping_bag_rounded, _orange, myName.isEmpty ? tr('cm_me') : myName, tr('cm_client_sub')),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              height: 54,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _ink,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                onPressed: () {
                  tapFeedback();
                  Navigator.pop(ctx);
                  ClientMode.i.backKey = backKey;
                  ClientMode.i.set(pick == 1);
                },
                child: Text(tr(pick == 1 ? 'cm_go_client' : 'cm_go_shop'),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              ),
            ),
          ]),
        );
      },
    ),
  );
}

/// Petit bouton « ⇄ Mode client » (sur fond bleu : dark = true).
class ClientModePill extends StatelessWidget {
  final bool dark;
  final String shopName;
  final String myName;
  final IconData workIcon;
  final String workSubKey;
  final String workTitleKey;
  final String backKey;
  const ClientModePill(
      {super.key,
      this.dark = false,
      required this.shopName,
      required this.myName,
      this.workIcon = Icons.storefront_rounded,
      this.workSubKey = 'cm_shop_sub',
      this.workTitleKey = 'cm_my_shop',
      this.backKey = 'cm_back'});

  /// Pro des services
  const ClientModePill.pro({super.key, this.dark = true, required this.shopName, this.myName = ''})
      : workIcon = Icons.handyman_rounded,
        workSubKey = 'cm_pro_sub',
        workTitleKey = 'cm_pro_title',
        backKey = 'cm_back_pro';

  /// Livreur
  const ClientModePill.driver({super.key, this.dark = true, this.shopName = '', required this.myName})
      : workIcon = Icons.two_wheeler_rounded,
        workSubKey = 'cm_driver_sub',
        workTitleKey = 'cm_driver_title',
        backKey = 'cm_back_driver';
  @override
  Widget build(BuildContext context) => Material(
        color: dark ? Colors.white.withValues(alpha: 0.18) : AppColors.card,
        borderRadius: BorderRadius.circular(20),
        elevation: dark ? 0 : 1.5,
        shadowColor: Colors.black26,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () {
            tapFeedback();
            showAccountSwitch(context,
                shopName: shopName,
                myName: myName,
                workIcon: workIcon,
                workSubKey: workSubKey,
                workTitleKey: workTitleKey,
                backKey: backKey);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.swap_horiz_rounded, size: 18, color: dark ? Colors.white : _blue),
              const SizedBox(width: 6),
              Text(tr('cm_pill'),
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: dark ? Colors.white : AppColors.text)),
            ]),
          ),
        ),
      );
}

/// Bandeau orange en mode client : « Tu es en mode client · Ma boutique ».
class ClientModeBanner extends StatelessWidget {
  const ClientModeBanner({super.key});
  @override
  Widget build(BuildContext context) => Material(
        color: _orange,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 12, 6),
            child: Row(children: [
              Expanded(
                child: Text(tr('cm_banner'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5)),
              ),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () {
                    tapFeedback();
                    ClientMode.i.set(false);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.swap_horiz_rounded, size: 16, color: _orange),
                      const SizedBox(width: 5),
                      Text(tr(ClientMode.i.backKey),
                          style: const TextStyle(color: _orange, fontWeight: FontWeight.w900, fontSize: 13)),
                    ]),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}
