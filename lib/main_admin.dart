import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/supabase_config.dart';
import 'models/app_role.dart';
import 'screens/admin_screens/administrator_dashboard.dart';
import 'screens/auth_screens/management_login_page.dart';
import 'services/role_service.dart';
import 'theme/admin_portal_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey, // ignore: deprecated_member_use
  );
  runApp(const SamalNavAdminApp());
}

class SamalNavAdminApp extends StatelessWidget {
  const SamalNavAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    final fieldBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AdminPortalTheme.border),
    );
    return MaterialApp(
      title: 'Samal Nav Administrator',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: AdminPortalTheme.blue),
        scaffoldBackgroundColor: AdminPortalTheme.background,
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF4F7FD),
          border: fieldBorder,
          enabledBorder: fieldBorder,
        ),
      ),
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => const _AdministratorSession(),
      ),
    );
  }
}

class _AdministratorSession extends StatefulWidget {
  const _AdministratorSession();

  @override
  State<_AdministratorSession> createState() => _AdministratorSessionState();
}

class _AdministratorSessionState extends State<_AdministratorSession> {
  late final Future<AppRole?> _role = RoleService.fetchAdministratorPortalRole();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<AppRole?>(
      future: _role,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.data == null) {
          return const ManagementLoginPage(administratorPortal: true);
        }
        return const AdministratorDashboard(
          includeReports: false,
          webPortal: true,
        );
      },
    );
  }
}
