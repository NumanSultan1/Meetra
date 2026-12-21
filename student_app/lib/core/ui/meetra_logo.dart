import 'dart:math' as math;
import 'dart:ui' show PathMetric;
import 'package:flutter/material.dart';
import '../theme.dart';

/// The Meetra mark: two students side by side that together form an "M",
/// with a spark where they meet. Drawn in code so it stays crisp at any size
/// and can be animated (see [progress]).
class MeetraLogoMark extends StatelessWidget {
  final double size;

  /// 0..1 — draws the "M" stroke, then pops the heads and the spark.
  final double progress;

  /// Draw the rounded gradient tile behind the mark.
  final bool withTile;

  /// Colour of the mark itself (white on the tile, gradient when null and
  /// [withTile] is false).
  final Color? color;

  const MeetraLogoMark({
    super.key,
    this.size = 96,
    this.progress = 1,
    this.withTile = true,
    this.color,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _MeetraLogoPainter(progress: progress.clamp(0.0, 1.0), withTile: withTile, color: color),
      ),
    );
  }
}

class _MeetraLogoPainter extends CustomPainter {
  final double progress;
  final bool withTile;
  final Color? color;

  _MeetraLogoPainter({required this.progress, required this.withTile, this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 1024;
    canvas.save();
    canvas.scale(s);

    const full = Rect.fromLTWH(0, 0, 1024, 1024);
    if (withTile) {
      final tile = RRect.fromRectAndRadius(full, const Radius.circular(230));
      canvas.drawShadow(Path()..addRRect(tile), AppTheme.primaryBlue, 40, false);
      canvas.drawRRect(tile, Paint()..shader = AppTheme.brandGradient.createShader(full));
      canvas.drawRRect(
        tile,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0.76, -0.8),
            radius: 0.55,
            colors: [AppTheme.accentNeon.withValues(alpha: 0.65), AppTheme.accentNeon.withValues(alpha: 0)],
          ).createShader(full),
      );
      // Frosted glass sheen.
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(82, 61, 860, 471), const Radius.circular(184)),
        Paint()..color = Colors.white.withValues(alpha: 0.16),
      );
    }

    final markPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 104
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fillPaint = Paint();
    if (color != null || withTile) {
      markPaint.color = color ?? Colors.white;
      fillPaint.color = color ?? Colors.white;
    } else {
      final shader = AppTheme.brandGradient.createShader(const Rect.fromLTWH(250, 220, 524, 560));
      markPaint.shader = shader;
      fillPaint.shader = shader;
    }

    final path = Path()
      ..moveTo(292, 742)
      ..cubicTo(292, 540, 330, 440, 402, 440)
      ..cubicTo(474, 440, 512, 520, 512, 620)
      ..cubicTo(512, 520, 550, 440, 622, 440)
      ..cubicTo(694, 440, 732, 540, 732, 742);

    // Phase 1 (0 → 0.7): draw the stroke.
    final strokeT = (progress / 0.7).clamp(0.0, 1.0);
    if (strokeT > 0) {
      final metrics = path.computeMetrics().toList();
      final total = metrics.fold<double>(0, (sum, m) => sum + m.length);
      var remaining = total * Curves.easeInOutCubic.transform(strokeT);
      final partial = Path();
      for (final PathMetric m in metrics) {
        if (remaining <= 0) break;
        final len = math.min(remaining, m.length);
        partial.addPath(m.extractPath(0, len), Offset.zero);
        remaining -= len;
      }
      canvas.drawPath(partial, markPaint);
    }

    // Phase 2 (0.55 → 0.9): heads pop in with a little overshoot.
    final headT = ((progress - 0.55) / 0.35).clamp(0.0, 1.0);
    if (headT > 0) {
      final r = 64 * Curves.easeOutBack.transform(headT);
      canvas.drawCircle(const Offset(402, 300), r, fillPaint);
      canvas.drawCircle(const Offset(622, 300), r, fillPaint);
    }

    // Phase 3 (0.8 → 1): the spark where they meet.
    final sparkT = ((progress - 0.8) / 0.2).clamp(0.0, 1.0);
    if (sparkT > 0) {
      final k = Curves.easeOutBack.transform(sparkT);
      final spark = Path();
      const cx = 512.0, cy = 318.0;
      for (var i = 0; i < 8; i++) {
        final ang = math.pi / 4 * i - math.pi / 2;
        final rad = (i.isEven ? 46.0 : 11.0) * k;
        final p = Offset(cx + rad * math.cos(ang), cy + rad * math.sin(ang));
        if (i == 0) {
          spark.moveTo(p.dx, p.dy);
        } else {
          spark.lineTo(p.dx, p.dy);
        }
      }
      spark.close();
      canvas.drawPath(spark, Paint()..color = withTile ? AppTheme.accentNeon : AppTheme.accentNeon);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MeetraLogoPainter old) =>
      old.progress != progress || old.withTile != withTile || old.color != color;
}

/// "meetra" wordmark in the display font with a gradient fill.
class MeetraWordmark extends StatelessWidget {
  final double fontSize;
  const MeetraWordmark({super.key, this.fontSize = 34});

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => const LinearGradient(
        colors: [Colors.white, Color(0xFFCFC6FF), AppTheme.secondaryTeal],
      ).createShader(rect),
      child: Text(
        'meetra',
        style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontSize: fontSize,
              letterSpacing: -0.5,
              color: Colors.white,
            ),
      ),
    );
  }
}
