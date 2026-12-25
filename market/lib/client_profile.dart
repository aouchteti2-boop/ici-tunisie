// LENA – client : profil, espaces et notifications.
part of 'client.dart';

// ------------------------------------------------------------------ Profil et espaces
class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppState.i, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final st = AppState.i;
    final me = st.me;
    final merchant = asMap(me['merchant']), company = asMap(me['company']), driver = asMap(me['driver']);
    void open(Widget w) => Navigator.push(context, MaterialPageRoute(builder: (_) => w));
    return Scaffold(
      appBar: AppBar(title: Text(t('tab_profile'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        if (!st.signedIn)
          Box(children: [
            Text(t('guest_hello'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
            const SizedBox(height: 4),
            Text(t('guest_sub'), style: const TextStyle(color: cMuted)),
            const SizedBox(height: 12),
            MainButton(t('sign_in'), icon: Icons.login_rounded, onPressed: () => ensureSignedIn(context)),
          ])
        else
          Box(children: [
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(backgroundColor: cSoft, child: Icon(Icons.person_rounded, color: cBlue)),
              title: Text('${st.account['full_name'] ?? accountLabel}', style: const TextStyle(fontWeight: FontWeight.w900)),
              subtitle: Text(st.phoneVerified ? '${st.account['phone']} · ${t('phone_verified')}' : t('phone_not_verified')),
              trailing: st.phoneVerified ? const Icon(Icons.verified_user_rounded, color: cGreen) : null,
            ),
            if (!st.phoneVerified)
              OutlinedButton.icon(onPressed: () => open(const PhoneVerifyScreen()), icon: const Icon(Icons.sms_outlined), label: Text(t('verify_phone'))),
          ]),
        if (!st.signedIn)
          Box(padding: const EdgeInsets.all(6), children: [
            ListTile(leading: const Icon(Icons.storefront_rounded, color: cOrange), title: Text(t('become_merchant')), trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  if (await ensureSignedIn(context) && context.mounted) open(const MerchantHome());
                }),
            ListTile(leading: const Icon(Icons.compare_arrows_rounded, color: cBlue), title: Text(t('compare_title')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const CompareScreen())),
            ListTile(leading: const Icon(Icons.favorite_border_rounded, color: cOrange), title: Text(t('favorites')), trailing: const Icon(Icons.chevron_right),
                onTap: () => open(const FavoritesScreen())),
          ]),
        if (st.signedIn) ...[
          SectionTitle(t('my_spaces')),
          Box(padding: const EdgeInsets.all(6), children: [
            _SpaceTile(Icons.storefront_rounded, merchant.isEmpty ? t('become_merchant') : t('space_merchant'),
                merchant.isEmpty ? null : '${merchant['name']} · ${t('st_${merchant['status']}')}', cOrange, () {
                  if (merchant.isEmpty) return open(const MerchantHome());
                  Navigator.of(context).popUntil((r) => r.isFirst);
                  RoleState.i.set('merchant');
                }),
            if (company.isNotEmpty)
              _SpaceTile(Icons.local_shipping_rounded, t('space_company'), '${company['name']}', cBlue, () { Navigator.of(context).popUntil((r) => r.isFirst); RoleState.i.set('company'); }),
            if (driver.isNotEmpty) _SpaceTile(Icons.two_wheeler_rounded, t('space_driver'), '${driver['company']}', cGreen, () { Navigator.of(context).popUntil((r) => r.isFirst); RoleState.i.set('driver'); }),
            if (me['admin'] == true || (me['staff'] as List? ?? const []).isNotEmpty) _SpaceTile(Icons.admin_panel_settings_rounded, t('space_admin'), null, cNavy, () { Navigator.of(context).popUntil((r) => r.isFirst); RoleState.i.set('admin'); }),
          ]),
          // L'essentiel d'abord (4 entrées), le reste rangé dans « Plus »
          Box(padding: const EdgeInsets.all(6), children: [
            ListTile(leading: const CircleAvatar(backgroundColor: Color(0x1416365F), child: Icon(Icons.shopping_bag_rounded, color: cBlue)), title: Text(t('ju_purchases'), style: const TextStyle(fontWeight: FontWeight.w800)),
                trailing: const Icon(Icons.chevron_right), onTap: () => open(const MyPurchasesScreen())),
            ListTile(leading: const CircleAvatar(backgroundColor: Color(0x14F2551D), child: Icon(Icons.favorite_rounded, color: cOrange)), title: Text(t('favorites'), style: const TextStyle(fontWeight: FontWeight.w800)),
                trailing: const Icon(Icons.chevron_right), onTap: () => open(const FavoritesScreen())),
            ListTile(leading: const CircleAvatar(backgroundColor: Color(0x1416A34A), child: Icon(Icons.place_rounded, color: cGreen)), title: Text(t('addresses'), style: const TextStyle(fontWeight: FontWeight.w800)),
                trailing: const Icon(Icons.chevron_right), onTap: () => open(const AddressesScreen())),
            ListTile(leading: const CircleAvatar(backgroundColor: Color(0x14F2551D), child: Icon(Icons.support_agent_rounded, color: cOrange)), title: Text(t('sp_title'), style: const TextStyle(fontWeight: FontWeight.w800)),
                trailing: const Icon(Icons.chevron_right), onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SupportChatScreen()))),
          ]),
          Box(padding: const EdgeInsets.symmetric(horizontal: 6), children: [
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: const Icon(Icons.more_horiz_rounded),
                title: Text(t('pc_more'), style: const TextStyle(fontWeight: FontWeight.w800)),
                children: [
                  ListTile(leading: const Icon(Icons.storefront_outlined), title: Text(t('followed_stores')), onTap: () => open(const FollowsScreen())),
                  ListTile(leading: const Icon(Icons.notifications_none_rounded), title: Text(t('notifications')), onTap: () => open(const NotificationsScreen())),
                  ListTile(leading: const Icon(Icons.manage_search_rounded), title: Text(t('req_mine')), onTap: () => open(const MyRequestsScreen())),
                  ListTile(leading: const Icon(Icons.compare_arrows_rounded), title: Text(t('compare_title')), onTap: () => open(const CompareScreen())),
                  ListTile(leading: const Icon(Icons.card_giftcard_rounded), title: Text(t('rf_title')), onTap: () => open(const ReferralScreen())),
                  ListTile(leading: const Icon(Icons.verified_user_outlined), title: Text(t('reliability')), onTap: () => open(const ReliabilityScreen())),
                  ListTile(leading: const Icon(Icons.privacy_tip_outlined), title: Text(t('pv_title')),
                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PrivacyScreen()))),
                ],
              ),
            ),
          ]),
        ],
        Box(padding: const EdgeInsets.all(6), children: [
          ListTile(leading: const Icon(Icons.policy_outlined, color: cNavy), title: Text(t('lp_title')), subtitle: Text(t('lp_sub')),
              trailing: const Icon(Icons.chevron_right), onTap: () => LegalPagesScreen.open(context)),
        ]),
        Box(padding: const EdgeInsets.all(6), children: [
          if (st.signedIn) const PushTile(),
          SwitchListTile(
            secondary: Icon(st.dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: cOrange),
            title: Text(t('dark_mode')),
            value: st.dark,
            onChanged: (v) => st.setDark(v),
          ),
        ]),
        Box(padding: const EdgeInsets.all(12), children: [
          Text(t('language'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'fr', label: Text('Français')), ButtonSegment(value: 'ar', label: Text('العربية')), ButtonSegment(value: 'en', label: Text('English'))],
            selected: {I18n.lang},
            onSelectionChanged: (s) => st.setLang(s.first),
          ),
        ]),
        if (st.signedIn)
          TextButton.icon(
            onPressed: () => signOut(context),
            icon: const Icon(Icons.logout_rounded, color: cRed),
            label: Text(t('sign_out'), style: const TextStyle(color: cRed)),
          ),
        const SizedBox(height: 16),
        Center(child: Text('LENA · ${t('preview_badge')} · v${const String.fromEnvironment('BUILD', defaultValue: 'dev').substring(0, 7)}', style: const TextStyle(color: cMuted, fontSize: 12))),
      ]),
    );
  }
}

