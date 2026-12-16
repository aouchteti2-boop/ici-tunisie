import 'package:ici_tunisie/core/lena_route.dart';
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
import '../guest/visitor.dart' show AuthFlow, isGuestSession;

// Après connexion : retour là où le visiteur était (sinon à l'accueil)
void _backToRoot(BuildContext c) => AuthFlow.backAfterLogin(c);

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
              // Langue en un geste : FR · ع · EN
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const [
                  ButtonSegment(value: 'fr', label: Text('FR')),
                  ButtonSegment(value: 'ar', label: Text('ع')),
                  ButtonSegment(value: 'en', label: Text('EN')),
                ],
                selected: {L10n.i.locale.languageCode},
                onSelectionChanged: (s) => L10n.i.set(s.first),
              ),
            ),
            FadeSlideIn(
                child: Text(tr('welcome_on'),
                    style: title?.copyWith(color: AppColors.text))),
            FadeSlideIn(
                delayMs: 120,
                child: const Align(alignment: AlignmentDirectional.centerStart, child: LogoMark())),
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
                    LenaRoute(builder: (_) => const LoginScreen()))),
            const SizedBox(height: 12),
            AppButton(
                label: tr('register'),
                secondary: true,
                onPressed: () => Navigator.push(context,
                    LenaRoute(builder: (_) => const RegisterScreen()))),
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
      // Invité qui se connecte à son compte : secret à usage unique créé PENDANT la session invité,
      // rendu juste après la connexion pour rattacher ses commandes (jamais par numéro de téléphone)
      String? claim;
      if (isGuestSession) {
        try {
          claim = await supabase.rpc('guest_claim_start') as String?;
        } catch (_) {}
      }
      await supabase.auth
          .signInWithPassword(email: _email.text.trim(), password: _pwd.text);
      if (claim != null) {
        try {
          final n = await supabase.rpc('guest_claim_finish', params: {'p_token': claim});
          if (mounted && n is num && n > 0) showMsg(context, tr('guest_merged'));
        } catch (e) {
          if (mounted) showMsg(context, _errText(e), error: true);
        }
      }
      if (mounted) _backToRoot(context);
    } on AuthException catch (e) {
      if (!mounted) return;
      if (e.code == 'email_not_confirmed') {
        Navigator.push(
            context,
            LenaRoute(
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
  Widget build(BuildContext context) => AuthShell(
        title: tr('auth_welcome_back'),
        subtitle: tr('auth_login_sub'),
        children: [
          Form(
            key: _form,
            child: AutofillGroup(
              child: Column(children: [
                AuthField(
                    controller: _email,
                    label: tr('email'),
                    icon: Icons.mail_outline_rounded,
                    validator: vEmail,
                    keyboard: TextInputType.emailAddress,
                    autofill: const [AutofillHints.email]),
                AuthField(
                    controller: _pwd,
                    label: tr('password'),
                    icon: Icons.lock_outline_rounded,
                    validator: vRequired,
                    password: true,
                    done: true,
                    onSubmit: _submit,
                    autofill: const [AutofillHints.password]),
              ]),
            ),
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: () => Navigator.push(
                  context, LenaRoute(builder: (_) => const ForgotPasswordScreen())),
              child: Text(tr('forgot')),
            ),
          ),
          const SizedBox(height: 6),
          AppButton(label: tr('login'), loading: _loading, onPressed: _submit),
          const AuthOr(),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            onPressed: () => Navigator.pushReplacement(
                context, LenaRoute(builder: (_) => const RegisterScreen())),
            child: Text('${tr('no_account')} ${tr('register')}'),
          ),
        ],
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
  final _form1 = GlobalKey<FormState>();
  // 2 étapes : 1) qui je suis + e-mail + mot de passe ; 2) prénom + téléphone
  int _step = 0;
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _pwd = TextEditingController();
  String _roleValue = 'client';
  bool _accepted = false;
  bool _loading = false;

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _email, _pwd]) {
      c.dispose();
    }
    super.dispose();
  }

  void _next() {
    if (!_form1.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() => _step = 1);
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
      if (isGuestSession) {
        // Invité → membre : même identifiant, les commandes restent. E-mail à confirmer, puis mot de passe.
        await supabase.auth.updateUser(UserAttributes(email: email, data: {
          'first_name': _first.text.trim(),
          'last_name': _last.text.trim(),
          'phone': normalizeTnPhone(_phone.text),
          'language': L10n.i.locale.languageCode,
        }));
        try {
          await supabase.from('profiles').update({
            'first_name': _first.text.trim(),
            'last_name': _last.text.trim(),
            'phone': normalizeTnPhone(_phone.text),
          }).eq('id', supabase.auth.currentUser!.id);
          await supabase.rpc('accept_terms', params: {'p_version': termsVersion});
        } catch (_) {}
        if (!mounted) return;
        Navigator.push(context,
            LenaRoute(builder: (_) => VerifyOtpScreen(email: email, convertPassword: _pwd.text)));
        return;
      }
      final res = await supabase.auth.signUp(
        email: email,
        password: _pwd.text,
        data: {
          'first_name': _first.text.trim(),
          'last_name': _last.text.trim(),
          'phone': normalizeTnPhone(_phone.text),
          'role': _roleValue,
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
            LenaRoute(builder: (_) => VerifyOtpScreen(email: email)));
      }
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _role(String value, IconData icon, String title, String sub) {
    final on = _roleValue == value;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GestureDetector(
        onTap: () => setState(() => _roleValue = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: on ? AppColors.accent : AppColors.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: on ? AppColors.accent : AppColors.border, width: 1.2),
          ),
          child: Row(children: [
            Icon(icon, size: 24, color: on ? AppColors.onAccent : AppColors.text),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: on ? AppColors.onAccent : AppColors.text)),
                Text(sub,
                    style: TextStyle(
                        fontSize: 12.5,
                        height: 1.25,
                        color: on ? AppColors.onAccent.withValues(alpha: 0.75) : AppColors.textSecondary)),
              ]),
            ),
            Icon(on ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                size: 22, color: on ? AppColors.onAccent : AppColors.textSecondary),
          ]),
        ),
      ),
    );
  }

  Widget _dots() => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Row(children: [
          for (var i = 0; i < 2; i++) ...[
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                height: 6,
                decoration: BoxDecoration(
                  color: i <= _step ? const Color(0xFF1565D8) : AppColors.border,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
            if (i == 0) const SizedBox(width: 6),
          ],
          const SizedBox(width: 10),
          Text('${_step + 1}/2', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.textSecondary)),
        ]),
      );

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: _step == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && _step == 1) setState(() => _step = 0);
        },
        child: AuthShell(
          title: _step == 0 ? tr('auth_create_title') : tr('reg_step2_title'),
          subtitle: _step == 0 ? tr('auth_create_sub') : tr('reg_step2_sub'),
          children: _step == 0 ? _stepAccount() : _stepName(),
        ),
      );

  // Étape 1 : qui je suis, e-mail, mot de passe
  List<Widget> _stepAccount() => [
        _dots(),
        // Un invité qui crée son compte garde ses commandes : il reste client
        if (isGuestSession)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(tr('guest_keep_sub'), style: TextStyle(color: AppColors.textSecondary)),
          )
        else ...[
          _role('client', Icons.shopping_bag_outlined, tr('role_client_title'), tr('role_client_sub')),
          _role('professional', Icons.storefront_outlined, tr('role_pro_title'), tr('role_pro_sub')),
          _role('driver', Icons.two_wheeler_outlined, tr('role_driver_title'), tr('role_driver_sub')),
        ],
        const SizedBox(height: 18),
        Form(
          key: _form1,
          child: AutofillGroup(
            child: Column(children: [
              AuthField(
                  controller: _email,
                  label: tr('email'),
                  icon: Icons.mail_outline_rounded,
                  validator: vEmail,
                  keyboard: TextInputType.emailAddress,
                  autofill: const [AutofillHints.email]),
              AuthField(
                  controller: _pwd,
                  label: tr('password'),
                  icon: Icons.lock_outline_rounded,
                  validator: vPassword,
                  password: true,
                  helper: tr('pwd_rules'),
                  done: true,
                  onSubmit: _next,
                  autofill: const [AutofillHints.newPassword]),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        AppButton(label: tr('reg_continue'), onPressed: _next),
        const AuthOr(),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
          onPressed: () => Navigator.pushReplacement(context, LenaRoute(builder: (_) => const LoginScreen())),
          child: Text('${tr('have_account')} ${tr('login')}'),
        ),
      ];

  // Étape 2 : prénom (nom facultatif) et téléphone ; photo et adresse plus tard dans le profil
  List<Widget> _stepName() => [
        _dots(),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(children: [
              AuthField(
                  controller: _first,
                  label: tr('first_name'),
                  icon: Icons.person_outline_rounded,
                  validator: vRequired,
                  autofill: const [AutofillHints.givenName]),
              AuthField(
                  controller: _last,
                  label: '${tr('last_name')} (${tr('optional')})',
                  autofill: const [AutofillHints.familyName]),
              AuthField(
                  controller: _phone,
                  label: tr('phone'),
                  icon: Icons.phone_outlined,
                  prefixText: '+216 ',
                  validator: vPhone,
                  keyboard: TextInputType.phone,
                  done: true,
                  onSubmit: _submit,
                  autofill: const [AutofillHints.telephoneNumber]),
            ]),
          ),
        ),
        InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() => _accepted = !_accepted),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Checkbox(value: _accepted, onChanged: (v) => setState(() => _accepted = v ?? false)),
              Expanded(child: Text(tr('accept_terms'), style: const TextStyle(fontSize: 13.5))),
              TextButton(
                onPressed: () => Navigator.push(context, LenaRoute(builder: (_) => const TermsOfUseScreen())),
                child: Text(tr('auth_read')),
              ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        AppButton(label: tr('register'), loading: _loading, onPressed: _submit),
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () => setState(() => _step = 0),
          icon: const Icon(Icons.arrow_back_rounded),
          label: Text(tr('back')),
        ),
      ];
}

