import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/brand.dart';
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/motion.dart';
import '../../core/theme.dart';
import '../../core/validators.dart';
import '../../core/widgets.dart';
import 'terms_screen.dart';
import '../../core/glass.dart';

void _backToRoot(BuildContext c) => Navigator.of(c).popUntil((r) => r.isFirst);

String _errText(Object e) =>
    e is AuthException ? e.message : tr('error_generic');

// C02 — Choix de langue
class LanguageScreen extends StatelessWidget {
  const LanguageScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: Logo()),
                  const SizedBox(height: 40),
                  const Text(
                      'اختر لغتك · Choisissez votre langue · Choose your language',
                      textAlign: TextAlign.center),
                  const SizedBox(height: 24),
                  AppButton(
                      label: 'العربية', onPressed: () => L10n.i.set('ar')),
                  const SizedBox(height: 12),
                  AppButton(
                      label: 'Français',
                      secondary: true,
                      onPressed: () => L10n.i.set('fr')),
                  const SizedBox(height: 12),
                  AppButton(
                      label: 'English',
                      secondary: true,
                      onPressed: () => L10n.i.set('en')),
                ]),
          ),
        ),
      );
}

// C01 — Splash
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.bg,
        body: Stack(children: [
          Center(
              child: Padding(
                  padding: EdgeInsets.only(bottom: 80),
                  child: Logo(size: 120))),
          Positioned(left: 0, right: 0, bottom: 0, child: RedWave(height: 170)),
        ]),
      );
}

// C03 — Bienvenue
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final title = Theme.of(context)
        .textTheme
        .headlineMedium
        ?.copyWith(fontWeight: FontWeight.w900, height: 1.15);
    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => L10n.i
                    .set(L10n.i.locale.languageCode == 'ar' ? 'fr' : 'ar'),
                child: Text(L10n.i.locale.languageCode == 'ar'
                    ? 'Français'
                    : 'العربية'),
              ),
            ),
            FadeSlideIn(
                child: Text(tr('welcome_on'),
                    style: title?.copyWith(color: AppColors.text))),
            FadeSlideIn(
                delayMs: 120,
                child: Text('${tr('brand')} !',
                    style: title?.copyWith(color: AppColors.primary))),
            const SizedBox(height: 10),
            FadeSlideIn(
              delayMs: 220,
              child: Text(tr('welcome_title'),
                  style: TextStyle(
                      color: AppColors.textSecondary,
                      fontSize: 16,
                      height: 1.4)),
            ),
            const Expanded(child: Center(child: _WelcomeArt())),
            AppButton(
                label: tr('login'),
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const LoginScreen()))),
            const SizedBox(height: 12),
            AppButton(
                label: tr('register'),
                secondary: true,
                onPressed: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const RegisterScreen()))),
          ]),
        ),
      ),
    );
  }
}

/// Illustration animée : un téléphone avec le pin Houmti qui flotte au-dessus d'une carte.
class _WelcomeArt extends StatefulWidget {
  const _WelcomeArt();
  @override
  State<_WelcomeArt> createState() => _WelcomeArtState();
}

class _WelcomeArtState extends State<_WelcomeArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1600))
    ..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final s = (box.maxHeight * 0.9).clamp(160.0, 300.0);
        return AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final v = Curves.easeInOut.transform(_c.value);
            return SizedBox(
              width: s,
              height: s,
              child: Stack(alignment: Alignment.center, children: [
                Container(
                    width: s * 0.95,
                    height: s * 0.95,
                    decoration: BoxDecoration(
                        color: AppColors.soft, shape: BoxShape.circle)),
                Positioned(
                  bottom: s * 0.08,
                  child: Container(
                    width: s * 0.46,
                    height: s * 0.78,
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(s * 0.07),
                      border:
                          Border.all(color: AppColors.text, width: s * 0.025),
                      boxShadow: const [
                        BoxShadow(
                            color: Color(0x22000000),
                            blurRadius: 20,
                            offset: Offset(0, 10))
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(s * 0.05),
                      child: CustomPaint(painter: _MiniMapPainter()),
                    ),
                  ),
                ),
                Positioned(
                  top: s * 0.08 - v * s * 0.05,
                  child: IciMark(size: s * 0.34),
                ),
                Positioned(
                  top: s * 0.42,
                  child: Opacity(
                    opacity: 0.18 * (1 - v * 0.5),
                    child: Container(
                        width: s * 0.16 * (1 - v * 0.3),
                        height: s * 0.03,
                        decoration: BoxDecoration(
                            color: Colors.black,
                            borderRadius: BorderRadius.circular(s))),
                  ),
                ),
              ]),
            );
          },
        );
      });
}

