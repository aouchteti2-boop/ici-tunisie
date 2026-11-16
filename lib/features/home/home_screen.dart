import 'package:flutter/material.dart';
import '../../core/brand.dart';
import '../../core/config.dart';
import '../../core/category_visual.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/notifier.dart';
import '../../core/names.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import '../addresses/addresses_screens.dart';
import '../catalog/catalog_repo.dart';
import '../catalog/categories_screens.dart';
import '../geo/geo_picker.dart';
import '../geo/geo_repo.dart';
import '../pro/pro_activity.dart';
import '../bookings/booking_screens.dart';
import '../chat/chat_screens.dart';
import '../chat/notifications_screen.dart';
import '../search/favorites_controller.dart';
import '../subscription/payments_screens.dart';
import '../search/search_screens.dart';
import '../pro/pro_screens.dart';

/// Navigation adaptée au rôle : le client voit Accueil / Catégories / Profil, le professionnel Accueil / Profil.
/// Le rôle vient du serveur (table profiles).
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Map<String, dynamic>? _profile;
  bool _failed = false;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
    // Son + bannière quand une notification arrive (application ouverte)
    InAppNotifier.i
      ..textOf = notificationText
      ..iconOf = notificationIcon
      ..onOpen = openNotification
      ..start();
  }

  @override
  void dispose() {
    InAppNotifier.i.stop();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final uid = supabase.auth.currentUser!.id;
      final data = await supabase.from('profiles').select().eq('id', uid).single();
      if (data['role'] != 'professional') FavoritesController.i.ensureLoaded().catchError((_) {});
      if (mounted) setState(() => _profile = data);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return Scaffold(
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(tr('error_generic')),
            const SizedBox(height: 12),
            FilledButton(onPressed: _load, child: Text(tr('retry'))),
            TextButton(onPressed: () => supabase.auth.signOut(), child: Text(tr('logout'))),
          ]),
        ),
      );
    }
    final p = _profile;
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final isPro = p['role'] == 'professional';
    final pages = <Widget>[
      _HomeTab(profile: p, isPro: isPro, onOpenCategories: () => setState(() => _tab = 1)),
      if (!isPro) ...[const CategoriesTab(), const RequestsHub(pro: false), const FavoritesTab()] else ...[const RequestsHub(pro: true), const ActivityTab()],
      _ProfileTab(profile: p, onSaved: _load),
    ];
    final destinations = <NavigationDestination>[
      NavigationDestination(icon: const Icon(Icons.home_outlined), label: tr('home')),
      if (!isPro) ...[
        NavigationDestination(icon: const Icon(Icons.grid_view_outlined), label: tr('categories')),
        NavigationDestination(icon: const Icon(Icons.request_quote_outlined), label: tr('requests_tab')),
        NavigationDestination(icon: const Icon(Icons.favorite_border), label: tr('favorites')),
      ] else ...[
        NavigationDestination(icon: const Icon(Icons.inbox_outlined), label: tr('requests_tab')),
        NavigationDestination(icon: const Icon(Icons.work_outline), label: tr('activity')),
      ],
      NavigationDestination(icon: const Icon(Icons.person_outline), label: tr('profile')),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const LogoMark(),
        actions: [
          IconButton(
            tooltip: tr('messages'),
            icon: const Icon(Icons.chat_bubble_outline),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ConversationsScreen())),
          ),
          const NotificationsBell(),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 260),
        switchInCurve: Curves.easeOutCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: SlideTransition(position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(a), child: child),
        ),
        child: KeyedSubtree(key: ValueKey(_tab), child: pages[_tab]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          tapFeedback();
          setState(() => _tab = i);
        },
        destinations: destinations,
      ),
    );
  }
}

// C10 — Accueil
class _HomeTab extends StatelessWidget {
  final Map<String, dynamic> profile;
  final bool isPro;
  final VoidCallback onOpenCategories;
  const _HomeTab({required this.profile, required this.isPro, required this.onOpenCategories});

  @override
  Widget build(BuildContext context) {
    final greeting = Row(children: [
      Expanded(
        child: Text('${tr('hello')} ${profile['first_name'] ?? ''}',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
      ),
      StatusBadge(label: isPro ? tr('role_pro') : tr('role_client'), color: isPro ? AppColors.primary : AppColors.green),
    ]);
    if (isPro) return ProHomeTab(greeting: greeting);
    return ListView(padding: const EdgeInsets.all(20), children: [
      greeting,
      const SizedBox(height: 12),
      const LocationChip(),
      const SizedBox(height: 12),
      TextField(
        readOnly: true,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())),
        decoration: InputDecoration(
          prefixIcon: const Icon(Icons.search),
          hintText: tr('search_category'),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 16),
      FadeSlideIn(child: _PromoBanner(onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SearchScreen())))),
      const SizedBox(height: 22),
      Row(children: [
        Expanded(child: Text(tr('categories'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800))),
        TextButton(onPressed: onOpenCategories, child: Text('${tr('see_all')} ›')),
      ]),
      const SizedBox(height: 4),
      FutureBuilder<List<DbRow>>(
        future: CatalogRepo.categories(),
        builder: (_, snap) {
          if (snap.hasError) return Text(tr('error_generic'), style: const TextStyle(color: AppColors.error));
          final cats = snap.data;
          if (cats == null) return const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()));
          return LayoutBuilder(builder: (context, box) {
            final tile = (box.maxWidth - 24) / 3;
            return GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 14,
              crossAxisSpacing: 12,
              childAspectRatio: tile / (tile + 40),
              children: [
                for (final (k, c) in cats.take(9).indexed)
                  FadeSlideIn(
                    delayMs: k * 45,
                    child: Pressable(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () {
                          tapFeedback();
                          Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryDetailScreen(category: c)));
                        },
                        child: Column(children: [
                          CategoryVisual(category: c, size: tile, radius: 16),
                          const SizedBox(height: 6),
                          Text(nameOf(c), maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.15)),
                        ]),
                      ),
                    ),
                  ),
              ],
            );
          });
        },
      ),
      const SizedBox(height: 8),
    ]);
  }
}

