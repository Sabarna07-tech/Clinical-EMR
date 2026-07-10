import 'package:clinic_ui_widgets/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/api_client.dart';
import 'providers/ambulance_provider.dart';
import 'providers/patient_auth_provider.dart';
import 'providers/patient_dashboard_provider.dart';
import 'screens/main_shell.dart';
import 'screens/patient_login_screen.dart';
import 'services/api_patient_auth_repository.dart';
import 'services/api_patient_repository.dart';
import 'services/mock_patient_repository.dart';

void main() {
  runApp(const PatientApp());
}

class PatientApp extends StatelessWidget {
  const PatientApp({super.key, this.repository, this.authRepository});

  final MockPatientRepository? repository;

  /// Injectable seam for tests (defaults to the real API-backed
  /// implementation, so production behavior is unchanged).
  final ApiPatientAuthRepository? authRepository;

  @override
  Widget build(BuildContext context) {
    final resolvedRepository = repository ?? ApiPatientRepository();

    return MultiProvider(
      providers: [
        Provider<MockPatientRepository>(create: (_) => resolvedRepository),
        ChangeNotifierProvider<PatientAuthProvider>(
          create: (context) {
            final authProvider = PatientAuthProvider(
              repository: context.read<MockPatientRepository>(),
              authRepository: authRepository ?? ApiPatientAuthRepository(),
            );
            // A refresh that can't be recovered signs the user out cleanly and
            // _PatientAppRoot routes back to the login screen.
            sharedAuthHttpClient.onSessionExpired =
                authProvider.handleSessionExpired;
            return authProvider;
          },
        ),
        ChangeNotifierProvider<PatientDashboardProvider>(
          create: (context) => PatientDashboardProvider(
            repository: context.read<MockPatientRepository>(),
            authProvider: context.read<PatientAuthProvider>(),
          ),
        ),
        ChangeNotifierProvider<AmbulanceProvider>(
          create: (_) => AmbulanceProvider(),
        ),
      ],
      child: MaterialApp(
        title: 'PulseDesk Patient',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        themeMode: ThemeMode.system,
        home: const _PatientAppRoot(),
      ),
    );
  }
}

class _PatientAppRoot extends StatelessWidget {
  const _PatientAppRoot();

  @override
  Widget build(BuildContext context) {
    return Consumer2<PatientAuthProvider, PatientDashboardProvider>(
      builder: (context, authProvider, dashboardProvider, _) {
        if (!authProvider.isHydrated) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        final currentPatientId = authProvider.currentPatientId;
        if (currentPatientId == null || currentPatientId.isEmpty) {
          dashboardProvider.clearSession(notify: false);
          return const PatientLoginScreen();
        }

        final currentDashboardPatientId = dashboardProvider.patient?.patientId;
        if (currentDashboardPatientId != currentPatientId &&
            !dashboardProvider.isLoading) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) {
              context.read<PatientDashboardProvider>().loadDashboard();
            }
          });
        }

        return const MainShell();
      },
    );
  }
}
