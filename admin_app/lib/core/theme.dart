import 'dart:ui' show ImageFilter;
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'ui/aurora_background.dart';
import 'ui/animations.dart';
import 'ui/widgets.dart';

export 'ui/aurora_background.dart';
export 'ui/animations.dart';
export 'ui/loaders.dart';
export 'ui/meetra_logo.dart';
export 'ui/widgets.dart';

/// Meetra "Aurora Glass" design system.
///
/// Two styles mixed together:
/// * **Glassmorphism** — frosted, translucent surfaces with a light rim, used
///   for cards, sheets, dialogs, the navigation bar and inputs.
/// * **Aurora / neo-gradient** — slow moving colour fields behind the glass,
///   plus soft, raised gradient buttons ("clay" feel) for primary actions.
///
/// The colour constant names (`primaryBlue`, `secondaryTeal`, `accentNeon`)
/// are kept from the old theme so every screen picks up the new palette.
class AppTheme {
  AppTheme._();

  // ── Palette ────────────────────────────────────────────────────────────
  static const Color primaryBlue = Color(0xFF7C5CFF); // electric violet
  static const Color secondaryTeal = Color(0xFF22D3EE); // aqua
  static const Color accentNeon = Color(0xFFFF5CA8); // aurora pink
  static const Color success = Color(0xFF34D399);
  static const Color warning = Color(0xFFFBBF24);
  static const Color danger = Color(0xFFFB7185);

  static const Color ink = Color(0xFF070A1A); // app background
  static const Color inkSoft = Color(0xFF0E1330);
  static const Color surface = Color(0xFF151B3D);
  static const Color textPrimary = Color(0xFFF4F5FF);
  static const Color textMuted = Color(0xFFA3A8C9);

  static const LinearGradient brandGradient = LinearGradient(
    colors: [primaryBlue, Color(0xFF5B8CFF), secondaryTeal],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient warmGradient = LinearGradient(
    colors: [accentNeon, primaryBlue],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const Duration fast = Duration(milliseconds: 180);
  static const Duration medium = Duration(milliseconds: 320);
  static const Duration slow = Duration(milliseconds: 560);
  static const Curve emphasized = Curves.easeOutCubic;

  static const double radius = 20;

  static TextTheme _textTheme(TextTheme base, Color color) {
    final body = GoogleFonts.outfitTextTheme(base).apply(bodyColor: color, displayColor: color);
    TextStyle? display(TextStyle? s) => GoogleFonts.spaceGrotesk(textStyle: s, fontWeight: FontWeight.w700);
    return body.copyWith(
      displayLarge: display(body.displayLarge),
      displayMedium: display(body.displayMedium),
      displaySmall: display(body.displaySmall),
      headlineLarge: display(body.headlineLarge),
      headlineMedium: display(body.headlineMedium),
      headlineSmall: display(body.headlineSmall),
      titleLarge: display(body.titleLarge),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, [double width = 1.2]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final fg = isDark ? textPrimary : const Color(0xFF101433);
    final muted = isDark ? textMuted : const Color(0xFF5B6185);
    final base = isDark ? ThemeData.dark() : ThemeData.light();
    final glassFill = isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white.withValues(alpha: 0.55);
    final rim = isDark ? Colors.white.withValues(alpha: 0.12) : Colors.black.withValues(alpha: 0.08);

    final scheme = ColorScheme.fromSeed(
      seedColor: primaryBlue,
      brightness: brightness,
      primary: primaryBlue,
      secondary: secondaryTeal,
      tertiary: accentNeon,
      error: danger,
      surface: isDark ? surface : const Color(0xFFF3F4FF),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? ink : const Color(0xFFEEF0FF),
      canvasColor: isDark ? inkSoft : const Color(0xFFF7F7FF),
      textTheme: _textTheme(base.textTheme, fg),
      iconTheme: IconThemeData(color: fg),
      splashFactory: InkSparkle.splashFactory,
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: AuroraPageTransitionsBuilder(),
          // Keep the native Cupertino transition on Apple platforms so the
          // swipe-back gesture keeps working.
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.windows: AuroraPageTransitionsBuilder(),
          TargetPlatform.linux: AuroraPageTransitionsBuilder(),
          TargetPlatform.fuchsia: AuroraPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        foregroundColor: fg,
        titleTextStyle: GoogleFonts.spaceGrotesk(fontSize: 22, fontWeight: FontWeight.w700, color: fg),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: glassFill,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: rim),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: glassFill,
        contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        hintStyle: TextStyle(color: muted),
        labelStyle: TextStyle(color: muted),
        floatingLabelStyle: const TextStyle(color: secondaryTeal, fontWeight: FontWeight.w600),
        prefixIconColor: muted,
        suffixIconColor: muted,
        border: _inputBorder(rim),
        enabledBorder: _inputBorder(rim),
        disabledBorder: _inputBorder(rim.withValues(alpha: 0.05)),
        focusedBorder: _inputBorder(secondaryTeal, 1.6),
        errorBorder: _inputBorder(danger),
        focusedErrorBorder: _inputBorder(danger, 1.6),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryBlue,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          textStyle: GoogleFonts.outfit(fontWeight: FontWeight.w700, fontSize: 15),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: primaryBlue,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: fg,
          side: BorderSide(color: rim),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: secondaryTeal,
          textStyle: GoogleFonts.outfit(fontWeight: FontWeight.w600),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primaryBlue,
        foregroundColor: Colors.white,
        elevation: 0,
        highlightElevation: 0,
        shape: StadiumBorder(),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: isDark ? surface : const Color(0xFF1B2150),
        contentTextStyle: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 0,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: isDark ? surface.withValues(alpha: 0.96) : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(28),
          side: BorderSide(color: rim),
        ),
        titleTextStyle: GoogleFonts.spaceGrotesk(fontSize: 20, fontWeight: FontWeight.w700, color: fg),
        contentTextStyle: GoogleFonts.outfit(fontSize: 15, color: muted),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: isDark ? inkSoft.withValues(alpha: 0.97) : Colors.white,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: rim,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: isDark ? surface : Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: rim)),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: glassFill,
        side: BorderSide(color: rim),
        shape: const StadiumBorder(),
        labelStyle: GoogleFonts.outfit(color: fg, fontWeight: FontWeight.w600, fontSize: 12),
      ),
      dividerTheme: DividerThemeData(color: rim, thickness: 1, space: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: secondaryTeal,
        linearTrackColor: Color(0x22FFFFFF),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }

