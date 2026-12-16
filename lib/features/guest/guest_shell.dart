import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/glass.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/notifier.dart';
import '../../core/push.dart';
import '../auth/auth_screens.dart';
import '../bookings/booking_screens.dart' show RequestsHub;
import '../calls/callkit.dart';
import '../chat/notifications_screen.dart' show notificationText, notificationIcon, openNotification, NotificationsScreen;
import '../../core/lena_route.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../catalog/categories_screens.dart';
import '../geo/geo_picker.dart' show askZoneOnce;
import '../home/client_home.dart';
import '../map/map_screen.dart';
import '../search/search_repo.dart';
import 'visitor.dart';

/// Lena sans compte : Accueil, Carte, Commandes, Profil (comme un client, sans se connecter)
class GuestShell extends StatefulWidget {
  const GuestShell({super.key});
  @override
  State<GuestShell> createState() => _GuestShellState();
}

class _GuestShellState extends State<GuestShell> {
  int _tab = 0;
  StreamSubscription<AuthState>? _sub;
  bool _servicesOn = false;

  /// Invité avec commandes : notifications (son, push) comme un client
  void _startServices() {
    if (_servicesOn || !isGuestSession) return;
    _servicesOn = true;
    InAppNotifier.i
      ..textOf = notificationText
      ..iconOf = notificationIcon
      ..onOpen = openNotification
      ..onOpenAll = ((ctx) {
        Navigator.push(ctx, LenaRoute(builder: (_) => const NotificationsScreen()));
      })
      ..start();
    PushService.i.start();
    CallKit.init();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _startServices();
    _sub = supabase.auth.onAuthStateChange.listen((_) {
      if (!mounted) return;
      _startServices();
      setState(() {});
    });
    // Le visiteur choisit sa zone une fois ; elle reste sur ce téléphone
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) askZoneOnce(context);
    });
  }

  void _openCategories() => Navigator.push(
      context,
      LenaRoute(
          builder: (_) => Scaffold(appBar: GlassAppBar(title: Text(tr('categories'))), body: const CategoriesTab())));

  @override
  Widget build(BuildContext context) {
    final pages = <Widget>[
      ClientHome(firstName: '', onOpenAll: _openCategories, onOpenProfile: () => setState(() => _tab = 3)),
      ExploreView(initial: SearchFilters.withLocation()),
      // Invité qui a commandé : ses commandes sur ce téléphone ; sinon « connecte-toi »
      isGuestSession ? const RequestsHub(pro: false) : const SafeArea(child: AccountNeededPage(reasonKey: 'acc_why_orders')),
      const _GuestProfile(),
    ];
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab])),
      bottomNavigationBar: GlassNavBar(
        child: NavigationBar(
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          selectedIndex: _tab,
          onDestinationSelected: (i) {
            tapFeedback();
            setState(() => _tab = i);
          },
          destinations: [
            NavigationDestination(
                icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home_rounded), label: tr('home')),
            NavigationDestination(
                icon: const Icon(Icons.map_outlined), selectedIcon: const Icon(Icons.map_rounded), label: tr('map_tab')),
            NavigationDestination(
                icon: const Icon(Icons.shopping_bag_outlined),
                selectedIcon: const Icon(Icons.shopping_bag_rounded),
                label: tr('orders_tab')),
            NavigationDestination(
                icon: const Icon(Icons.account_circle_outlined),
                selectedIcon: const Icon(Icons.account_circle_rounded),
                label: tr('profile')),
          ],
        ),
      ),
    );
  }
}

/// Profil du visiteur : « Se connecter » discret, langue, et à quoi sert un compte
class _GuestProfile extends StatelessWidget {
  const _GuestProfile();
  @override
  Widget build(BuildContext context) => SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 30), children: [
          Text(tr('guest_hello'), style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.text)),
          const SizedBox(height: 6),
          Text(tr('guest_sub'), style: TextStyle(fontSize: 15, color: AppColors.textSecondary)),
          const SizedBox(height: 18),
          if (isGuestSession) ...[
            // Invité : garder ses commandes en créant un compte, ou les rattacher à un compte existant
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(tr('guest_keep_title'), style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: AppColors.text)),
                  const SizedBox(height: 4),
                  Text(tr('guest_keep_sub'), style: TextStyle(color: AppColors.textSecondary)),
                  const SizedBox(height: 14),
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => const RegisterScreen())),
                    child: Text(tr('guest_create_keep')),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => const LoginScreen())),
                    child: Text(tr('guest_have_account')),
                  ),
                ]),
              ),
            ),
          ] else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AccountNeeded(reasonKey: 'acc_why_profile'),
              ),
            ),
          const SizedBox(height: 14),
          Card(
            child: ListTile(
              leading: const Icon(Icons.language_rounded),
              title: Text(tr('language')),
              trailing: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'fr', label: Text('FR')),
                  ButtonSegment(value: 'ar', label: Text('ع')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {L10n.i.locale.languageCode},
                onSelectionChanged: (s) => L10n.i.set(s.first),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.place_rounded),
              title: Text(tr('guest_zone')),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => askZoneOnce(context, force: true),
            ),
          ),
          if (isGuestSession)
            Card(
              child: ListTile(
                leading: const Icon(Icons.logout_rounded, color: Color(0xFFDC2626)),
                title: Text(tr('guest_leave_btn'), style: const TextStyle(color: Color(0xFFDC2626))),
                onTap: () => guestSignOut(context),
              ),
            ),
        ]),
      );
}
