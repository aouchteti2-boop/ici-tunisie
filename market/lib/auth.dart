// Connexion / création de compte, et vérification du téléphone par SMS (code à 6 chiffres)
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'client.dart' show ProfileTab;
import 'legal.dart' show LegalLinks;
import 'core.dart';
import 'ops.dart';
import 'i18n.dart';
import 'batch.dart';

/// Ouvre la connexion si besoin. Renvoie true quand l'utilisateur est connecté.
Future<bool> ensureSignedIn(BuildContext context, {String? reason}) async {
  if (AppState.i.signedIn) return true;
  final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => AuthScreen(reason: reason)));
  return ok == true && AppState.i.signedIn;
}

class AuthScreen extends StatefulWidget {
  /// Pourquoi on demande la connexion (ex. « pour finaliser votre commande »)
  final String? reason;
  const AuthScreen({super.key, this.reason});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _signUp = false, _busy = false, _closed = false;
  StreamSubscription<AuthState>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = sb.auth.onAuthStateChange.listen((s) async {
      if (s.session != null && !_closed && mounted) {
        _closed = true;
        await AppState.i.refresh();
        if (mounted) Navigator.pop(context, true);
      }
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
  final _email = TextEditingController(), _pass = TextEditingController(), _name = TextEditingController();
  final _form = GlobalKey<FormState>();

  Future<void> _go() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      if (_signUp) {
        final r = await sb.auth.signUp(email: _email.text.trim(), password: _pass.text, data: {'first_name': _name.text.trim(), 'language': I18n.lang});
        if (r.session == null) {
          if (mounted) toast(context, t('check_email'));
          setState(() => _signUp = false);
          return;
        }
      } else {
        final id = _email.text.trim();
        if (id.contains('@')) {
          await sb.auth.signInWithPassword(email: id, password: _pass.text);
        } else {
          try {
            final r = await sb.functions.invoke('mk-phone-login', body: {'phone': id, 'password': _pass.text});
            await sb.auth.setSession('${asMap(r.data)['refresh_token']}');
          } on FunctionException catch (e) {
            throw AuthException(serverMsg('${asMap(e.details)['error'] ?? t('error')}'));
          }
        }
      }
      await AppState.i.refresh();
      if (mounted && !_closed) {
        _closed = true;
        Navigator.pop(context, true);
      }
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  bool _showPass = false;

  Widget _form_(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // Onglets Se connecter / Créer un compte
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              for (final up in [false, true])
                Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _signUp = up),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      decoration: BoxDecoration(
                        color: _signUp == up ? Theme.of(context).colorScheme.surface : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: _signUp == up ? const [BoxShadow(color: Color(0x140B1F3A), blurRadius: 8, offset: Offset(0, 2))] : null,
                      ),
                      child: Text(up ? t('sign_up') : t('sign_in'), textAlign: TextAlign.center,
                          style: TextStyle(fontWeight: FontWeight.w900, color: _signUp == up ? cBlue : cMuted)),
                    ),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 22),
          const SocialButtons(),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            child: _signUp
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      controller: _name,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(labelText: t('name'), prefixIcon: const Icon(Icons.person_outline_rounded)),
                      validator: vReq,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email, AutofillHints.telephoneNumber],
            decoration: InputDecoration(
                labelText: _signUp ? t('email') : t('login_id'),
                helperText: _signUp ? null : t('login_phone_hint'),
                prefixIcon: const Icon(Icons.alternate_email_rounded)),
            validator: (v) {
              final x = (v ?? '').trim();
              if (x.contains('@')) return null;
              if (_signUp) return t('email');
              final d = x.replaceAll(RegExp(r'\D'), '');
              return RegExp(r'^[2-9]\d{7}$').hasMatch(d.length >= 8 ? d.substring(d.length - 8) : d) ? null : t('login_id_bad');
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _pass,
            obscureText: !_showPass,
            autofillHints: [_signUp ? AutofillHints.newPassword : AutofillHints.password],
            onFieldSubmitted: (_) => _go(),
            decoration: InputDecoration(
              labelText: t('password'),
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(tooltip: t('tt_show_pw'), 
                onPressed: () => setState(() => _showPass = !_showPass),
                icon: Icon(_showPass ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              ),
            ),
            validator: (v) => (v ?? '').length >= 6 ? null : t('pass_min'),
          ),
          if (!_signUp)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () async {
                  final e = _email.text.trim().contains('@') ? _email.text.trim() : await askText(context, t('forgot'), label: t('email'));
                  if (e == null || !e.contains('@') || !context.mounted) return;
                  await run(context, () => sb.auth.resetPasswordForEmail(e), done: t('reset_sent'));
                },
                child: Text(t('forgot'), style: const TextStyle(color: cMuted, fontWeight: FontWeight.w700)),
              ),
            )
          else
            const SizedBox(height: 16),
          MainButton(_signUp ? t('sign_up') : t('sign_in'), busy: _busy, onPressed: _go,
              icon: _signUp ? Icons.person_add_alt_1_rounded : Icons.arrow_forward_rounded, color: _signUp ? cOrange : cBlue),
          const SizedBox(height: 14),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const Icon(Icons.lock_rounded, size: 14, color: cMuted),
            const SizedBox(width: 6),
            Flexible(child: Text(t('same_login_note'), style: const TextStyle(color: cMuted, fontSize: 12))),
          ]),
          const SizedBox(height: 6),
          Text(t('lp_accept_login'), textAlign: TextAlign.center, style: const TextStyle(color: cMuted, fontSize: 11.5)),
          const LegalLinks(),
        ]),
      );

  /// Bandeau de marque (haut sur téléphone, à gauche sur grand écran)
  Widget _brand(BuildContext context, {required bool wide}) => Container(
        width: double.infinity,
        clipBehavior: Clip.hardEdge,
        padding: EdgeInsets.fromLTRB(28, wide ? 48 : MediaQuery.paddingOf(context).top + 18, 28, wide ? 48 : 56),
        decoration: const BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF1B3F72), cNavy, Color(0xFF07152A)]),
        ),
        child: Stack(clipBehavior: Clip.none, children: [
          // cercles décoratifs
          PositionedDirectional(end: -70, top: wide ? -20 : -40, child: const _Bubble(170, Color(0x14FFFFFF))),
          PositionedDirectional(end: 40, top: wide ? 120 : 70, child: const _Bubble(46, Color(0x40F2551D))),
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: wide ? MainAxisAlignment.center : MainAxisAlignment.start, children: [
            if (!wide)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: IconButton(tooltip: t('tt_close'), 
                  style: IconButton.styleFrom(backgroundColor: const Color(0x26FFFFFF)),
                  onPressed: () => Navigator.maybePop(context),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                ),
              ),
            SizedBox(height: wide ? 0 : 14),
            Row(children: [
              Container(
                width: 52, height: 52, alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16),
                    boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 16, offset: Offset(0, 6))]),
                child: const Text('L', style: TextStyle(color: cBlue, fontWeight: FontWeight.w900, fontSize: 28)),
              ),
              const SizedBox(width: 12),
              const Text('LENA', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 26, letterSpacing: 2)),
            ]),
            const SizedBox(height: 20),
            Text(_signUp ? t('join_title') : t('welcome_back'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 28, height: 1.15)),
            const SizedBox(height: 8),
            Text(t('login_pitch'), style: const TextStyle(color: Color(0xFFC9D7EC), fontSize: 15)),
            if (widget.reason != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  const Icon(Icons.shopping_bag_rounded, color: Colors.white, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(widget.reason!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
                ]),
              ),
            ],
            if (wide) ...[
              const SizedBox(height: 28),
              for (final k in const ['pitch_1', 'pitch_2', 'pitch_3'])
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(children: [
                    const CircleAvatar(radius: 13, backgroundColor: cOrange, child: Icon(Icons.check_rounded, size: 16, color: Colors.white)),
                    const SizedBox(width: 10),
                    Expanded(child: Text(t(k), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700))),
                  ]),
                ),
            ],
          ]),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 860;
    if (wide) {
      return Scaffold(
        body: Row(children: [
          Expanded(child: _brand(context, wide: true)),
          Expanded(
            child: Stack(children: [
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(40),
                  child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: _form_(context)),
                ),
              ),
              PositionedDirectional(top: 16, end: 16, child: IconButton(tooltip: t('tt_close'), onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close_rounded))),
            ]),
          ),
        ]),
      );
    }
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(children: [
          _brand(context, wide: false),
          Transform.translate(
            offset: const Offset(0, -28),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 14),
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(26),
                boxShadow: const [BoxShadow(color: Color(0x1F0B1F3A), blurRadius: 24, offset: Offset(0, 10))],
              ),
              child: _form_(context),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final double size;
  final Color color;
  const _Bubble(this.size, this.color);
  @override
  Widget build(BuildContext context) => Container(width: size, height: size, decoration: BoxDecoration(color: color, shape: BoxShape.circle));
}