class _SpaceTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? sub;
  final Color color;
  final VoidCallback onTap;
  const _SpaceTile(this.icon, this.title, this.sub, this.color, this.onTap);
  @override
  Widget build(BuildContext context) => ListTile(
        leading: CircleAvatar(backgroundColor: color.withValues(alpha: .12), child: Icon(icon, color: color)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: sub == null ? null : Text(sub!),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );
}

// ------------------------------------------------------------------ Notifications (uniquement celles de la nouvelle app)
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> with AutoReload {
  late Future<List<Map<String, dynamic>>> _f = _load();
  Future<List<Map<String, dynamic>>> _load() async {
    if (!AppState.i.signedIn) return const [];
    final r = asList(await sb
        .from('notifications')
        .select('id, kind, data, created_at, is_read')
        .eq('user_id', sb.auth.currentUser!.id)
        .like('kind', 'mk_%')
        .order('created_at', ascending: false)
        .limit(60));
    AppState.i.markRead();
    return r;
  }

  @override
  void onEvent(Map<String, dynamic> n) => setState(() => _f = _load());

  String _text(Map<String, dynamic> n) {
    final d = asMap(n['data']);
    final kind = '${n['kind']}';
    final vars = <String, Object?>{...d};
    if (d['status'] != null) {
      final s = '${d['status']}';
      vars['status'] = switch (kind) {
        'mk_order_status' => t('s_$s'),
        'mk_appeal_decided' => t('r_$s'),
        'mk_dispute_decided' => t('d_$s'),
        'mk_subscription_decided' => t('req_$s'),
        'mk_upgrade_decided' => t('up_st_$s'),
        _ => t('st_$s'),
      };
    }
    final text = tf('n_$kind', vars);
    final note = reasonText(d['note'] ?? d['reason'] ?? '');
    return note.isEmpty ? text : '$text — $note';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('notifications'))),
        body: !AppState.i.signedIn
            ? EmptyState(t('login_to_order'))
            : FutureBuilder(
                future: _f,
                builder: (_, s) {
                  if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                  if (s.hasError) return EmptyState(t('error'));
                  final l = s.data ?? [];
                  if (l.isEmpty) return EmptyState(t('empty'), icon: Icons.notifications_off_outlined);
                  return ListView(padding: const EdgeInsets.all(16), children: [
                    for (final n in l)
                      Box(padding: const EdgeInsets.all(6), color: n['is_read'] == false ? const Color(0xFFFFF6F1) : null, children: [
                        ListTile(
                          leading: CircleAvatar(backgroundColor: n['is_read'] == false ? cOrange : cSoft,
                              child: Icon(Icons.notifications_rounded, color: n['is_read'] == false ? Colors.white : cBlue)),
                          title: Text(_text(n), style: const TextStyle(fontWeight: FontWeight.w700)),
                          subtitle: Text(when(n['created_at'])),
                          onTap: asMap(n['data'])['order_id'] == null
                              ? null
                              : () => Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${asMap(n['data'])['order_id']}'))),
                        ),
                      ]),
                  ]);
                },
              ),
      );
}

