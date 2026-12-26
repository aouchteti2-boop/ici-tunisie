// LENA – client : panier, commande, adresses, mes commandes.
part of 'client.dart';

// ------------------------------------------------------------------ Panier
class CartTab extends StatelessWidget {
  final VoidCallback onShop;
  const CartTab({super.key, required this.onShop});
  @override
  Widget build(BuildContext context) {
    final cart = AppState.i.cart;
    final byStore = <String, List<CartLine>>{};
    for (final l in cart) {
      byStore.putIfAbsent(l.merchantId, () => []).add(l);
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('tab_cart'))),
      body: cart.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(t('cart_empty_sub'), title: t('cart_empty'), icon: Icons.shopping_bag_outlined, action: t('start_shopping'), onAction: onShop),
              ),
            )
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (byStore.length > 1)
                Box(color: cSoft, children: [
                  Text(tf('multi_sub', {'n': byStore.length})),
                  const SizedBox(height: 10),
                  MainButton(tf('multi_button', {'n': byStore.length}), color: cOrange, icon: Icons.shopping_cart_checkout_rounded, onPressed: () async {
                    if (!await ensureSignedIn(context, reason: t('login_to_finish')) || !context.mounted) return;
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const MultiCheckoutScreen()));
                  }),
                ]),
              for (final (i, e) in byStore.entries.indexed)
                Box(children: [
                  Row(children: [
                    const Icon(Icons.inventory_2_rounded, color: cBlue),
                    const SizedBox(width: 8),
                    Expanded(child: Text(byStore.length > 1 ? tf('parcel_n', {'n': i + 1}) : t('lena_seller_verified'),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                  ]),
                  const Divider(height: 20),
                  for (final l in e.value)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(children: [
                        NetImage(l.image, width: 58, height: 58),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                            if (l.variant != null) Text(l.variant!, style: const TextStyle(color: cMuted, fontSize: 12)),
                            Text(money(l.price * l.qty), style: const TextStyle(color: cBlue, fontWeight: FontWeight.w900)),
                          ]),
                        ),
                        IconButton(tooltip: t('tt_delete'), onPressed: () => AppState.i.setQty(l, l.qty - 1), icon: Icon(l.qty == 1 ? Icons.delete_outline : Icons.remove)),
                        Text('${l.qty}', style: const TextStyle(fontWeight: FontWeight.w900)),
                        IconButton(tooltip: t('tt_more'), onPressed: () => AppState.i.setQty(l, l.qty + 1), icon: const Icon(Icons.add)),
                      ]),
                    ),
                  Row(children: [
                    Text(t('subtotal'), style: const TextStyle(color: cMuted)),
                    const Spacer(),
                    Text(money(e.value.fold<double>(0, (a, l) => a + l.price * l.qty)), style: const TextStyle(fontWeight: FontWeight.w900)),
                  ]),
                  const SizedBox(height: 10),
                  MainButton(byStore.length > 1 ? tf('order_parcel', {'n': i + 1}) : t('checkout'),
                      color: cOrange,
                      icon: Icons.arrow_forward_rounded,
                      onPressed: () async {
                        if (!await ensureSignedIn(context, reason: t('login_to_finish')) || !context.mounted) return;
                        Navigator.push(context, MaterialPageRoute(builder: (_) => CheckoutScreen(merchantId: e.key)));
                      }),
                ]),
            ]),
    );
  }
}

// ------------------------------------------------------------------ Commande (paiement à la livraison)
class CheckoutScreen extends StatefulWidget {
  final String merchantId;
  const CheckoutScreen({super.key, required this.merchantId});
  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  String? _address;
  bool _accept = false, _busy = false;
  List<String> _changes = const [];
  Map<String, dynamic>? _promo;
  final Map<String, Future<dynamic>> _fees = {};
  final Map<String, Future<dynamic>> _cov = {};
  Future<dynamic> _covered(String? gov) => _cov.putIfAbsent('${gov ?? ''}', () => gov == null ? Future.value(true) : sb.rpc('mk_delivery_covered', params: {'p_gov': gov}));
  Future<dynamic> _fee(String? gov) => _fees.putIfAbsent('${gov ?? ''}', () => sb.rpc('mk_delivery_fee', params: {'p_merchant': widget.merchantId, 'p_governorate': gov}));
  final String _key = '${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}';