  // Meetra is designed dark-first (the aurora glows best on ink), so the app
  // runs in dark mode. The light theme is kept for anyone who wants to flip
  // `themeMode` in main.dart.
  static ThemeData get darkTheme => _build(Brightness.dark);
  static ThemeData get lightTheme => _build(Brightness.light);
}

/// Route transition used across the app: the new page fades in while sliding
/// up slightly and settling from 96% scale; the old page dims back.
class AuroraPageTransitionsBuilder extends PageTransitionsBuilder {
  const AuroraPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    final back = CurvedAnimation(parent: secondaryAnimation, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: Tween<double>(begin: 1, end: 0.6).animate(back),
      child: ScaleTransition(
        scale: Tween<double>(begin: 1, end: 0.97).animate(back),
        child: FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(begin: const Offset(0, 0.04), end: Offset.zero).animate(curved),
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1).animate(curved),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Frosted-glass surface. Same API as before, with a soft gradient rim and an
/// optional [onTap] that adds a press-scale effect.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final double blur;
  final double borderOpacity;
  final Color? tint;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool glow;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.borderRadius = AppTheme.radius,
    this.blur = 14.0,
    this.borderOpacity = 0.14,
    this.tint,
    this.onTap,
    this.onLongPress,
    this.glow = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(borderRadius);
    final baseTint = tint ?? (isDark ? Colors.white : Colors.white);

    Widget card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: (glow ? AppTheme.primaryBlue : Colors.black).withValues(alpha: glow ? 0.35 : (isDark ? 0.28 : 0.06)),
            blurRadius: glow ? 32 : 24,
            spreadRadius: glow ? -6 : -4,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding ?? const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isDark
                    ? [baseTint.withValues(alpha: 0.11), baseTint.withValues(alpha: 0.04)]
                    : [baseTint.withValues(alpha: 0.75), baseTint.withValues(alpha: 0.45)],
              ),
              border: Border.all(
                color: (isDark ? Colors.white : Colors.black).withValues(alpha: borderOpacity),
                width: 1.1,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );

    if (onTap != null || onLongPress != null) {
      card = PressableScale(
        onTap: onTap,
        onLongPress: onLongPress,
        child: card,
      );
    }
    if (margin != null) card = Padding(padding: margin!, child: card);
    return RepaintBoundary(child: card);
  }
}

/// Kept for compatibility: every screen that used the old radial background
/// now gets the animated aurora.
class RadialBackground extends StatelessWidget {
  final Widget child;
  final bool safeArea;

  const RadialBackground({super.key, required this.child, this.safeArea = true});

  @override
  Widget build(BuildContext context) {
    return AuroraBackground(
      child: safeArea ? SafeArea(child: child) : child,
    );
  }
}

/// Glass dialog with a glowing icon badge. Same API as before.
class PremiumDialog extends StatelessWidget {
  final String title;
  final Widget content;
  final List<Widget> actions;
  final IconData icon;

  const PremiumDialog({
    super.key,
    required this.title,
    required this.content,
    required this.actions,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: PopIn(
        child: GlassCard(
          padding: EdgeInsets.zero,
          borderRadius: 28,
          blur: 24,
          tint: AppTheme.surface,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
                  child: Column(
                    children: [
                      GlowIconBadge(icon: icon, size: 60),
                      const SizedBox(height: 16),
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleLarge,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                  child: content,
                ),
                if (actions.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: actions,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