// C05 — Vérification OTP (le serveur vérifie le code et limite les tentatives)
class VerifyOtpScreen extends StatefulWidget {
  final String email;
  final int cooldown;

  /// Invité qui crée son compte : code de confirmation de l'e-mail, puis ce mot de passe
  final String? convertPassword;
  const VerifyOtpScreen({super.key, required this.email, this.cooldown = 60, this.convertPassword});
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
      final convert = widget.convertPassword;
      await supabase.auth.verifyOTP(
          email: widget.email,
          token: _code.text.trim(),
          type: convert != null ? OtpType.emailChange : OtpType.signup);
      if (convert != null) await _finishConvert(convert);
      if (mounted) _backToRoot(context);
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Invité → membre : l'e-mail est confirmé, on pose le mot de passe (même compte, mêmes commandes)
  Future<void> _finishConvert(String password) async {
    await supabase.auth.updateUser(UserAttributes(password: password));
    if (mounted) showMsg(context, tr('guest_converted'));
  }

  /// L'e-mail peut contenir un lien au lieu d'un code : après l'avoir touché, on vérifie ici
  Future<void> _checkLink() async {
    setState(() => _loading = true);
    try {
      await supabase.auth.refreshSession();
      final u = supabase.auth.currentUser;
      if (u != null && u.isAnonymous != true && u.email == widget.email) {
        await _finishConvert(widget.convertPassword!);
        if (mounted) _backToRoot(context);
      } else if (mounted) {
        showMsg(context, tr('guest_link_not_yet'), error: true);
      }
    } catch (e) {
      if (mounted) showMsg(context, _errText(e), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    try {
      if (widget.convertPassword != null) {
        await supabase.auth.updateUser(UserAttributes(email: widget.email));
        setState(() => _left = 60);
        _startTimer();
        return;
      }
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
            if (widget.convertPassword != null)
              TextButton(onPressed: _loading ? null : _checkLink, child: Text(tr('guest_link_done'))),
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
              AuthField(
                  controller: _pwd,
                  label: tr('new_password'),
                  icon: Icons.lock_outline_rounded,
                  validator: vPassword,
                  password: true,
                  helper: tr('pwd_rules'),
                  autofill: const [AutofillHints.newPassword]),
              AppButton(
                  label: tr('save'), loading: _loading, onPressed: _reset),
            ],
          ]),
        ),
      );
}


