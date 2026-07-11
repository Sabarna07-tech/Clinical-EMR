import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';

import 'core/api_client.dart';
import 'core/auth_provider.dart';
import 'core/router.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env");

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) {
            final provider = AuthProvider();
            // A refresh that can't be recovered signs the admin out cleanly,
            // and the router's redirect (refreshListenable: authProvider)
            // routes back to /login instead of leaving broken screens up.
            sharedAuthHttpClient.onSessionExpired =
                provider.handleSessionExpired;
            return provider;
          },
        ),
      ],
      child: const AdminApp(),
    ),
  );
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    final authProvider = context.watch<AuthProvider>();
    
    if (authProvider.isLoading) {
      return const MaterialApp(
        home: Scaffold(
          body: Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final router = createRouter(authProvider);

    return MaterialApp.router(
      title: 'PulseDesk Admin',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      routerConfig: router,
    );
  }
}
