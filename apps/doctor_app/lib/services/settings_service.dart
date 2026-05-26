import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class SettingsService {
  // Profile Keys
  static const String _keyClinicName = 'clinic_name';
  static const String _keyClinicAddress = 'clinic_address';
  static const String _keyClinicPhone = 'clinic_phone';
  static const String _keyDoctorName = 'doctor_name';
  static const String _keyQualification = 'qualification';
  static const String _keyRegNumber = 'reg_number';
  static const String _keySignaturePath = 'signature_path';
  static const String _keyLogoPath = 'logo_path';
  static const String _keyFooterText = 'footer_text';
  static const String _keyFollowUpNote = 'follow_up_note';
  static const String _keyLocale = 'app_locale';
  static const String _keyThemeMode = 'app_theme_mode';

  // Print Config Keys
  static const String _keyShowPatientId = 'show_patient_id';
  static const String _keyShowDate = 'show_date';
  static const String _keyShowAge = 'show_age';
  static const String _keyShowSex = 'show_sex';
  static const String _keyShowContact = 'show_contact';
  static const String _keyShowGenericName = 'show_generic_name';
  static const String _keyShowInstructions = 'show_instructions';
  static const String _keyShowSignature = 'show_signature';
  
  // Template type (0 = Minimal, 1 = Detailed, 2 = Letterhead)
  static const String _keyPrintTemplate = 'print_template';
  static const String _keyDefaultPrintLanguage = 'default_print_language';
  static const String _keyGeminiApiKey = 'gemini_api_key';

  // --- Theme Settings ---

  static Future<ThemeMode> getThemeMode() async {
    final prefs = await SharedPreferences.getInstance();
    switch (prefs.getString(_keyThemeMode)) {
      case 'light': return ThemeMode.light;
      case 'dark': return ThemeMode.dark;
      default: return ThemeMode.system;
    }
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    final value = mode == ThemeMode.dark
        ? 'dark'
        : mode == ThemeMode.light
            ? 'light'
            : 'system';
    await prefs.setString(_keyThemeMode, value);
  }

  // --- Locale Settings ---

  static Future<String> getLocale() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyLocale) ?? 'en';
  }

  static Future<void> setLocale(String languageCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyLocale, languageCode);
  }

  static Future<String> getDefaultPrintLanguage() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyDefaultPrintLanguage) ?? 'en';
  }

  static Future<void> setDefaultPrintLanguage(String languageCode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyDefaultPrintLanguage, languageCode);
  }

  static const _secureStorage = FlutterSecureStorage();

  static Future<String?> getGeminiApiKey() async {
    return await _secureStorage.read(key: _keyGeminiApiKey);
  }

  static Future<void> setGeminiApiKey(String apiKey) async {
    await _secureStorage.write(key: _keyGeminiApiKey, value: apiKey);
  }

  // --- Profile Setters / Getters ---

  static Future<void> setClinicProfile({
    required String clinicName,
    required String address,
    required String phone,
    required String doctorName,
    required String qualification,
    required String regNumber,
    String? signaturePath,
    String? logoPath,
    String? footerText,
    String? followUpNote,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyClinicName, clinicName);
    await prefs.setString(_keyClinicAddress, address);
    await prefs.setString(_keyClinicPhone, phone);
    await prefs.setString(_keyDoctorName, doctorName);
    await prefs.setString(_keyQualification, qualification);
    await prefs.setString(_keyRegNumber, regNumber);
    
    if (signaturePath != null) await prefs.setString(_keySignaturePath, signaturePath);
    if (logoPath != null) await prefs.setString(_keyLogoPath, logoPath);
    if (footerText != null) await prefs.setString(_keyFooterText, footerText);
    if (followUpNote != null) await prefs.setString(_keyFollowUpNote, followUpNote);
  }

  static Future<Map<String, String>> getClinicProfile() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      _keyClinicName: prefs.getString(_keyClinicName) ?? '',
      _keyClinicAddress: prefs.getString(_keyClinicAddress) ?? '',
      _keyClinicPhone: prefs.getString(_keyClinicPhone) ?? '',
      _keyDoctorName: prefs.getString(_keyDoctorName) ?? '',
      _keyQualification: prefs.getString(_keyQualification) ?? '',
      _keyRegNumber: prefs.getString(_keyRegNumber) ?? '',
      _keySignaturePath: prefs.getString(_keySignaturePath) ?? '',
      _keyLogoPath: prefs.getString(_keyLogoPath) ?? '',
      _keyFooterText: prefs.getString(_keyFooterText) ?? '',
      _keyFollowUpNote: prefs.getString(_keyFollowUpNote) ?? '',
    };
  }

  // --- Print Config Setters / Getters ---

  static Future<void> setPrintConfig({
    required bool showPatientId,
    required bool showDate,
    required bool showAge,
    required bool showSex,
    required bool showContact,
    required bool showGenericName,
    required bool showInstructions,
    required bool showSignature,
    required int printTemplate,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowPatientId, showPatientId);
    await prefs.setBool(_keyShowDate, showDate);
    await prefs.setBool(_keyShowAge, showAge);
    await prefs.setBool(_keyShowSex, showSex);
    await prefs.setBool(_keyShowContact, showContact);
    await prefs.setBool(_keyShowGenericName, showGenericName);
    await prefs.setBool(_keyShowInstructions, showInstructions);
    await prefs.setBool(_keyShowSignature, showSignature);
    await prefs.setInt(_keyPrintTemplate, printTemplate);
  }

  static Future<Map<String, dynamic>> getPrintConfig() async {
    final prefs = await SharedPreferences.getInstance();
    return {
      _keyShowPatientId: prefs.getBool(_keyShowPatientId) ?? true,
      _keyShowDate: prefs.getBool(_keyShowDate) ?? true,
      _keyShowAge: prefs.getBool(_keyShowAge) ?? true,
      _keyShowSex: prefs.getBool(_keyShowSex) ?? true,
      _keyShowContact: prefs.getBool(_keyShowContact) ?? false,
      _keyShowGenericName: prefs.getBool(_keyShowGenericName) ?? true,
      _keyShowInstructions: prefs.getBool(_keyShowInstructions) ?? true,
      _keyShowSignature: prefs.getBool(_keyShowSignature) ?? true,
      _keyPrintTemplate: prefs.getInt(_keyPrintTemplate) ?? 1, // Default to Detailed
    };
  }

  // --- Billing Settings ---
  static const String _keyDefaultConsultationFee = 'default_consultation_fee';

  static Future<void> setDefaultConsultationFee(double fee) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_keyDefaultConsultationFee, fee);
  }

  static Future<double> getDefaultConsultationFee() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_keyDefaultConsultationFee) ?? 500.0;
  }

  // --- Offline Mode Settings ---
  static const String _keyOfflineMode = 'offline_mode';

  static Future<void> setOfflineMode(bool isOffline) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyOfflineMode, isOffline);
  }

  static Future<bool> isOfflineMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyOfflineMode) ?? false;
  }
}