/// Mise en page commune connexion / inscription : logo, grand titre, sous-titre, puis le formulaire.
class AuthShell extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;
  const AuthShell({super.key, required this.title, required this.subtitle, required this.children});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: GlassAppBar(),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                children: [
                  FadeSlideIn(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const ShinyLogo(size: 54),
                      const SizedBox(height: 18),
                      Text(title,
                          style: TextStyle(
                              fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: -0.8, height: 1.1, color: AppColors.text)),
                      const SizedBox(height: 8),
                      Text(subtitle, style: TextStyle(fontSize: 15, height: 1.35, color: AppColors.textSecondary)),
                      const SizedBox(height: 26),
                    ]),
                  ),
                  FadeSlideIn(
                    delayMs: 80,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// Champ des formulaires de connexion : icône, œil pour voir le mot de passe, aide en dessous.
class AuthField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final String? Function(String?)? validator;
  final TextInputType? keyboard;
  final bool password;
  final bool done;
  final VoidCallback? onSubmit;
  final String? helper;
  final String? prefixText;
  final Iterable<String>? autofill;
  const AuthField(
      {super.key,
      required this.controller,
      required this.label,
      this.icon,
      this.validator,
      this.keyboard,
      this.password = false,
      this.done = false,
      this.onSubmit,
      this.helper,
      this.prefixText,
      this.autofill});
  @override
  State<AuthField> createState() => _AuthFieldState();
}

