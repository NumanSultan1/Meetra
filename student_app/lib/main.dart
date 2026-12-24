import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_core/firebase_core.dart';
import 'core/providers.dart';
import 'core/notification_service.dart';
import 'firebase_options.dart';
import 'core/theme.dart';
import 'features/auth_screens.dart';
import 'features/home_screen.dart';
import 'features/splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: AppTheme.ink,
      systemNavigationBarIconBrightness: Brightness.light,
    ),
  );
  // runApp immediately so the animated splash shows while Firebase starts.
  runApp(const ProviderScope(child: StudyFinderStudentApp()));
}

/// Starts Firebase and local notifications. Safe to call more than once.
Future<void> initializeServices() async {
  if (Firebase.apps.isEmpty) {
    try {
      await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    } on FirebaseException catch (e) {
      // Hot restart can race with an existing default app.
      if (!(e.code.contains('duplicate') || (e.message ?? '').contains('duplicate'))) rethrow;
    }
  }
  try {
    await NotificationService.initialize();
  } catch (e) {
    debugPrint('Failed to initialize NotificationService: $e');
  }
}

class StudyFinderStudentApp extends StatelessWidget {
  const StudyFinderStudentApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Meetra',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      debugShowCheckedModeBanner: false,
      home: SplashScreen(
        initialize: initializeServices,
        next: (_) => const AuthGate(),
      ),
    );
  }
}

/// Root route after the splash. Rebuilds reactively when auth state changes
/// and animates between the signed-out and signed-in worlds.
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);

    final Widget child = authState.when(
      data: (user) => user != null
          ? HomeScreen(key: ValueKey('home_${user.id}'), currentUser: user)
          : const OnboardingScreen(key: ValueKey('onboarding')),
      loading: () => const Scaffold(
        key: ValueKey('loading'),
        body: AuroraBackground(child: MeetraLoadingView(label: 'Getting things ready…')),
      ),
      error: (err, stack) => Scaffold(
        key: const ValueKey('error'),
        body: AuroraBackground(
          child: EmptyState(
            icon: Icons.wifi_off_rounded,
            title: 'Something went wrong',
            message: 'We could not check your sign-in. Please try again.\n$err',
            action: TextButton.icon(
              onPressed: () => ref.invalidate(authStateProvider),
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ),
        ),
      ),
    );

    return AnimatedSwitcher(
      duration: AppTheme.slow,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(scale: Tween(begin: 0.98, end: 1.0).animate(animation), child: child),
      ),
      child: child,
    );
  }
}
