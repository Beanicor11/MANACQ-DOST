import 'package:flutter/material.dart';
import 'package:jeepnear/app_role_gate.dart';
import 'package:jeepnear/login.dart';
import 'package:jeepnear/services/jeepnear_repository.dart';
import 'package:jeepnear/supabase_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  bool _waitingForLoginExit = false;

  @override
  void initState() {
    super.initState();
    if (SupabaseConfig.isConfigured) {
      final session = Supabase.instance.client.auth.currentSession;
      if (session != null && JeepNearRepository.instance.currentProfile == null) {
        JeepNearRepository.instance.loadSupabaseProfileAndData(session.user.id);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final repo = JeepNearRepository.instance;
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        if (repo.isAuthenticated && !_waitingForLoginExit) {
          return const AppRoleGate();
        }
        return LoginScreen(
          onStartExitAnimation: () {
            if (mounted && !_waitingForLoginExit) {
              setState(() => _waitingForLoginExit = true);
            }
          },
          onExitAnimationComplete: () {
            if (mounted && _waitingForLoginExit) {
              setState(() => _waitingForLoginExit = false);
            }
          },
        );
      },
    );
  }
}
