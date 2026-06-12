import 'package:flutter/material.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/settings_service.dart';

class ClinicProvider with ChangeNotifier {
  List<Patient> _patients = [];
  List<Patient> _searchResults = [];
  bool _isLoading = false;
  bool _isDisposed = false;
  Locale _locale = const Locale('en');
  ThemeMode _themeMode = ThemeMode.system;

  List<Patient> get patients => _patients;
  List<Patient> get searchResults => _searchResults;
  bool get isLoading => _isLoading;
  Locale get locale => _locale;
  ThemeMode get themeMode => _themeMode;

  ClinicProvider({
    String initialLanguageCode = 'en',
    ThemeMode initialThemeMode = ThemeMode.system,
    bool loadInitialPatients = true,
  }) {
    _locale = Locale(initialLanguageCode);
    _themeMode = initialThemeMode;
    if (loadInitialPatients) {
      loadPatients();
    }
  }

  Future<void> changeThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await SettingsService.setThemeMode(mode);
    _notifyIfActive();
  }

  Future<void> changeLocale(String languageCode) async {
    _locale = Locale(languageCode);
    await SettingsService.setLocale(languageCode);
    _notifyIfActive();
  }

  Future<void> loadPatients() async {
    _isLoading = true;
    _notifyIfActive();

    _patients = await DatabaseHelper.instance.getAllPatients();
    _searchResults = _patients;

    _isLoading = false;
    _notifyIfActive();
  }

  Future<void> searchPatients(String query) async {
    if (query.isEmpty) {
      _searchResults = _patients;
    } else {
      _searchResults = await DatabaseHelper.instance.searchPatients(query);
    }
    _notifyIfActive();
  }

  Future<void> addPatient(Patient patient) async {
    await DatabaseHelper.instance.insertPatient(patient);
    await loadPatients();
  }

  Future<void> updatePatient(Patient patient) async {
    await DatabaseHelper.instance.updatePatient(patient);
    await loadPatients();
  }

  void _notifyIfActive() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
