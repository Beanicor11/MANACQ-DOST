import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:jeepnear/config/admin_web_config.dart';
import 'package:jeepnear/services/jeepnear_repository.dart';
import 'package:jeepnear/theme/app_colors.dart';
import 'package:url_launcher/url_launcher.dart';

/// Shown when an Administrator signs in on the mobile app.
/// Mirrors the Security Agency Management System flow: Administrators use the
/// dedicated Web Portal to monitor user accounts, units, drivers, and routes.
class AdminWebNoticeScreen extends StatelessWidget {
  const AdminWebNoticeScreen({super.key});

  Future<void> _openWebPortal(BuildContext context) async {
    final configured = AdminWebConfig.adminPortalUrl;
    final Uri uri;
    if (kIsWeb &&
        configured == 'http://localhost:8080/admin/dashboard.html') {
      uri = Uri.base.resolve('admin/dashboard.html');
    } else {
      uri = Uri.parse(configured);
    }
    final ok = await launchUrl(
      uri,
      mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
      webOnlyWindowName: kIsWeb ? '_self' : null,
    );
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open $uri')),
      );
    }
  }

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
              constraints: const BoxConstraints(maxWidth: 420),
              padding: const EdgeInsets.all(28),
              decoration: AppColors.card(context: context, radius: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: AppColors.info.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.info.withValues(alpha: 0.25),
                      ),
                    ),
                    child: const Icon(
                      Icons.admin_panel_settings_rounded,
                      color: AppColors.info,
                      size: 38,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Administrator Web Portal',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.text,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Administrator accounts monitor user accounts, jeepney units, drivers, and Bacolod City routes from the JeepNear Web Portal.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.textMuted,
                      fontSize: 14,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () => _openWebPortal(context),
                      icon: const Icon(Icons.open_in_browser_rounded),
                      label: const Text('Open Admin Web Portal'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: () => JeepNearRepository.instance.signOut(),
                      child: const Text('Sign Out'),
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