class _AuthFieldState extends State<AuthField> {
  bool _hide = true;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TextFormField(
          controller: widget.controller,
          validator: widget.validator,
          keyboardType: widget.keyboard,
          obscureText: widget.password && _hide,
          autocorrect: !widget.password,
          enableSuggestions: !widget.password,
          autofillHints: widget.autofill,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          textInputAction: widget.done ? TextInputAction.done : TextInputAction.next,
          onFieldSubmitted: widget.done && widget.onSubmit != null ? (_) => widget.onSubmit!() : null,
          decoration: InputDecoration(
            labelText: widget.label,
            helperText: widget.helper,
            helperMaxLines: 2,
            prefixText: widget.prefixText,
            prefixIcon: widget.icon == null ? null : Icon(widget.icon, size: 21),
            // L'œil est toujours visible (couleur du texte), pas seulement quand le champ est actif
            suffixIcon: widget.password
                ? Padding(
                    padding: const EdgeInsetsDirectional.only(end: 4),
                    child: IconButton(
                      tooltip: tr(_hide ? 'pwd_show' : 'pwd_hide'),
                      color: AppColors.text,
                      icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                          size: 22, color: AppColors.text),
                      onPressed: () => setState(() => _hide = !_hide),
                    ),
                  )
                : null,
            suffixIconColor: AppColors.text,
          ),
        ),
      );
}

/// Séparateur « ou »
class AuthOr extends StatelessWidget {
  const AuthOr({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Row(children: [
          Expanded(child: Divider(color: AppColors.border)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(tr('auth_or'), style: TextStyle(color: AppColors.textSecondary, fontWeight: FontWeight.w600)),
          ),
          Expanded(child: Divider(color: AppColors.border)),
        ]),
      );
}