  List<CartLine> get _lines => AppState.i.cart.where((l) => l.merchantId == widget.merchantId).toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final changes = await AppState.i.checkCart();
      if (changes.isNotEmpty && mounted) setState(() => _changes = changes);
      if (!mounted) return;
      if (!await ensureSignedIn(context, reason: t('login_to_finish'))) {
        if (mounted) Navigator.pop(context);
        return;
      }
      if (mounted && !AppState.i.phoneOk) {
        Navigator.push(context, MaterialPageRoute(builder: (_) => const PhoneVerifyScreen()));
      }
    });
  }

  Future<void> _place() async {
    final st = AppState.i;
    if (!st.phoneOk) return toast(context, t('need_phone'), error: true);
    final addrs = asList(st.me['addresses']);
    final addr = _address ?? addrs.where((a) => a['is_default'] == true).firstOrNull?['id'] ?? addrs.firstOrNull?['id'];
    if (addr == null) return toast(context, t('need_address'), error: true);
    if (!_accept) return toast(context, t('need_accept'), error: true);
    setState(() => _busy = true);
    try {
      final r = asMap(await sb.rpc('mk_place_order', params: {
        'p_merchant': widget.merchantId,
        'p_items': [for (final l in _lines) {'product_id': l.productId, 'qty': l.qty, 'variant': l.variant}],
        'p_address_id': addr,
        'p_payment': 'cod',
        'p_client_key': _key,
        if (_promo != null) 'p_promo': _promo!['code'],
      }));
      st.clearMerchant(widget.merchantId);
      if (!mounted) return;
      await showPipo(context, pose: 'colis', title: t('pp_order_t'), text: t('pp_order_s'), button: t('pp_order_b'));
      if (!mounted) return;
      Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${r['id']}')));
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (_, __) {
          final st = AppState.i;
          final lines = _lines;
          final addrs = asList(st.me['addresses']);
          final sel = _address ?? '${addrs.where((a) => a['is_default'] == true).firstOrNull?['id'] ?? addrs.firstOrNull?['id'] ?? ''}';
          final sub = lines.fold<double>(0, (a, l) => a + l.price * l.qty);
          final selAddr = addrs.where((a) => '${a['id']}' == sel).firstOrNull;
          return Scaffold(
            appBar: AppBar(title: Text(t('checkout'))),
            body: !st.signedIn
                ? const Center(child: CircularProgressIndicator())
                : ListView(padding: const EdgeInsets.all(16), children: [
                    if (_changes.isNotEmpty)
                      Box(color: const Color(0xFFFFF3EC), children: [
                        Text(t('cart_updated'), style: const TextStyle(fontWeight: FontWeight.w900)),
                        for (final c in _changes) Text('• $c'),
                      ]),
                    // 1. Identité et téléphone vérifié
                    Box(children: [
                      Text(t('your_info'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(st.phoneOk ? Icons.verified_user_rounded : Icons.phone_android_rounded, color: st.phoneOk ? cGreen : cOrange),
                        title: Text('${st.account['full_name'] ?? '—'}'),
                        subtitle: Text(st.phoneVerified ? '${st.account['phone']} · ${t('phone_verified')}' : st.phoneOk ? '${st.account['phone']}' : t('phone_not_verified')),
                        trailing: st.phoneOk
                            ? null
                            : FilledButton(
                                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PhoneVerifyScreen())),
                                child: Text(t('verify_phone'))),
                      ),
                    ]),
                    // 2. Adresse
                    Box(children: [
                      Text(t('delivery_address'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      for (final a in addrs)
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          value: '${a['id']}',
                          groupValue: sel,
                          onChanged: (v) => setState(() => _address = v),
                          title: Text('${a['label'] ?? a['city'] ?? ''}'.trim().isEmpty ? '${a['governorate']}' : '${a['label'] ?? a['city']}'),
                          subtitle: Text('${a['address']}, ${a['city'] ?? ''} · ${a['governorate'] ?? ''}'),
                        ),
                      TextButton.icon(
                        onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressEditor())),
                        icon: const Icon(Icons.add_location_alt_outlined),
                        label: Text(t('add_address')),
                      ),
                    ]),
                    // 3. Récapitulatif
                    Box(children: [
                      for (final l in lines)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(children: [
                            Expanded(child: Text('${l.qty} × ${l.name}${l.variant != null ? ' (${l.variant})' : ''}')),
                            Text(money(l.price * l.qty)),
                          ]),
                        ),
                      const Divider(),
                      Row(children: [Text(t('subtotal')), const Spacer(), Text(money(sub))]),
                      FutureBuilder(
                        future: _fee(selAddr?['governorate'] as String?),
                        builder: (_, f) {
                          final disc = (_promo?['discount'] as num?) ?? 0;
                          final freeAbove = (asMap(st.settings['platform'])['free_delivery_above'] as num?) ?? 0;
                          final free = freeAbove > 0 && sub - disc >= freeAbove;
                          final fee = free ? 0 : (f.data as num?) ?? (asMap(st.settings['platform'])['default_delivery_fee'] as num?) ?? 7;
                          return Column(children: [
                            if (disc > 0) Row(children: [Text('${t('promo_code')} ${_promo!['code']}', style: const TextStyle(color: cGreen)), const Spacer(), Text('-${money(disc)}', style: const TextStyle(color: cGreen, fontWeight: FontWeight.w800))]),
                            Row(children: [Text(t('delivery_fee')), const Spacer(), Text(free ? t('free_delivery') : money(fee), style: TextStyle(color: free ? cGreen : null, fontWeight: free ? FontWeight.w900 : null))]),
                            if (!free && freeAbove > 0)
                              Padding(padding: const EdgeInsets.only(top: 2), child: Text(tf('free_delivery_hint', {'m': money(freeAbove - (sub - disc))}), style: const TextStyle(color: cOrange, fontSize: 12.5, fontWeight: FontWeight.w700))),
                            const SizedBox(height: 4),
                            Row(children: [
                              Text(t('total'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
                              const Spacer(),
                              Text(money(sub - disc + fee), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: cBlue)),
                            ]),
                          ]);
                        },
                      ),
                    ]),
                    FutureBuilder(
                      future: _covered(selAddr?['governorate'] as String?),
                      builder: (_, c) => c.data == false
                          ? Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(color: cOrange.withValues(alpha: .10), borderRadius: BorderRadius.circular(20), border: Border.all(color: cOrange.withValues(alpha: .35))),
                              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                const Icon(Icons.local_shipping_outlined, color: cOrange),
                                const SizedBox(width: 10),
                                Expanded(child: Text(tf('no_coverage_warn', {'gov': '${selAddr?['governorate'] ?? ''}'}), style: const TextStyle(fontWeight: FontWeight.w700, height: 1.3))),
                              ]),
                            )
                          : const SizedBox.shrink(),
                    ),
                    PromoField(merchantId: widget.merchantId, subtotal: sub, onChanged: (v) => setState(() => _promo = v)),
                    // 4. Paiement
                    Box(children: [
                      Text(t('payment'), style: const TextStyle(fontWeight: FontWeight.w900)),
                      RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'cod', groupValue: 'cod', onChanged: (_) {}, title: Text(t('cod'))),
                      RadioListTile<String>(contentPadding: EdgeInsets.zero, value: 'online', groupValue: 'cod', onChanged: null, title: Text(t('online_soon'))),
                    ]),
                    CheckboxListTile(
                      value: _accept,
                      onChanged: (v) => setState(() => _accept = v == true),
                      controlAffinity: ListTileControlAffinity.leading,
                      title: Text(t('accept_conditions')),
                    ),
                    const SizedBox(height: 8),
                    MainButton(t('place_order'), busy: _busy, color: cOrange, onPressed: lines.isEmpty ? null : _place),
                  ]),
          );
        },
      );
}

