import 'package:flutter/material.dart';
import '../theme.dart';

/// Primary call-to-action: gradient fill, soft coloured glow and a press
/// squish (the "clay" half of the Aurora Glass style).
class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool isLoading;
  final Gradient gradient;
  final double height;
  final bool expand;

  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.isLoading = false,
    this.gradient = AppTheme.brandGradient,
    this.height = 56,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    final content = AnimatedSwitcher(
      duration: AppTheme.fast,
      child: isLoading
          ? const MeetraLoader.small(key: ValueKey('loading'))
          : Row(
              key: const ValueKey('label'),
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: Colors.white, size: 20),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.2,
                        ),
                  ),
                ),
              ],
            ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      child: PressableScale(
        onTap: enabled ? onPressed : null,
        child: AnimatedOpacity(
          duration: AppTheme.fast,
          opacity: enabled ? 1 : 0.55,
          child: Container(
            height: height,
            width: expand ? double.infinity : null,
            padding: const EdgeInsets.symmetric(horizontal: 22),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primaryBlue.withValues(alpha: enabled ? 0.45 : 0.1),
                  blurRadius: 24,
                  spreadRadius: -6,
                  offset: const Offset(0, 12),
                ),
                BoxShadow(
                  color: Colors.white.withValues(alpha: 0.12),
                  blurRadius: 0,
                  offset: const Offset(0, -1),
                ),
              ],
            ),
            child: content,
          ),
        ),
      ),
    );
  }
}

/// Round frosted icon button (top bars, call controls, etc).
class GlassIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final Color? color;
  final double size;
  final Widget? badge;

  const GlassIconButton({
    super.key,
    required this.icon,
    this.onPressed,
    this.tooltip,
    this.color,
    this.size = 44,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final button = PressableScale(
      onTap: onPressed,
      pressedScale: 0.9,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withValues(alpha: 0.08),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Icon(icon, size: size * 0.48, color: color ?? Theme.of(context).iconTheme.color),
      ),
    );
    final withBadge = badge == null
        ? button
        : Stack(clipBehavior: Clip.none, children: [button, Positioned(right: -2, top: -2, child: badge!)]);
    return tooltip == null ? withBadge : Tooltip(message: tooltip!, child: withBadge);
  }
}

/// Small red counter bubble that pops when the number changes.
class CountBadge extends StatelessWidget {
  final int count;
  const CountBadge({super.key, required this.count});

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return TweenAnimationBuilder<double>(
      key: ValueKey(count),
      tween: Tween(begin: 0.4, end: 1),
      duration: const Duration(milliseconds: 380),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: Container(
        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
        decoration: BoxDecoration(
          gradient: AppTheme.warmGradient,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.ink, width: 1.5),
        ),
        child: Text(
          count > 99 ? '99+' : '$count',
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

/// Circular avatar that shows the profile photo, or gradient initials when
/// there is no photo or it fails to load. Optional glowing ring.
class MeetraAvatar extends StatelessWidget {
  final String name;
  final String? imageUrl;
  final double radius;
  final bool ring;

  const MeetraAvatar({super.key, required this.name, this.imageUrl, this.radius = 24, this.ring = false});

  static String initialsOf(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.characters.first.toUpperCase();
    return (parts.first.characters.first + parts.last.characters.first).toUpperCase();
  }

  Gradient _gradientFor(String seed) {
    const palettes = [
      [AppTheme.primaryBlue, AppTheme.secondaryTeal],
      [AppTheme.accentNeon, AppTheme.primaryBlue],
      [Color(0xFF5B8CFF), Color(0xFF34D399)],
      [Color(0xFFFBBF24), AppTheme.accentNeon],
      [AppTheme.secondaryTeal, Color(0xFF5B8CFF)],
    ];
    final p = palettes[seed.hashCode.abs() % palettes.length];
    return LinearGradient(colors: p, begin: Alignment.topLeft, end: Alignment.bottomRight);
  }

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: _gradientFor(name)),
      child: Text(
        initialsOf(name),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: radius * 0.72),
      ),
    );

    final url = imageUrl ?? '';
    final Widget face = url.startsWith('https://')
        ? ClipOval(
            child: Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => fallback,
              loadingBuilder: (context, child, progress) => progress == null ? child : fallback,
            ),
          )
        : fallback;

    if (!ring) return face;
    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppTheme.brandGradient,
        boxShadow: [
          BoxShadow(color: AppTheme.primaryBlue.withValues(alpha: 0.4), blurRadius: 16, spreadRadius: -4),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(2),
        decoration: const BoxDecoration(shape: BoxShape.circle, color: AppTheme.ink),
        child: face,
      ),
    );
  }
}

/// Icon inside a glowing gradient circle.
class GlowIconBadge extends StatelessWidget {
  final IconData icon;
  final double size;
  final Gradient gradient;

  const GlowIconBadge({super.key, required this.icon, this.size = 52, this.gradient = AppTheme.brandGradient});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: gradient,
        boxShadow: [
          BoxShadow(color: AppTheme.primaryBlue.withValues(alpha: 0.5), blurRadius: 24, spreadRadius: -4),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.48),
    );
  }
}

/// Small pill label (subjects, semesters, statuses).
class TagChip extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const TagChip({super.key, required this.label, this.color = AppTheme.secondaryTeal, this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: color, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// Friendly empty state with a floating icon.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;

  const EmptyState({super.key, required this.icon, required this.title, this.message, this.action});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: FadeSlideIn(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingBob(child: GlowIconBadge(icon: icon, size: 76)),
              const SizedBox(height: 22),
              Text(title, style: text.titleLarge, textAlign: TextAlign.center),
              if (message != null) ...[
                const SizedBox(height: 8),
                Text(
                  message!,
                  style: text.bodyMedium?.copyWith(color: AppTheme.textMuted),
                  textAlign: TextAlign.center,
                ),
              ],
              if (action != null) ...[const SizedBox(height: 22), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a floating snackbar with an icon, coloured by [type].
void showMeetraSnack(BuildContext context, String message, {SnackType type = SnackType.info}) {
  final (IconData icon, Color color) = switch (type) {
    SnackType.success => (Icons.check_circle_rounded, AppTheme.success),
    SnackType.error => (Icons.error_rounded, AppTheme.danger),
    SnackType.warning => (Icons.warning_amber_rounded, AppTheme.warning),
    SnackType.info => (Icons.info_rounded, AppTheme.secondaryTeal),
  };
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    );
}

enum SnackType { info, success, warning, error }

/// Opens a frosted bottom sheet with the app's style.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: isScrollControlled,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: builder(ctx),
    ),
  );
}
