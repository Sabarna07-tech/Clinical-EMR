import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'l10n/app_localizations.dart';
import 'services/clinic_provider.dart';
import 'services/settings_service.dart';
import 'services/security_service.dart';
import 'services/backup_service.dart';
import 'screens/pin_lock_screen.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final isPinSet = await SecurityService.isPinSet();
  final initialLanguage = await SettingsService.getLocale();
  final initialThemeMode = await SettingsService.getThemeMode();
  
  // Trigger backup silently if enabled and hasn't run today
  await BackupService.triggerDailyBackupIfNeeded();

  runApp(ClinicApp(isPinSet: isPinSet, initialLanguage: initialLanguage, initialThemeMode: initialThemeMode));
}

class ClinicApp extends StatelessWidget {
  final bool isPinSet;
  final String initialLanguage;
  final ThemeMode initialThemeMode;

  const ClinicApp({super.key, required this.isPinSet, required this.initialLanguage, this.initialThemeMode = ThemeMode.system});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => ClinicProvider(initialLanguageCode: initialLanguage, initialThemeMode: initialThemeMode))],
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
            home: isPinSet
                ? const PinLockScreen()
                : const PinLockScreen(isSettingPin: true),
          );
        }
      ),
    );
  }
}