// ------------------------------------------------------------------ Adresses
class AddressEditor extends StatefulWidget {
  final Map<String, dynamic>? address;
  const AddressEditor({super.key, this.address});
  @override
  State<AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends State<AddressEditor> {
  final _form = GlobalKey<FormState>();
  late final _label = TextEditingController(text: '${widget.address?['label'] ?? ''}');
  late final _addr = TextEditingController(text: '${widget.address?['address'] ?? ''}');
  late final _city = TextEditingController(text: '${widget.address?['city'] ?? ''}');
  late final _instr = TextEditingController(text: '${widget.address?['instructions'] ?? ''}');
  late String? _gov = widget.address?['governorate'] as String?;
  late bool _def = widget.address?['is_default'] == true || asList(AppState.i.me['addresses']).isEmpty;
  bool _busy = false;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final ok = await run(context, () async {
      await sb.rpc('mk_save_address', params: {
        'p_id': widget.address?['id'], 'p_label': _label.text.trim(), 'p_address': _addr.text.trim(), 'p_city': _city.text.trim(),
        'p_governorate': _gov, 'p_instructions': _instr.text.trim(), 'p_default': _def,
      });
      await AppState.i.refresh();
    });
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('address'))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(16), children: [
            TextFormField(controller: _label, decoration: const InputDecoration(labelText: 'Maison / Travail…')),
            const SizedBox(height: 12),
            TextFormField(controller: _addr, decoration: InputDecoration(labelText: t('address')), validator: vReq, maxLines: 2),
            const SizedBox(height: 12),
            TextFormField(controller: _city, decoration: InputDecoration(labelText: t('city')), validator: vReq),
            const SizedBox(height: 12),
            GovernorateField(value: _gov, onChanged: (v) => setState(() => _gov = v)),
            const SizedBox(height: 12),
            TextFormField(controller: _instr, decoration: InputDecoration(labelText: t('instructions'))),
            SwitchListTile(value: _def, onChanged: (v) => setState(() => _def = v), title: const Text('★')),
            const SizedBox(height: 8),
            MainButton(t('save'), busy: _busy, onPressed: _save),
          ]),
        ),
      );
}