class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('favorites'))),
        body: ListenableBuilder(
          listenable: Saved.i,
          builder: (_, __) => Saved.i.favorites.isEmpty
              ? EmptyState(t('fav_empty'), icon: Icons.favorite_border_rounded)
              : ListView(padding: const EdgeInsets.all(16), children: [ProductGrid(Saved.i.favorites.values.toList())]),
        ),
      );
}

/// Bouton « + » des cartes produit : ajoute directement, ou ouvre la fiche s'il faut choisir une taille / couleur.
Future<void> quickAdd(BuildContext context, Map<String, dynamic> card) async {
  try {
    final p = asMap(await sb.rpc('mk_product', params: {'p_id': card['id']}));
    if (!context.mounted || p.isEmpty) return;
    if (asList(p['variants']).isNotEmpty) {
      toast(context, t('pick_variant'));
      Navigator.push(context, MaterialPageRoute(builder: (_) => ProductScreen(id: '${p['id']}')));
      return;
    }
    final m = asMap(p['merchant']);
    final fl = p['flash'] == null ? null : asMap(p['flash'])['price'] as num?;
    final price = ((fl != null && fl < (p['price'] as num)) ? fl : p['price'] as num).toDouble();
    AppState.i.addToCart(CartLine(productId: '${p['id']}', merchantId: '${m['id']}', merchant: '${m['name']}', name: '${p['name']}',
        price: price, image: (p['images'] as List?)?.firstOrNull as String?));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text('${p['name']} · ${t('added')}'),
        duration: const Duration(seconds: 2),
      ));
  } catch (e) {
    if (context.mounted) toast(context, errText(e), error: true);
  }
}

/// Écran de départ : l'espace du rôle choisi (client par défaut pour les visiteurs)
class RoleRoot extends StatelessWidget {
  const RoleRoot({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([AppState.i, RoleState.i]),
        builder: (_, __) => switch (RoleState.i.current) {
          'merchant' => const MerchantHome(),
          'company' => const CompanyHome(),
          'driver' => const DriverHome(),
          'admin' => const AdminHome(),
          _ => const ClientShell(),
        },
      );
}