class _MiniMapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFF2F2F2));
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = s.width * 0.08;
    canvas.drawLine(
        Offset(0, s.height * 0.3), Offset(s.width, s.height * 0.45), road);
    canvas.drawLine(
        Offset(s.width * 0.35, 0), Offset(s.width * 0.55, s.height), road);
    canvas.drawLine(
        Offset(0, s.height * 0.75), Offset(s.width, s.height * 0.68), road);
    canvas.drawRect(
        Rect.fromLTWH(
            s.width * 0.62, s.height * 0.08, s.width * 0.3, s.height * 0.16),
        Paint()..color = const Color(0xFFFDECEA));
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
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
      await supabase.auth
          .signInWithPassword(email: _email.text.trim(), password: _pwd.text);
      if (mounted) _backToRoot(context);
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'email_not_confirmed') {
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    VerifyOtpScreen(email: _email.text.trim(), cooldown: 0)));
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
        appBar: GlassAppBar(title: Text(tr('login'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Form(
              key: _form,
              child: Column(children: [
                AppField(
                    controller: _email,
                    label: tr('email'),
                    validator: vEmail,
                    keyboard: TextInputType.emailAddress),
                AppField(
                    controller: _pwd,
                    label: tr('password'),
                    validator: vRequired,
                    obscure: true),
                AppButton(
                    label: tr('login'), loading: _loading, onPressed: _submit),
              ]),
            ),
            TextButton(
              onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const ForgotPasswordScreen())),
              child: Text(tr('forgot')),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr('no_account')),
              TextButton(
                onPressed: () => Navigator.pushReplacement(context,
                    MaterialPageRoute(builder: (_) => const RegisterScreen())),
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
          'terms_accepted': true,
          'terms_version': termsVersion,
        },
      );
      if (!mounted) return;
      if (res.session != null) {
        _backToRoot(context);
      } else {
        Navigator.push(context,
            MaterialPageRoute(builder: (_) => VerifyOtpScreen(email: email)));
      }
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('register'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Form(
              key: _form,
              child: Column(children: [
                AppField(
                    controller: _first,
                    label: tr('first_name'),
                    validator: vRequired),
                AppField(
                    controller: _last,
                    label: tr('last_name'),
                    validator: vRequired),
                AppField(
                    controller: _phone,
                    label: tr('phone'),
                    validator: vPhone,
                    keyboard: TextInputType.phone),
                AppField(
                    controller: _email,
                    label: tr('email'),
                    validator: vEmail,
                    keyboard: TextInputType.emailAddress),
                AppField(
                    controller: _pwd,
                    label: tr('password'),
                    validator: vPassword,
                    obscure: true),
                SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr('i_am_pro')),
                    value: _isPro,
                    onChanged: (v) => setState(() => _isPro = v)),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(tr('accept_terms')),
                  value: _accepted,
                  onChanged: (v) => setState(() => _accepted = v ?? false),
                ),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => const TermsOfUseScreen()),
                    ),
                    child: Text(tr('terms_read')),
                  ),
                ),
                const SizedBox(height: 8),
                AppButton(
                    label: tr('register'),
                    loading: _loading,
                    onPressed: _submit),
              ]),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr('have_account')),
              TextButton(
                onPressed: () => Navigator.pushReplacement(context,
                    MaterialPageRoute(builder: (_) => const LoginScreen())),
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
      await supabase.auth.verifyOTP(
          email: widget.email, token: _code.text.trim(), type: OtpType.signup);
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
        appBar: GlassAppBar(title: Text(tr('verify_title'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            Text('${tr('verify_sub')} ${widget.email}'),
            const SizedBox(height: 16),
            AppField(
                controller: _code,
                label: tr('code'),
                keyboard: TextInputType.number),
            AppButton(
                label: tr('verify'), loading: _loading, onPressed: _verify),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _left > 0 ? null : _resend,
              child: Text(
                  _left > 0 ? '${tr('resend_in')} $_left s' : tr('resend')),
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
        final pwdErr = vPassword(_pwd.text);
        if (pwdErr != null) {
          showMsg(context, pwdErr, error: true);
          return;
        }
        await supabase.auth.verifyOTP(
            email: _email.text.trim(),
            token: _code.text.trim(),
            type: OtpType.recovery);
        await supabase.auth.updateUser(UserAttributes(password: _pwd.text));
        if (mounted) _backToRoot(context);
      });

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(title: Text(tr('reset_title'))),
        body: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            AppField(
                controller: _email,
                label: tr('email'),
                keyboard: TextInputType.emailAddress),
            if (!_sent)
              AppButton(
                  label: tr('send_code'), loading: _loading, onPressed: _send),
            if (_sent) ...[
              AppField(
                  controller: _code,
                  label: tr('code'),
                  keyboard: TextInputType.number),
              AppField(
                  controller: _pwd, label: tr('new_password'), obscure: true),
              AppButton(
                  label: tr('save'), loading: _loading, onPressed: _reset),
            ],
          ]),
        ),
      );
}