class _Logo extends StatelessWidget {
  final double size;
  const _Logo({this.size = 40});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: cBlue, borderRadius: BorderRadius.circular(size * .28)),
        alignment: Alignment.center,
        child: Text('L', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: size * .5)),
      );
}

/// Nom + téléphone, puis code reçu par SMS. Renvoie true quand le numéro est vérifié.
class PhoneVerifyScreen extends StatefulWidget {
  const PhoneVerifyScreen({super.key});
  @override
  State<PhoneVerifyScreen> createState() => _PhoneVerifyScreenState();
}

class _PhoneVerifyScreenState extends State<PhoneVerifyScreen> {
  final _name = TextEditingController(), _phone = TextEditingController(), _code = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _sent = false, _busy = false;
  String? _to;

  @override
  void initState() {
    super.initState();
    final a = AppState.i.account;
    _name.text = '${a['full_name'] ?? sb.auth.currentUser?.userMetadata?['first_name'] ?? ''}';
    _phone.text = '${a['phone'] ?? ''}'.replaceFirst('+216', '');
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await sb.rpc('mk_save_profile', params: {'p_name': _name.text.trim(), 'p_phone': '+216${_phone.text.replaceAll(RegExp(r'\D'), '').substring(_phone.text.replaceAll(RegExp(r'\D'), '').length - 8)}', 'p_language': I18n.lang});
      // Vérification par code coupée pour le moment : le numéro est enregistré, sans SMS
      if (!AppState.i.needPhoneCode) {
        await AppState.i.refresh();
        if (mounted) Navigator.pop(context, true);
        return;
      }
      final r = await sb.functions.invoke('mk-send-code', body: {'phone': _phone.text, 'lang': I18n.lang});
      final d = asMap(r.data);
      if (d['ok'] == true) {
        setState(() {
          _sent = true;
          _to = '${d['to'] ?? ''}';
        });
      } else {
        throw Exception(d['message'] ?? t('sms_fail'));
      }
    } on FunctionException catch (e) {
      final d = asMap(e.details);
      final msg = d['error'] == 'sms_not_configured' ? t('sms_off') : (d['message'] ?? t('sms_fail'));
      if (mounted) toast(context, '$msg', error: true);
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify() async {
    setState(() => _busy = true);
    final ok = await run(context, () async {
      await sb.rpc('mk_phone_verify', params: {'p_code': _code.text.trim()});
      await AppState.i.refresh();
    }, done: t('phone_verified'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(t('verify_phone'))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(20), children: [
            TextFormField(controller: _name, enabled: !_sent, decoration: InputDecoration(labelText: t('name')), validator: vReq),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              enabled: !_sent,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: t('phone'), prefixText: '+216 '),
              validator: vPhone,
            ),
            const SizedBox(height: 16),
            if (!_sent) ...[
              MainButton(AppState.i.needPhoneCode ? t('send_code') : t('save'), busy: _busy, onPressed: _send, icon: AppState.i.needPhoneCode ? Icons.sms_rounded : Icons.check_rounded),
              const SizedBox(height: 8),
              Text(t('lp_accept_login'), textAlign: TextAlign.center, style: const TextStyle(color: cMuted, fontSize: 11.5)),
              const LegalLinks(),
            ]
            else ...[
              Text(tf('code_sent_to', {'p': _to}), textAlign: TextAlign.center, style: const TextStyle(color: cMuted)),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                autofocus: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 26, letterSpacing: 8, fontWeight: FontWeight.w900),
                decoration: InputDecoration(hintText: t('enter_code'), counterText: ''),
              ),
              const SizedBox(height: 12),
              MainButton(t('confirm'), busy: _busy, onPressed: _verify),
              TextButton(onPressed: _busy ? null : () => setState(() => _sent = false), child: Text(t('resend'))),
            ],
            if ('${asMap(AppState.i.settings['platform'])['sms_inbox'] ?? ''}'.isNotEmpty)
              SmsReplyBox(
                phone: () {
                  final d = _phone.text.replaceAll(RegExp(r'\D'), '');
                  return d.length >= 8 ? d.substring(d.length - 8) : '';
                },
                saveProfile: () async {
                  if (!_form.currentState!.validate()) throw t('sr_fill_first');
                  final d = _phone.text.replaceAll(RegExp(r'\D'), '');
                  await sb.rpc('mk_save_profile', params: {'p_name': _name.text.trim(), 'p_phone': '+216${d.substring(d.length - 8)}', 'p_language': I18n.lang});
                },
              ),
          ]),
        ),
      );
}

