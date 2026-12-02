import 'package:flutter/material.dart';

class AppColors {
  AppColors._({
    required this.scaffold,
    required this.surface,
    required this.surfaceAlt,
    required this.border,
    required this.text,
    required this.textMuted,
  });

  final Color scaffold;
  final Color surface;
  final Color surfaceAlt;
  final Color border;
  final Color text;
  final Color textMuted;

  static const Color primary = Color(0xFF155EEF);
  static const Color primaryDark = Color(0xFF0E44B3);
  static const Color accent = Color(0xFFEAB308);
  static const Color success = Color(0xFF16A34A);
  static const Color warning = Color(0xFFEA580C);
  static const Color danger = Color(0xFFDC2626);
  static const Color info = Color(0xFF0284C7);

  static final AppColors _light = AppColors._(
    scaffold: const Color(0xFFF3F6FC),
    surface: Colors.white,
    surfaceAlt: const Color(0xFFEBF1FC),
    border: const Color(0xFFD6E1F5),
    text: const Color(0xFF0F172A),
    textMuted: const Color(0xFF475569),
  );

  static final AppColors _dark = AppColors._(
    scaffold: const Color(0xFF0A1224),
    surface: const Color(0xFF111C33),
    surfaceAlt: const Color(0xFF182644),
    border: const Color(0xFF263B66),
    text: const Color(0xFFF1F5F9),
    textMuted: const Color(0xFF94A3B8),
  );

  static AppColors of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return isDark ? _dark : _light;
  }

  static BoxDecoration card({
    required BuildContext context,
    double radius = 16,
  }) {
    final c = of(context);
    return BoxDecoration(
      color: c.surface,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: c.border),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.04),
          blurRadius: 12,
          offset: const Offset(0, 4),
        ),
      ],
    );
  }
}
