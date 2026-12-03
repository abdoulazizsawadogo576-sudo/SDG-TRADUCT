import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../providers/admin_session_provider.dart';
import '../../providers/app_services.dart';
import 'admin_login_screen.dart';
import 'admin_setup_screen.dart';
import 'dashboard_screen.dart';

/// Point d'entrée de l'espace administrateur.
class AdminGate extends StatefulWidget {
  const AdminGate({super.key});

  @override
  State<AdminGate> createState() => _AdminGateState();
}

class _AdminGateState extends State<AdminGate> {
  late Future<bool> _configured =
      context.read<AppServices>().adminAuth.isConfigured();

  void _refresh() => setState(() {
        _configured = context.read<AppServices>().adminAuth.isConfigured();
      });

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AdminSessionProvider>();
    if (session.unlocked) return const DashboardScreen();
    return FutureBuilder<bool>(
      future: _configured,
      builder: (context, snap) {
        if (!snap.hasData) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        return snap.data!
            ? AdminLoginScreen(onPasswordReset: _refresh)
            : AdminSetupScreen(onDone: _refresh);
      },
    );
  }
}
