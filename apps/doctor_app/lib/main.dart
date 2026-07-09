import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';
import 'core/auth_http_client.dart';
import 'providers/auth_provider.dart';
import 'providers/appointment_provider.dart';
import 'providers/prescription_language_provider.dart';
import 'services/clinic_provider.dart';
import 'services/api_appointment_repository.dart';
import 'services/settings_service.dart';
import 'services/security_service.dart';
import 'services/backup_service.dart';
import 'screens/pin_lock_screen.dart';
import 'screens/welcome_screen.dart';
import 'package:clinic_ui_widgets/theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await dotenv.load(fileName: ".env");

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final isPinSet = await SecurityService.isPinSet();
  final initialLanguage = await SettingsService.getLocale();
  final initialThemeMode = await SettingsService.getThemeMode();

  // Trigger backup silently if enabled and hasn't run today
  await BackupService.triggerDailyBackupIfNeeded();

  runApp(
    ClinicApp(
      isPinSet: isPinSet,
      initialLanguage: initialLanguage,
      initialThemeMode: initialThemeMode,
    ),
  );
}

class ClinicApp extends StatelessWidget {
  final bool isPinSet;
  final String initialLanguage;
  final ThemeMode initialThemeMode;
  final AuthProvider? authProvider;
  final bool loadInitialPatients;

  const ClinicApp({
    super.key,
    required this.isPinSet,
    required this.initialLanguage,
    this.initialThemeMode = ThemeMode.system,
    this.authProvider,
    this.loadInitialPatients = true,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(
          create: (_) => ClinicProvider(
            initialLanguageCode: initialLanguage,
            initialThemeMode: initialThemeMode,
            loadInitialPatients: loadInitialPatients,
          ),
        ),
        if (authProvider != null)
          ChangeNotifierProvider<AuthProvider>.value(value: authProvider!)
        else
          ChangeNotifierProvider(
            create: (_) {
              final provider = AuthProvider();
              // A refresh that can't be recovered signs the doctor out cleanly,
              // and the root widget routes back to the login screen.
              sharedAuthHttpClient.onSessionExpired =
                  provider.handleSessionExpired;
              return provider;
            },
          ),
        ChangeNotifierProxyProvider<AuthProvider, AppointmentProvider>(
          create: (_) =>
              AppointmentProvider(repository: ApiAppointmentRepository()),
          update: (_, auth, appointmentProvider) {
            final provider =
                appointmentProvider ??
                AppointmentProvider(repository: ApiAppointmentRepository());
            provider.updateSession(
              doctorId: auth.currentUser?.id,
              clinicId: auth.currentUser?.clinicId,
            );
            return provider;
          },
        ),
        ChangeNotifierProvider(create: (_) => PrescriptionLanguageProvider()),
      ],
      child: Builder(
        builder: (context) {
          final locale = context.watch<ClinicProvider>().locale;
          final themeMode = context.watch<ClinicProvider>().themeMode;
          return MaterialApp(
            title: 'PulseDesk',
            debugShowCheckedModeBanner: false,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [
              Locale('en'), // English
              Locale('hi'), // Hindi
              Locale('bn'), // Bengali
            ],
            locale: locale,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            home: _AppEntry(isPinSet: isPinSet),
          );
        },
      ),
    );
  }
}

class _AppEntry extends StatelessWidget {
  const _AppEntry({required this.isPinSet});

  final bool isPinSet;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (!auth.isHydrated) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (!auth.isAuthenticated) {
      return const WelcomeScreen();
    }

    return isPinSet
        ? const PinLockScreen()
        : const PinLockScreen(isSettingPin: true);
  }
}
