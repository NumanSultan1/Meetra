import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../theme.dart';

/// Meetra's loading indicator: two gradient arcs orbiting in opposite
/// directions around a breathing core. Replaces CircularProgressIndicator.
class MeetraLoader extends StatefulWidget {
  final double size;
  final String? label;

  /// Plain white version for use inside coloured buttons.
  final bool onColor;

  const MeetraLoader({super.key, this.size = 44, this.label, this.onColor = false});

  /// Small inline spinner for buttons.
  const MeetraLoader.small({super.key, this.onColor = true})
      : size = 22,
        label = null;

  @override
  State<MeetraLoader> createState() => _MeetraLoaderState();
}

class _MeetraLoaderState extends State<MeetraLoader> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loader = SizedBox.square(
      dimension: widget.size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => CustomPaint(
          painter: _OrbitPainter(t: _c.value, onColor: widget.onColor),
        ),
      ),
    );
    if (widget.label == null) {
      return Semantics(label: 'Loading', child: loader);
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        loader,
        const SizedBox(height: 14),
        Text(
          widget.label!,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.textMuted),
        ),
      ],
    );
  }
}

class _OrbitPainter extends CustomPainter {
  final double t;
  final bool onColor;
  _OrbitPainter({required this.t, required this.onColor});

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2;
    final stroke = math.max(2.0, r * 0.16);
    final rect = Rect.fromCircle(center: c, radius: r - stroke / 2);
    final inner = Rect.fromCircle(center: c, radius: r * 0.58);

    final outer = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final innerPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke * 0.8
      ..strokeCap = StrokeCap.round;

    if (onColor) {
      outer.color = Colors.white;
      innerPaint.color = Colors.white.withValues(alpha: 0.6);
    } else {
      outer.shader = SweepGradient(
        colors: const [Color(0x007C5CFF), AppTheme.primaryBlue, AppTheme.secondaryTeal],
        transform: GradientRotation(t * 2 * math.pi),
      ).createShader(rect);
      innerPaint.shader = SweepGradient(
        colors: const [Color(0x00FF5CA8), AppTheme.accentNeon],
        transform: GradientRotation(-t * 2 * math.pi * 1.4),
      ).createShader(inner);
    }

    final sweep = math.pi * (0.9 + 0.5 * math.sin(t * 2 * math.pi));
    canvas.drawArc(rect, t * 2 * math.pi, sweep, false, outer);
    canvas.drawArc(inner, -t * 2 * math.pi * 1.4, math.pi * 0.9, false, innerPaint);

    // Breathing core.
    final pulse = 0.18 + 0.06 * math.sin(t * 4 * math.pi);
    canvas.drawCircle(
      c,
      r * pulse,
      Paint()..color = onColor ? Colors.white : AppTheme.secondaryTeal.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant _OrbitPainter old) => old.t != t || old.onColor != onColor;
}

/// Full-area centered loader, optionally with a caption.
class MeetraLoadingView extends StatelessWidget {
  final String? label;
  const MeetraLoadingView({super.key, this.label});

  @override
  Widget build(BuildContext context) {
    return Center(child: MeetraLoader(size: 52, label: label));
  }
}

/// Dims its child and shows a glass loading card while [isLoading].
class LoadingOverlay extends StatelessWidget {
  final bool isLoading;
  final Widget child;
  final String? label;

  const LoadingOverlay({super.key, required this.isLoading, required this.child, this.label});

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        child,
        IgnorePointer(
          ignoring: !isLoading,
          child: AnimatedOpacity(
            opacity: isLoading ? 1 : 0,
            duration: AppTheme.medium,
            child: Container(
              color: AppTheme.ink.withValues(alpha: 0.55),
              alignment: Alignment.center,
              child: GlassCard(
                padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                child: MeetraLoader(size: 48, label: label),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
