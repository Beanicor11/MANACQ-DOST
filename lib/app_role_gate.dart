import 'package:flutter/material.dart';
import 'package:jeepnear/admin_web_notice.dart';
import 'package:jeepnear/commuter/commuter_home.dart';
import 'package:jeepnear/driver/driver_home.dart';
import 'package:jeepnear/services/jeepnear_repository.dart';
import 'package:jeepnear/theme/app_colors.dart';

/// Routes signed-in users based on their role, following the
/// Security Agency Management System role-gate pattern:
///   admin    -> AdminWebNoticeScreen (web portal only)
///   driver   -> DriverHomePage (mobile driver module)
///   commuter -> CommuterHomePage (mobile commuter app)
///   inactive -> DisabledAccountScreen
class AppRoleGate extends StatelessWidget {
  const AppRoleGate({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = JeepNearRepository.instance;
    final profile = repo.currentProfile;

    if (profile == null) {
      return const _NoticeCardScreen(
        icon: Icons.warning_amber_rounded,
        iconColor: AppColors.warning,
        title: 'Account not found',
        message:
            'Your account profile could not be loaded. Please contact your JeepNear administrator.',
        buttonLabel: 'Back to Login',
      );
    }

    if (!profile.active) {
      return const _NoticeCardScreen(
        icon: Icons.block_rounded,
        iconColor: AppColors.danger,
        title: 'Account Deactivated',
        message:
            'Your account has been disabled by the administrator. Please contact support to restore access.',
        buttonLabel: 'Sign Out',
      );
    }

    switch (profile.role) {
      case 'admin':
        return const AdminWebNoticeScreen();
      case 'driver':
        return const DriverHomePage();
      case 'commuter':
      default:
        return const CommuterHomePage();
    }
  }
}

class _NoticeCardScreen extends StatelessWidget {
  const _NoticeCardScreen({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.message,
    required this.buttonLabel,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String message;
  final String buttonLabel;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.scaffold,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 400),
              padding: const EdgeInsets.all(28),
              decoration: AppColors.card(context: context, radius: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: iconColor, size: 52),
                  const SizedBox(height: 16),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.text,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    message,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: c.textMuted, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => JeepNearRepository.instance.signOut(),
                      child: Text(buttonLabel),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
