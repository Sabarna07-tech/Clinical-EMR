import 'package:flutter/material.dart';
import '../models/patient.dart';
import '../services/database_helper.dart';
import '../services/settings_service.dart';

class ClinicProvider with ChangeNotifier {
  List<Patient> _patients = [];
  List<Patient> _searchResults = [];
  bool _isLoading = false;
  Locale _locale = const Locale('en');
  ThemeMode _themeMode = ThemeMode.system;

  List<Patient> get patients => _patients;
  List<Patient> get searchResults => _searchResults;
  bool get isLoading => _isLoading;
  Locale get locale => _locale;
  ThemeMode get themeMode => _themeMode;

  ClinicProvider({String initialLanguageCode = 'en', ThemeMode initialThemeMode = ThemeMode.system}) {
    _locale = Locale(initialLanguageCode);
    _themeMode = initialThemeMode;
    loadPatients();
  }

  Future<void> changeThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    await SettingsService.setThemeMode(mode);
    notifyListeners();
  }

  Future<void> changeLocale(String languageCode) async {
    _locale = Locale(languageCode);
    await SettingsService.setLocale(languageCode);
    notifyListeners();
  }

  Future<void> loadPatients() async {
    _isLoading = true;
    notifyListeners();

    _patients = await DatabaseHelper.instance.getAllPatients();
    _searchResults = _patients;

    _isLoading = false;
    notifyListeners();
  }

  Future<void> searchPatients(String query) async {
    if (query.isEmpty) {
      _searchResults = _patients;
    } else {
      _searchResults = await DatabaseHelper.instance.searchPatients(query);
    }
    notifyListeners();
  }

  Future<void> addPatient(Patient patient) async {
    await DatabaseHelper.instance.insertPatient(patient);
    await loadPatients();
  }

  Future<void> updatePatient(Patient patient) async {
    await DatabaseHelper.instance.updatePatient(patient);
    await loadPatients();
  }
}
