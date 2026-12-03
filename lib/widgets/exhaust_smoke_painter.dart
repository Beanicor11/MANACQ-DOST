import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Draws trailing white exhaust smoke puffs behind a moving jeepney.
class ExhaustSmokePainter extends CustomPainter {
  const ExhaustSmokePainter({
    required this.progress,
    this.intensity = 1.0,
    this.repeat = false,
  });

  final double progress;
  final double intensity;
  final bool repeat;

  @override
  void paint(Canvas canvas, Size size) {
    if (intensity <= 0) return;

    for (int i = 0; i < 5; i++) {
      final double localT = repeat
          ? (progress + (i * 0.2)) % 1.0
          : ((progress * 1.4) - (i * 0.14)).clamp(0.0, 1.0);
      if (localT <= 0) continue;

      final alpha = (1.0 - localT) * 0.65 * intensity;
      final radius = 5.0 + localT * 14.0;
      final x = size.width - 14 - (localT * 62.0) - (i * 4.0);
      final y = size.height - 10 - (localT * 26.0) - math.sin(localT * 4) * 3;

      final paint = Paint()
        ..color = Colors.white.withValues(alpha: alpha)
        ..style = PaintingStyle.fill;
      canvas.drawCircle(Offset(x, y), radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant ExhaustSmokePainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.intensity != intensity ||
      oldDelegate.repeat != repeat;
}
