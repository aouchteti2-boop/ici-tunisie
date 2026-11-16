import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';

void _backToRoot(BuildContext c) => Navigator.of(c).popUntil((r) => r.isFirst);

String _errText(Object e) => e is AuthException ? e.message : tr('error_generic');

// C02 — Choix de langue
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Center(child: Logo()),
              const SizedBox(height: 40),
              const Text('اختر لغتك · Choisissez votre langue', textAlign: TextAlign.center),
              const SizedBox(height: 24),
              AppButton(label: 'العربية', onPressed: () => L10n.i.set('ar')),
              const SizedBox(height: 12),
              AppButton(label: 'Français', secondary: true, onPressed: () => L10n.i.set('fr')),
            ]),
          ),
        ),
      );
}

// C01 — Splash
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => const Scaffold(backgroundColor: Colors.white, body: Center(child: Logo(size: 120)));
}

// C03 — Bienvenue
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => L10n.i.set(L10n.i.locale.languageCode == 'ar' ? 'fr' : 'ar'),
                  child: Text(L10n.i.locale.languageCode == 'ar' ? 'Français' : 'العربية'),
                ),
              ),
              const Spacer(),
              const Center(child: Logo()),
              const SizedBox(height: 32),
              Text(tr('welcome_title'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700, color: AppColors.dark)),
              const SizedBox(height: 8),
              Text(tr('welcome_sub'), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
              const Spacer(),
              AppButton(label: tr('login'), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()))),
              const SizedBox(height: 12),
              AppButton(label: tr('register'), secondary: true, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen()))),
            ]),
          ),
        ),
      );
}

// C04 — Connexion
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await supabase.auth.signInWithPassword(email: _email.text.trim(), password: _pwd.text);
      if (mounted) _backToRoot(context);
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'email_not_confirmed') {
        Navigator.push(context, MaterialPageRoute(builder: (_) => VerifyOtpScreen(email: _email.text.trim(), cooldown: 0)));
      } else {
        showMsg(context, e.message, error: true);
      }
    } catch (_) {
      if (mounted) showMsg(context, tr('error_generic'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('login'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Form(
              key: _form,
              child: Column(children: [
                AppField(controller: _email, label: tr('email'), validator: vEmail, keyboard: TextInputType.emailAddress),
                AppField(controller: _pwd, label: tr('password'), validator: vRequired, obscure: true),
                AppButton(label: tr('login'), loading: _loading, onPressed: _submit),
              ]),
            ),
            TextButton(
              onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ForgotPasswordScreen())),
              child: Text(tr('forgot')),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr('no_account')),
              TextButton(
                onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
                child: Text(tr('register')),
              ),
            ]),
          ]),
        ),
      );
}

// C06 / P02 — Création de compte (client ou professionnel)
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  bool _isPro = false;
  bool _accepted = false;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _email, _pwd]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_accepted) {
      showMsg(context, tr('accept_terms_error'), error: true);
      return;
    }
    setState(() => _loading = true);
    try {
      final email = _email.text.trim();
      final res = await supabase.auth.signUp(
        email: email,
        password: _pwd.text,
        data: {
          'first_name': _first.text.trim(),
          'last_name': _last.text.trim(),
          'phone': normalizeTnPhone(_phone.text),
          'role': _isPro ? 'professional' : 'client',
          'language': L10n.i.locale.languageCode,
        },
      );
      if (!mounted) return;
      if (res.session != null) {
        _backToRoot(context);
      } else {
        Navigator.push(context, MaterialPageRoute(builder: (_) => VerifyOtpScreen(email: email)));
      }
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('register'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Form(
              key: _form,
              child: Column(children: [
                AppField(controller: _first, label: tr('first_name'), validator: vRequired),
                AppField(controller: _last, label: tr('last_name'), validator: vRequired),
                AppField(controller: _phone, label: tr('phone'), validator: vPhone, keyboard: TextInputType.phone),
                AppField(controller: _email, label: tr('email'), validator: vEmail, keyboard: TextInputType.emailAddress),
                AppField(controller: _pwd, label: tr('password'), validator: vPassword, obscure: true),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(tr('i_am_pro')), value: _isPro, onChanged: (v) => setState(() => _isPro = v)),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(tr('accept_terms')),
                  value: _accepted,
                  onChanged: (v) => setState(() => _accepted = v ?? false),
                ),
                const SizedBox(height: 8),
                AppButton(label: tr('register'), loading: _loading, onPressed: _submit),
              ]),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr('have_account')),
              TextButton(
                onPressed: () => Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const LoginScreen())),
                child: Text(tr('login')),
              ),
            ]),
          ]),
        ),
      );
}

// C05 — Vérification OTP (le serveur vérifie le code et limite les tentatives)
class VerifyOtpScreen extends StatefulWidget {
  final String email;
  final int cooldown;
  const VerifyOtpScreen({super.key, required this.email, this.cooldown = 60});
  @override
  State<VerifyOtpScreen> createState() => _VerifyOtpScreenState();
}

class _VerifyOtpScreenState extends State<VerifyOtpScreen> {
  final _code = TextEditingController();
  bool _loading = false;
  int _left = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _left = widget.cooldown;
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_left <= 0) {
        t.cancel();
        return;
      }
      setState(() => _left--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_code.text.trim().isEmpty) return;
    setState(() => _loading = true);
    try {
      await supabase.auth.verifyOTP(email: widget.email, token: _code.text.trim(), type: OtpType.signup);
      if (mounted) _backToRoot(context);
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    try {
      await supabase.auth.resend(type: OtpType.signup, email: widget.email);
      setState(() => _left = 60);
      _startTimer();
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('verify_title'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Text('${tr('verify_sub')} ${widget.email}'),
            const SizedBox(height: 16),
            AppField(controller: _code, label: tr('code'), keyboard: TextInputType.number),
            AppButton(label: tr('verify'), loading: _loading, onPressed: _verify),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _left > 0 ? null : _resend,
              child: Text(_left > 0 ? '${tr('resend_in')} $_left s' : tr('resend')),
            ),
          ]),
        ),
      );
}

// C07 — Mot de passe oublié (code par e-mail, puis nouveau mot de passe)
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _pwd = TextEditingController();
  bool _sent = false;
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _loading = true);
    try {
      await action();
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() => _run(() async {
        if (vEmail(_email.text) != null) {
          showMsg(context, tr('invalid_email'), error: true);
          return;
        }
        await supabase.auth.resetPasswordForEmail(_email.text.trim());
        setState(() => _sent = true);
      });

  Future<void> _reset() => _run(() async {
        if (vPassword(_pwd.text) != null) {
          showMsg(context, tr('pwd_short'), error: true);
          return;
        }
        await supabase.auth.verifyOTP(email: _email.text.trim(), token: _code.text.trim(), type: OtpType.recovery);
        await supabase.auth.updateUser(UserAttributes(password: _pwd.text));
        if (mounted) _backToRoot(context);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(tr('reset_title'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            AppField(controller: _email, label: tr('email'), keyboard: TextInputType.emailAddress),
            if (!_sent) AppButton(label: tr('send_code'), loading: _loading, onPressed: _send),
            if (_sent) ...[
              AppField(controller: _code, label: tr('code'), keyboard: TextInputType.number),
              AppField(controller: _pwd, label: tr('new_password'), obscure: true),
              AppButton(label: tr('save'), loading: _loading, onPressed: _reset),
            ],
          ]),
        ),
      );
}
