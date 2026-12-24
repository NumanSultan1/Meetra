import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';

/// Slowly drifting aurora colour fields painted behind the glass UI.
///
/// Painted with radial gradients (no blur filters), so it is cheap enough to
/// run behind every screen. Motion stops automatically when the platform asks
/// for reduced motion or when the route is covered (TickerMode).
class AuroraBackground extends StatefulWidget {
  final Widget child;

  /// Multiplier for blob brightness (0..1.5). Lower it on busy screens.
  final double intensity;

  const AuroraBackground({super.key, required this.child, this.intensity = 1});

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(seconds: 24));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (reduceMotion) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: isDark
              ? const [AppTheme.ink, AppTheme.inkSoft, AppTheme.ink]
              : const [Color(0xFFF3F1FF), Color(0xFFE8F6FF), Color(0xFFF7EEFF)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _AuroraPainter(
                  animation: _controller,
                  isDark: isDark,
                  intensity: widget.intensity,
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: RepaintBoundary(child: CustomPaint(painter: _DotGridPainter(isDark: isDark))),
          ),
          widget.child,
        ],
      ),
    );
  }
}

class _Blob {
  final Color color;
  final Offset anchor; // relative (0..1)
  final Offset drift; // relative amplitude
  final double radius; // relative to shortest side
  final double phase;
  const _Blob(this.color, this.anchor, this.drift, this.radius, this.phase);
}

class _AuroraPainter extends CustomPainter {
  final Animation<double> animation;
  final bool isDark;
  final double intensity;

  _AuroraPainter({required this.animation, required this.isDark, required this.intensity})
      : super(repaint: animation);

  static const _blobs = [
    _Blob(AppTheme.primaryBlue, Offset(0.15, 0.12), Offset(0.10, 0.06), 0.95, 0.0),
    _Blob(AppTheme.secondaryTeal, Offset(0.90, 0.30), Offset(0.08, 0.10), 0.80, 1.7),
    _Blob(AppTheme.accentNeon, Offset(0.25, 0.85), Offset(0.12, 0.05), 0.85, 3.1),
    _Blob(Color(0xFF5B8CFF), Offset(0.80, 0.95), Offset(0.06, 0.08), 0.70, 4.4),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final t = animation.value * 2 * math.pi;
    final shortest = size.shortestSide;
    final strength = (isDark ? 0.34 : 0.22) * intensity;

    for (final b in _blobs) {
      final center = Offset(
        (b.anchor.dx + math.sin(t + b.phase) * b.drift.dx) * size.width,
        (b.anchor.dy + math.cos(t * 0.8 + b.phase) * b.drift.dy) * size.height,
      );
      final r = b.radius * shortest * (1 + 0.08 * math.sin(t * 1.3 + b.phase));
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            b.color.withValues(alpha: strength),
            b.color.withValues(alpha: strength * 0.35),
            b.color.withValues(alpha: 0),
          ],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: center, radius: r));
      canvas.drawCircle(center, r, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter old) =>
      old.isDark != isDark || old.intensity != intensity;
}

/// Faint static dot grid that gives the glass something to refract.
class _DotGridPainter extends CustomPainter {
  final bool isDark;
  const _DotGridPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = (isDark ? Colors.white : Colors.black).withValues(alpha: 0.035);
    const gap = 28.0;
    for (double y = gap / 2; y < size.height; y += gap) {
      for (double x = gap / 2; x < size.width; x += gap) {
        canvas.drawCircle(Offset(x, y), 0.9, dot);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DotGridPainter old) => old.isDark != isDark;
}