class AddressesScreen extends StatelessWidget {
  const AddressesScreen({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (_, __) {
          final addrs = asList(AppState.i.me['addresses']);
          return Scaffold(
            appBar: AppBar(title: Text(t('addresses'))),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AddressEditor())),
              icon: const Icon(Icons.add),
              label: Text(t('add_address')),
            ),
            body: addrs.isEmpty
                ? EmptyState(t('empty'), icon: Icons.location_off_outlined)
                : ListView(padding: const EdgeInsets.all(16), children: [
                    for (final a in addrs)
                      Box(padding: const EdgeInsets.all(6), children: [
                        ListTile(
                          leading: Icon(a['is_default'] == true ? Icons.star_rounded : Icons.place_outlined, color: cBlue),
                          title: Text('${a['address']}'),
                          subtitle: Text('${a['city'] ?? ''} · ${a['governorate'] ?? ''}'),
                          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddressEditor(address: a))),
                          trailing: IconButton(tooltip: t('tt_delete'), 
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => run(context, () async {
                              await sb.rpc('mk_delete_address', params: {'p_id': a['id']});
                              await AppState.i.refresh();
                            }),
                          ),
                        ),
                      ]),
                  ]),
          );
        },
      );
}

// ------------------------------------------------------------------ Mes commandes
class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key});
  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> with AutoReload {
  @override
  void onEvent(Map<String, dynamic> n) {
    if (n['kind'] == 'mk_order_status') setState(_load);
  }

  Future<List<Map<String, dynamic>>>? _f;
  String _filter = 'current';
  bool? _wasIn;

  void _load() => _f = AppState.i.signedIn ? sb.rpc('mk_my_orders').then(asList) : Future.value(const []);

  bool _match(String s) => switch (_filter) {
        'done' => s == 'delivered',
        'cancelled' => const ['rejected', 'cancelled', 'refused', 'failed'].contains(s),
        'returns' => const ['return_requested', 'returning', 'returned', 'disputed'].contains(s),
        _ => !const ['delivered', 'rejected', 'cancelled', 'refused', 'failed', 'return_requested', 'returning', 'returned', 'disputed'].contains(s),
      };

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: AppState.i, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    if (_wasIn != AppState.i.signedIn) {
      _wasIn = AppState.i.signedIn;
      _load();
    }
    return Scaffold(
      appBar: AppBar(title: Text(t('my_orders'))),
      body: !AppState.i.signedIn
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(t('orders_guest'), title: t('my_orders'), icon: Icons.receipt_long_outlined, action: t('sign_in'),
                    onAction: () => ensureSignedIn(context)),
              ),
            )
          : RefreshIndicator(
              onRefresh: () async => setState(_load),
              child: FutureBuilder(
                future: _f,
                builder: (_, s) {
                  final all = s.data ?? [];
                  final l = all.where((o) => _match('${o['status']}')).toList();
                  return ListView(padding: const EdgeInsets.all(16), children: [
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final f in const ['current', 'done', 'cancelled', 'returns'])
                        ChoiceChip(label: Text(t('f_$f')), selected: _filter == f, onSelected: (_) => setState(() => _filter = f)),
                    ]),
                    const SizedBox(height: 12),
                    if (s.connectionState != ConnectionState.done)
                      const Center(child: CircularProgressIndicator())
                    else if (l.isEmpty)
                      EmptyState(t('orders_empty_sub'), title: t('orders_empty'), icon: Icons.receipt_long_outlined)
                    else
                      for (final o in l)
                        Box(padding: const EdgeInsets.all(10), children: [
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: NetImage(o['image'] as String?, width: 54, height: 54),
                            title: Text('${o['first'] ?? ''}${(o['items'] as num? ?? 1) > 1 ? ' +${(o['items'] as num) - 1}' : ''}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${o['number']}'),
                              const SizedBox(height: 4),
                              StatusPill('${o['status']}'),
                            ]),
                            trailing: Text(money(o['total']), style: const TextStyle(fontWeight: FontWeight.w900, color: cBlue)),
                            onTap: () async {
                              await Navigator.push(context, MaterialPageRoute(builder: (_) => OrderScreen(id: '${o['id']}')));
                              setState(_load);
                            },
                          ),
                        ]),
                  ]);
                },
              ),
            ),
    );
  }
}
