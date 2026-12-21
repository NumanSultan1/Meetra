import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/providers.dart';
import '../core/theme.dart';

final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

// ==========================================
// ONBOARDING
// ==========================================
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Slide {
  final IconData icon;
  final String title;
  final String desc;
  final Gradient gradient;
  const _Slide(this.icon, this.title, this.desc, this.gradient);
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  double _page = 0;

  static const _slides = [
    _Slide(
      Icons.diversity_3_rounded,
      'Find your study people',
      'Match with students from your university who share your subjects, semester and goals.',
      AppTheme.brandGradient,
    ),
    _Slide(
      Icons.forum_rounded,
      'Learn together, live',
      'Join groups, chat in real time and hop on voice or video study sessions.',
      LinearGradient(colors: [AppTheme.secondaryTeal, Color(0xFF5B8CFF)]),
    ),
    _Slide(
      Icons.auto_stories_rounded,
      'Share notes, ask AI',
      'Swap lecture notes by subject and get instant help from the AI study assistant.',
      AppTheme.warmGradient,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageController.addListener(() {
      setState(() => _page = _pageController.page ?? 0);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _openLogin() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final current = _page.round();
    final isLast = current == _slides.length - 1;

    return Scaffold(
      body: RadialBackground(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          child: Column(
            children: [
              Row(
                children: [
                  const MeetraLogoMark(size: 36),
                  const SizedBox(width: 10),
                  const MeetraWordmark(fontSize: 24),
                  const Spacer(),
                  TextButton(onPressed: _openLogin, child: const Text('Skip')),
                ],
              ),
              Expanded(
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _slides.length,
                  itemBuilder: (context, idx) {
                    final slide = _slides[idx];
                    // Parallax: content drifts and fades with the swipe.
                    final delta = (_page - idx).clamp(-1.0, 1.0);
                    return Opacity(
                      opacity: (1 - delta.abs()).clamp(0.0, 1.0),
                      child: Transform.translate(
                        offset: Offset(delta * -60, 0),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            FloatingBob(
                              amplitude: 10,
                              child: _HeroOrb(icon: slide.icon, gradient: slide.gradient),
                            ),
                            const SizedBox(height: 48),
                            Text(slide.title, style: text.headlineMedium, textAlign: TextAlign.center),
                            const SizedBox(height: 14),
                            Text(
                              slide.desc,
                              style: text.bodyLarge?.copyWith(color: AppTheme.textMuted, height: 1.45),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_slides.length, (index) {
                  final selected = (1 - (_page - index).abs()).clamp(0.0, 1.0);
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: 8 + 22 * selected,
                    height: 8,
                    decoration: BoxDecoration(
                      gradient: selected > 0.5 ? AppTheme.brandGradient : null,
                      color: selected > 0.5 ? null : Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 28),
              GradientButton(
                label: isLast ? 'Get started' : 'Next',
                icon: isLast ? Icons.rocket_launch_rounded : Icons.arrow_forward_rounded,
                onPressed: () {
                  if (!isLast) {
                    _pageController.nextPage(duration: AppTheme.slow, curve: Curves.easeOutCubic);
                  } else {
                    _openLogin();
                  }
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroOrb extends StatelessWidget {
  final IconData icon;
  final Gradient gradient;
  const _HeroOrb({required this.icon, required this.gradient});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 220,
      height: 220,
      child: Stack(
        alignment: Alignment.center,
        children: [
          PulseRings(size: 220, color: Colors.white.withValues(alpha: 0.5)),
          GlassCard(
            borderRadius: 60,
            padding: const EdgeInsets.all(28),
            child: Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: gradient,
                boxShadow: [BoxShadow(color: AppTheme.primaryBlue.withValues(alpha: 0.5), blurRadius: 30)],
              ),
              child: Icon(icon, color: Colors.white, size: 46),
            ),
          ),
        ],
      ),
    );
  }
}

// ==========================================
// SHARED AUTH LAYOUT
// ==========================================
class _AuthScaffold extends StatelessWidget {
  final String title;
  final String subtitle;
  final Widget form;
  final Widget? footer;

  const _AuthScaffold({required this.title, required this.subtitle, required this.form, this.footer});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: RadialBackground(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (Navigator.of(context).canPop())
                GlassIconButton(
                  icon: Icons.arrow_back_rounded,
                  tooltip: 'Back',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              const SizedBox(height: 28),
              const FadeSlideIn(child: MeetraLogoMark(size: 64)),
              const SizedBox(height: 22),
              FadeSlideIn(
                delay: const Duration(milliseconds: 80),
                child: Text(title, style: text.headlineLarge),
              ),
              const SizedBox(height: 6),
              FadeSlideIn(
                delay: const Duration(milliseconds: 140),
                child: Text(subtitle, style: text.bodyLarge?.copyWith(color: AppTheme.textMuted)),
              ),
              const SizedBox(height: 28),
              FadeSlideIn(
                delay: const Duration(milliseconds: 220),
                child: GlassCard(padding: const EdgeInsets.all(22), child: form),
              ),
              if (footer != null) ...[
                const SizedBox(height: 24),
                FadeSlideIn(delay: const Duration(milliseconds: 300), child: Center(child: footer!)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String? message;
  const _ErrorBanner({this.message});

  @override
  Widget build(BuildContext context) {
    return AnimatedSize(
      duration: AppTheme.medium,
      curve: Curves.easeOutCubic,
      child: message == null
          ? const SizedBox(width: double.infinity)
          : Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.danger.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.danger.withValues(alpha: 0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: AppTheme.danger, size: 20),
                  const SizedBox(width: 10),
                  Expanded(child: Text(message!, style: const TextStyle(color: AppTheme.danger))),
                ],
              ),
            ),
    );
  }
}

class _PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String label;
  final String? Function(String?)? validator;
  final TextInputAction action;
  final VoidCallback? onSubmitted;

  const _PasswordField({
    required this.controller,
    this.label = 'Password',
    this.validator,
    this.action = TextInputAction.done,
    this.onSubmitted,
  });

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _obscure,
      textInputAction: widget.action,
      autofillHints: const [AutofillHints.password],
      validator: widget.validator,
      onFieldSubmitted: (_) => widget.onSubmitted?.call(),
      decoration: InputDecoration(
        labelText: widget.label,
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: IconButton(
          tooltip: _obscure ? 'Show password' : 'Hide password',
          icon: AnimatedSwitcher(
            duration: AppTheme.fast,
            child: Icon(
              _obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded,
              key: ValueKey(_obscure),
            ),
          ),
          onPressed: () => setState(() => _obscure = !_obscure),
        ),
      ),
    );
  }
}

// ==========================================
// LOGIN
// ==========================================
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authRepositoryProvider).login(_emailController.text.trim(), _passwordController.text);
      // Reveal the root AuthGate, which switches to HomeScreen.
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (mounted) setState(() => _errorMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: 'Welcome back',
      subtitle: 'Sign in to find your study squad.',
      form: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            children: [
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  prefixIcon: Icon(Icons.alternate_email_rounded),
                ),
                validator: (v) => _emailPattern.hasMatch(v?.trim() ?? '') ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 14),
              _PasswordField(
                controller: _passwordController,
                validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                onSubmitted: _handleLogin,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => _showForgotPasswordSheet(context),
                  child: const Text('Forgot password?'),
                ),
              ),
              _ErrorBanner(message: _errorMessage),
              const SizedBox(height: 14),
              GradientButton(
                label: 'Sign in',
                icon: Icons.login_rounded,
                isLoading: _isLoading,
                onPressed: _handleLogin,
              ),
            ],
          ),
        ),
      ),
      footer: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text("Don't have an account? "),
          TextButton(
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RegisterScreen())),
            child: const Text('Create one'),
          ),
        ],
      ),
    );
  }

  void _showForgotPasswordSheet(BuildContext context) {
    final emailCtrl = TextEditingController(text: _emailController.text.trim());
    showGlassSheet<void>(
      context: context,
      builder: (ctx) {
        var sending = false;
        return StatefulBuilder(
          builder: (ctx, setSheet) => Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const GlowIconBadge(icon: Icons.mark_email_read_rounded),
                const SizedBox(height: 16),
                Text('Reset your password', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 6),
                const Text("We'll email you a link to choose a new password.",
                    style: TextStyle(color: AppTheme.textMuted)),
                const SizedBox(height: 18),
                TextField(
                  controller: emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Email address',
                    prefixIcon: Icon(Icons.alternate_email_rounded),
                  ),
                ),
                const SizedBox(height: 18),
                GradientButton(
                  label: 'Send reset link',
                  isLoading: sending,
                  onPressed: () async {
                    final email = emailCtrl.text.trim();
                    if (!_emailPattern.hasMatch(email)) {
                      showMeetraSnack(context, 'Please enter a valid email.', type: SnackType.warning);
                      return;
                    }
                    setSheet(() => sending = true);
                    try {
                      await ref.read(authRepositoryProvider).sendPasswordResetEmail(email);
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        showMeetraSnack(context, 'If an account exists for $email, a reset link is on its way.',
                            type: SnackType.success);
                      }
                    } catch (e) {
                      if (ctx.mounted) setSheet(() => sending = false);
                      if (context.mounted) {
                        showMeetraSnack(context, e.toString().replaceFirst('Exception: ', ''),
                            type: SnackType.error);
                      }
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    ).whenComplete(emailCtrl.dispose);
  }
}

// ==========================================
// REGISTER
// ==========================================
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authRepositoryProvider).register(
            _emailController.text.trim(),
            _passwordController.text,
            _nameController.text.trim(),
          );
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } catch (e) {
      if (mounted) setState(() => _errorMessage = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: 'Create account',
      subtitle: 'Start matching with study buddies in minutes.',
      form: Form(
        key: _formKey,
        child: AutofillGroup(
          child: Column(
            children: [
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                decoration: const InputDecoration(
                  labelText: 'Full name',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (v) {
                  final name = v?.trim() ?? '';
                  if (name.length < 2) return 'Enter your name';
                  if (name.length > 50) return 'Keep it under 50 characters';
                  return null;
                },
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  prefixIcon: Icon(Icons.alternate_email_rounded),
                ),
                validator: (v) => _emailPattern.hasMatch(v?.trim() ?? '') ? null : 'Enter a valid email',
              ),
              const SizedBox(height: 14),
              _PasswordField(
                controller: _passwordController,
                action: TextInputAction.next,
                validator: (v) => (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
              ),
              const SizedBox(height: 14),
              _PasswordField(
                controller: _confirmController,
                label: 'Confirm password',
                validator: (v) => v != _passwordController.text ? 'Passwords do not match' : null,
                onSubmitted: _handleRegister,
              ),
              _ErrorBanner(message: _errorMessage),
              const SizedBox(height: 20),
              GradientButton(
                label: 'Create account',
                icon: Icons.person_add_alt_1_rounded,
                isLoading: _isLoading,
                onPressed: _handleRegister,
              ),
            ],
          ),
        ),
      ),
      footer: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text('Already have an account? '),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Sign in')),
        ],
      ),
    );
  }
}
