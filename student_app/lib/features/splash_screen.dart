import 'dart:async';
import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Animated launch screen.
///
/// Runs [initialize] (Firebase, notifications…) in parallel with the logo
/// animation, then cross-fades into [next]. The native launch screen uses the
/// same ink colour and logo, so the hand-off is seamless.
class SplashScreen extends StatefulWidget {
  final Future<void> Function() initialize;
  final WidgetBuilder next;

  const SplashScreen({super.key, required this.initialize, required this.next});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  late final AnimationController _intro =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  late final AnimationController _glow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400))..repeat(reverse: true);

  late final Animation<double> _logo = CurvedAnimation(parent: _intro, curve: const Interval(0.0, 0.75));
  late final Animation<double> _word =
      CurvedAnimation(parent: _intro, curve: const Interval(0.55, 0.9, curve: Curves.easeOutCubic));
  late final Animation<double> _tagline =
      CurvedAnimation(parent: _intro, curve: const Interval(0.7, 1.0, curve: Curves.easeOutCubic));

  Object? _error;
  bool _initDone = false;
  bool _introDone = false;
  bool _showLoader = false;
  Timer? _loaderTimer;

  @override
  void initState() {
    super.initState();
    _intro.forward().whenComplete(() {
      _introDone = true;
      _maybeContinue();
    });
    _loaderTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted && !_initDone) setState(() => _showLoader = true);
    });
    _runInit();
  }

  Future<void> _runInit() async {
    if (_error != null) setState(() => _error = null);
    try {
      await widget.initialize();
      _initDone = true;
      _maybeContinue();
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _maybeContinue() {
    if (!mounted || !_initDone || !_introDone) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 700),
        pageBuilder: (context, animation, _) => widget.next(context),
        transitionsBuilder: (context, animation, _, child) {
          final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(scale: Tween(begin: 1.06, end: 1.0).animate(curved), child: child),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _loaderTimer?.cancel();
    _intro.dispose();
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: AuroraBackground(
        intensity: 1.2,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: Listenable.merge([_logo, _glow]),
                builder: (context, _) {
                  final glow = 0.35 + 0.25 * _glow.value;
                  return Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(40),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primaryBlue.withValues(alpha: glow * _logo.value),
                          blurRadius: 60,
                          spreadRadius: 4,
                        ),
                        BoxShadow(
                          color: AppTheme.secondaryTeal.withValues(alpha: glow * 0.6 * _logo.value),
                          blurRadius: 90,
                          spreadRadius: -10,
                          offset: const Offset(20, 30),
                        ),
                      ],
                    ),
                    child: Transform.scale(
                      scale: 0.7 + 0.3 * Curves.easeOutBack.transform(_logo.value.clamp(0.0, 1.0)),
                      child: MeetraLogoMark(size: 132, progress: _logo.value),
                    ),
                  );
                },
              ),
              const SizedBox(height: 28),
              _Reveal(animation: _word, child: const MeetraWordmark(fontSize: 44)),
              const SizedBox(height: 8),
              _Reveal(
                animation: _tagline,
                child: Text(
                  'Study better, together.',
                  style: text.titleMedium?.copyWith(color: AppTheme.textMuted, letterSpacing: 0.3),
                ),
              ),
              const SizedBox(height: 40),
              SizedBox(
                height: 90,
                child: AnimatedSwitcher(
                  duration: AppTheme.medium,
                  child: _error != null
                      ? _InitError(error: _error!, onRetry: _runInit)
                      : _showLoader
                          ? const MeetraLoader(key: ValueKey('loader'), size: 36)
                          : const SizedBox.shrink(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Reveal extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;
  const _Reveal({required this.animation, required this.child});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) => Opacity(
        opacity: animation.value,
        child: Transform.translate(offset: Offset(0, 16 * (1 - animation.value)), child: child),
      ),
    );
  }
}

class _InitError extends StatelessWidget {
  final Object error;
  final VoidCallback onRetry;
  const _InitError({required this.error, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('error'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text("Couldn't start Meetra. Check your connection.", textAlign: TextAlign.center),
        const SizedBox(height: 8),
        TextButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Try again')),
      ],
    );
  }
}
