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

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  }

  final isPinSet = await SecurityService.isPinSet();
  final initialLanguage = await SettingsService.getLocale();
  
  // Trigger backup silently if enabled and hasn't run today
  await BackupService.triggerDailyBackupIfNeeded();

  runApp(ClinicApp(isPinSet: isPinSet, initialLanguage: initialLanguage));
}

class ClinicApp extends StatelessWidget {
  final bool isPinSet;
  final String initialLanguage;

  const ClinicApp({Key? key, required this.isPinSet, required this.initialLanguage}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [ChangeNotifierProvider(create: (_) => ClinicProvider(initialLanguageCode: initialLanguage))],
      child: Builder(
        builder: (context) {
          final locale = context.watch<ClinicProvider>().locale;
          return MaterialApp(
            title: 'Clinic EMR',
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
            theme: ThemeData(
              primarySwatch: Colors.teal,
          primaryColor: Colors.teal,
          scaffoldBackgroundColor: const Color(0xFFF5F7FA),
          appBarTheme: const AppBarTheme(
            elevation: 0,
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
            centerTitle: true,
          ),
          floatingActionButtonTheme: const FloatingActionButtonThemeData(
            backgroundColor: Colors.teal,
            foregroundColor: Colors.white,
          ),
        ),
        home: isPinSet
            ? const PinLockScreen()
            : const PinLockScreen(isSettingPin: true),
          );
        }
      ),
    );
  }
}