// C08 — Profil (nom, téléphone, adresses, langue, déconnexion)
class _ProfileTab extends StatefulWidget {
  final Map<String, dynamic> profile;
  final VoidCallback onSaved;
  const _ProfileTab({required this.profile, required this.onSaved});
  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  final _form = GlobalKey<FormState>();
  late final _first = TextEditingController(text: widget.profile['first_name'] ?? '');
  late final _last = TextEditingController(text: widget.profile['last_name'] ?? '');
  late final _phone = TextEditingController(text: widget.profile['phone'] ?? '');
  bool _loading = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await supabase.from('profiles').update({
        'first_name': _first.text.trim(),
        'last_name': _last.text.trim(),
        'phone': normalizeTnPhone(_phone.text),
        'language': L10n.i.locale.languageCode,
      }).eq('id', supabase.auth.currentUser!.id);
      widget.onSaved();
      if (mounted) showMsg(context, tr('saved'));
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(24), children: [
        _ProfileHeader(profile: widget.profile),
        const SizedBox(height: 20),
        Form(
          key: _form,
          child: Column(children: [
            AppField(controller: _first, label: tr('first_name'), validator: vRequired),
            AppField(controller: _last, label: tr('last_name'), validator: vRequired),
            AppField(controller: _phone, label: tr('phone'), validator: vPhone, keyboard: TextInputType.phone),
          ]),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.location_on_outlined, color: AppColors.primary),
          title: Text(tr('my_addresses')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressesScreen())),
        ),
        if (widget.profile['role'] != 'professional')
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.payments_outlined, color: AppColors.primary),
            title: Text(tr('my_payments')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PaymentsScreen(asPro: false))),
          ),
        const Divider(),
        Align(alignment: AlignmentDirectional.centerStart, child: Text(tr('language'))),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'fr', label: Text('Français')), ButtonSegment(value: 'ar', label: Text('العربية'))],
          selected: {L10n.i.locale.languageCode},
          onSelectionChanged: (s) => L10n.i.set(s.first),
        ),
        const SizedBox(height: 20),
        AppButton(label: tr('save'), loading: _loading, onPressed: _save),
        const SizedBox(height: 12),
        AppButton(label: tr('logout'), secondary: true, onPressed: () => supabase.auth.signOut()),
      ]);
}

/// Bannière rouge de l'accueil (style ICI) : message + flèche.
class _PromoBanner extends StatelessWidget {
  final VoidCallback onTap;
  const _PromoBanner({required this.onTap});
  @override
  Widget build(BuildContext context) => Pressable(
        child: GestureDetector(
          onTap: () {
            tapFeedback();
            onTap();
          },
          child: Container(
            height: 150,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              gradient: const LinearGradient(colors: [AppColors.primary, AppColors.dark], begin: Alignment.topLeft, end: Alignment.bottomRight),
              boxShadow: const [BoxShadow(color: Color(0x40E3141B), blurRadius: 18, offset: Offset(0, 8))],
            ),
            child: Stack(children: [
              PositionedDirectional(
                end: -10,
                top: -6,
                child: Opacity(opacity: 0.18, child: IciMark(size: 150, color: Colors.white)),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr('promo_title'), style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w900, height: 1.15)),
                  const SizedBox(height: 6),
                  Text(tr('promo_sub'), style: const TextStyle(color: Colors.white70, fontSize: 14)),
                  const Spacer(),
                  Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                    child: const Icon(Icons.arrow_forward_rounded, color: AppColors.primary),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _ProfileHeader extends StatelessWidget {
  final Map<String, dynamic> profile;
  const _ProfileHeader({required this.profile});
  @override
  Widget build(BuildContext context) {
    final name = '${profile['first_name'] ?? ''} ${profile['last_name'] ?? ''}'.trim();
    final initials = name.isEmpty ? '?' : name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first.toUpperCase()).join();
    final isPro = profile['role'] == 'professional';
    return FadeSlideIn(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          gradient: const LinearGradient(colors: [AppColors.primary, AppColors.dark], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            child: CircleAvatar(
              radius: 30,
              backgroundColor: AppColors.soft,
              child: Text(initials, style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900, fontSize: 20)),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name.isEmpty ? tr('profile') : name, style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(isPro ? tr('role_pro') : tr('role_client'), style: const TextStyle(color: Colors.white70)),
            ]),
          ),
          const IciMark(size: 34, color: Colors.white),
        ]),
      ),
    );
  }
}
