// Connexion / création de compte, et vérification du téléphone par SMS (code à 6 chiffres)
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core.dart';
import 'i18n.dart';
import 'batch.dart';

/// Ouvre la connexion si besoin. Renvoie true quand l'utilisateur est connecté.
Future<bool> ensureSignedIn(BuildContext context) async {
  if (AppState.i.signedIn) return true;
  final ok = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => const AuthScreen()));
  return ok == true && AppState.i.signedIn;
}

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _signUp = false, _busy = false;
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
        await sb.auth.signInWithPassword(email: _email.text.trim(), password: _pass.text);
      }
      await AppState.i.refresh();
      if (_signUp && _name.text.trim().isNotEmpty && AppState.i.account.isEmpty) {
        // le nom est repris dans le profil ; le téléphone sera demandé à la commande
      }
      if (mounted) Navigator.pop(context, true);
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    } catch (e) {
      if (mounted) toast(context, errText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_signUp ? t('sign_up') : t('sign_in'))),
        body: Form(
          key: _form,
          child: ListView(padding: const EdgeInsets.all(20), children: [
            const SizedBox(height: 8),
            const Center(child: _Logo(size: 64)),
            const SizedBox(height: 12),
            Text(t('login_to_order'), textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(t('same_login_note'), textAlign: TextAlign.center, style: const TextStyle(color: cMuted)),
            const SizedBox(height: 20),
            const SocialButtons(),
            if (_signUp) ...[
              TextFormField(controller: _name, decoration: InputDecoration(labelText: t('name')), validator: vReq),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(labelText: t('email')),
              validator: (v) => (v ?? '').contains('@') ? null : t('email'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _pass,
              obscureText: true,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(labelText: t('password')),
              validator: (v) => (v ?? '').length >= 6 ? null : '6+',
            ),
            const SizedBox(height: 20),
            MainButton(_signUp ? t('sign_up') : t('sign_in'), busy: _busy, onPressed: _go, icon: Icons.login_rounded),
            const SizedBox(height: 8),
            TextButton(onPressed: () => setState(() => _signUp = !_signUp), child: Text(_signUp ? t('have_account') : t('no_account'))),
            if (!_signUp)
              TextButton(
                onPressed: () async {
                  final e = _email.text.trim().contains('@') ? _email.text.trim() : await askText(context, t('forgot'), label: t('email'));
                  if (e == null || !e.contains('@') || !context.mounted) return;
                  await run(context, () => sb.auth.resetPasswordForEmail(e), done: t('reset_sent'));
                },
                child: Text(t('forgot'), style: const TextStyle(color: cMuted)),
              ),
          ]),
        ),
      );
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

/// Nom + téléphone (le compte est déjà confirmé par e-mail). Renvoie true une fois enregistré.
class PhoneVerifyScreen extends StatefulWidget {
  const PhoneVerifyScreen({super.key});
  @override
  State<PhoneVerifyScreen> createState() => _PhoneVerifyScreenState();
}

class _PhoneVerifyScreenState extends State<PhoneVerifyScreen> {
  final _name = TextEditingController(), _phone = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final a = AppState.i.account;
    _name.text = '${a['full_name'] ?? sb.auth.currentUser?.userMetadata?['first_name'] ?? ''}';
    _phone.text = '${a['phone'] ?? ''}'.replaceFirst('+216', '').trim();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final d = _phone.text.replaceAll(RegExp(r'\D'), '');
    final ok = await run(context, () async {
      await sb.rpc('mk_save_profile', params: {'p_name': _name.text.trim(), 'p_phone': '+216${d.substring(d.length - 8)}', 'p_language': I18n.lang});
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
            Text('${isSocialEmail ? t('account') : t('email')} : $accountLabel ✓', style: const TextStyle(color: cGreen, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            TextFormField(controller: _name, decoration: InputDecoration(labelText: t('name')), validator: vReq),
            const SizedBox(height: 12),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(labelText: t('phone'), prefixText: '+216 '),
              validator: vPhone,
            ),
            const SizedBox(height: 20),
            MainButton(t('save'), busy: _busy, onPressed: _save),
          ]),
        ),
      );
}
