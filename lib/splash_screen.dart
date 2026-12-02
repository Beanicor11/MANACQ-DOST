import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:jeepnear/auth_gate.dart';
import 'package:jeepnear/theme/app_colors.dart';

/// Blue transit-themed splash screen with transparent map overlay,
/// background-free jeepney, loading progress, and drive-off exhaust smoke.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _progressController;
  late final AnimationController _driveController;
  bool _barHidden = false;
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1900),
    );
    _driveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    );

    _progressController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        setState(() => _barHidden = true);
        Future.delayed(const Duration(milliseconds: 180), () {
          if (mounted) _driveController.forward();
        });
      }
    });

    _driveController.addStatusListener((status) {
      if (status == AnimationStatus.completed && mounted) {
        _goToLogin();
      }
    });

    _progressController.forward();
  }

  @override
  void dispose() {
    _progressController.dispose();
    _driveController.dispose();
    super.dispose();
  }

  void _goToLogin() {
    if (_navigated || !mounted) return;
    _navigated = true;
    unawaited(
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const AuthGate()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _goToLogin,
      child: Scaffold(
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF1D64E8), AppColors.primaryDark],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              const CustomPaint(painter: _MapLinesPainter()),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 28,
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 16),
                      AnimatedOpacity(
                        opacity: _barHidden ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 180),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CircleAvatar(
                                radius: 4,
                                backgroundColor: Color(0xFFFACC15),
                              ),
                              SizedBox(width: 8),
                              Text(
                                'PHILIPPINE SMART TRANSIT',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      // Animated background-free Jeepney + exhaust smoke when driving off
                      AnimatedBuilder(
                        animation: Listenable.merge([
                          _progressController,
                          _driveController,
                        ]),
                        builder: (context, _) {
                          final driveT =
                              Curves.easeInCubic.transform(_driveController.value);
                          final dx = driveT * (screenWidth * 0.85 + 140);
                          // Subtle engine idle bounce while loading & driving
                          final idleBounce = math.sin(
                                (_progressController.value * 18 +
                                        _driveController.value * 12) *
                                    math.pi,
                              ) *
                              1.8;

                          return Transform.translate(
                            offset: Offset(dx, idleBounce),
                            child: SizedBox(
                              width: 240,
                              height: 100,
                              child: Stack(
                                alignment: Alignment.center,
                                clipBehavior: Clip.none,
                                children: [
                                  if (_driveController.value > 0)
                                    Positioned(
                                      left: 0,
                                      bottom: 12,
                                      child: CustomPaint(
                                        size: const Size(86, 56),
                                        painter: _ExhaustSmokePainter(
                                          progress: _driveController.value,
                                        ),
                                      ),
                                    ),
                                  Image.asset(
                                    'assets/images/jeepney_icon.png',
                                    width: 155,
                                    height: 82,
                                    fit: BoxFit.contain,
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      AnimatedOpacity(
                        opacity: _barHidden ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 180),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            RichText(
                              text: const TextSpan(
                                style: TextStyle(
                                  fontSize: 38,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.5,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'Jeep',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                  TextSpan(
                                    text: 'Near',
                                    style: TextStyle(color: Color(0xFFFACC15)),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                            const Text(
                              'Real-time jeepney routes, live seat\navailability, and effortless rides.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: Colors.white70,
                                fontSize: 14.5,
                                height: 1.45,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      AnimatedOpacity(
                        opacity: _barHidden ? 0.0 : 1.0,
                        duration: const Duration(milliseconds: 180),
                        child: SizedBox(
                          width: 210,
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(999),
                            child: AnimatedBuilder(
                              animation: _progressController,
                              builder: (context, _) => LinearProgressIndicator(
                                value: _progressController.value,
                                minHeight: 5,
                                backgroundColor:
                                    Colors.white.withValues(alpha: 0.22),
                                valueColor: const AlwaysStoppedAnimation<Color>(
                                  Color(0xFFFACC15),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExhaustSmokePainter extends CustomPainter {
  const _ExhaustSmokePainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    // Draw 5 trailing exhaust puffs drifting left & upward as the jeep accelerates
    for (int i = 0; i < 5; i++) {
      final localT = ((progress * 1.4) - (i * 0.14)).clamp(0.0, 1.0);
      if (localT <= 0) continue;

      final alpha = (1.0 - localT) * 0.65;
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
  bool shouldRepaint(covariant _ExhaustSmokePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _MapLinesPainter extends CustomPainter {
  const _MapLinesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..strokeWidth = 1.4
      ..style = PaintingStyle.stroke;

    final w = size.width;
    final h = size.height;

    canvas.drawLine(Offset(w * 0.18, 0), Offset(w * 0.06, h), linePaint);
    canvas.drawLine(Offset(w * 0.48, 0), Offset(w * 0.62, h), linePaint);
    canvas.drawLine(Offset(w * 0.82, 0), Offset(w * 0.72, h), linePaint);

    canvas.drawLine(Offset(0, h * 0.20), Offset(w, h * 0.14), linePaint);
    canvas.drawLine(Offset(0, h * 0.45), Offset(w, h * 0.52), linePaint);
    canvas.drawLine(Offset(0, h * 0.72), Offset(w, h * 0.65), linePaint);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.04, h * 0.22, w * 0.22, h * 0.09),
        const Radius.circular(10),
      ),
      linePaint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.68, h * 0.24, w * 0.24, h * 0.09),
        const Radius.circular(10),
      ),
      linePaint,
    );
    canvas.drawCircle(Offset(w * 0.34, h * 0.10), 28, linePaint);
    canvas.drawCircle(Offset(w * 0.34, h * 0.10), 14, linePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