/// Déconnexion depuis n'importe quel écran
Future<void> signOut(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(t('sign_out')),
      content: Text(t('sign_out_q')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d, false), child: Text(t('cancel'))),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: cRed), onPressed: () => Navigator.pop(d, true), child: Text(t('sign_out'))),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  await sb.auth.signOut();
  await AppState.i.refresh();
  if (context.mounted) {
    Navigator.of(context).popUntil((r) => r.isFirst);
    toast(context, t('signed_out'));
  }
}

/// Avatar de compte : menu rapide (commandes, profil, déconnexion) ou bouton « Se connecter »
class AccountButton extends StatelessWidget {
  final void Function(int tab)? onTab;
  final bool light;
  const AccountButton({super.key, this.onTab, this.light = false});

  static void _openProfile(BuildContext context) => Navigator.push(context, MaterialPageRoute(builder: (_) => const ProfileTab()));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: AppState.i,
        builder: (context, _) {
          final st = AppState.i;
          if (!st.signedIn) {
            return PopupMenuButton<String>(
              tooltip: t('account_menu'),
              offset: const Offset(0, 48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              onSelected: (v) => v == 'in' ? ensureSignedIn(context) : _openProfile(context),
              itemBuilder: (_) => [
                PopupMenuItem(value: 'in', child: ListTile(dense: true, contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.login_rounded, color: cBlue), title: Text(t('sign_in'), style: const TextStyle(color: cBlue, fontWeight: FontWeight.w800)))),
                PopupMenuItem(value: 'profile', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_outline_rounded), title: Text(t('tab_profile')))),
              ],
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: CircleAvatar(
                  radius: 18,
                  backgroundColor: light ? Colors.white.withValues(alpha: .22) : cSoft,
                  child: Icon(Icons.person_outline_rounded, color: light ? Colors.white : cBlue),
                ),
              ),
            );
          }
          final name = '${st.account['full_name'] ?? sb.auth.currentUser?.email ?? ''}'.trim();
          final initial = name.isEmpty ? '?' : name.characters.first.toUpperCase();
          return PopupMenuButton<String>(
            tooltip: t('account_menu'),
            offset: const Offset(0, 48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onSelected: (v) {
              switch (v) {
                case 'orders':
                  onTab?.call(3);
                case 'profile':
                  _openProfile(context);
                case 'out':
                  signOut(context);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w900)),
                  Text(st.phoneVerified ? t('phone_verified') : t('phone_not_verified'), style: const TextStyle(fontSize: 12, color: cMuted)),
                ]),
              ),
              const PopupMenuDivider(),
              if (onTab != null) PopupMenuItem(value: 'orders', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.receipt_long_outlined), title: Text(t('my_orders')))),
              PopupMenuItem(value: 'profile', child: ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.person_outline_rounded), title: Text(t('tab_profile')))),
              PopupMenuItem(value: 'out', child: ListTile(dense: true, contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.logout_rounded, color: cRed), title: Text(t('sign_out'), style: const TextStyle(color: cRed)))),
            ],
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: CircleAvatar(
                radius: 18,
                backgroundColor: light ? Colors.white : cBlue,
                child: Text(initial, style: TextStyle(color: light ? cBlue : Colors.white, fontWeight: FontWeight.w900)),
              ),
            ),
          );
        },
      );
}
