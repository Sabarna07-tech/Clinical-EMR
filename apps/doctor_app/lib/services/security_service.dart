import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_darwin/local_auth_darwin.dart';
import 'package:flutter/services.dart';

class SecurityService {
  static const _storage = FlutterSecureStorage();
  static const _pinKey = 'clinic_app_pin';
  static const _backupKey = 'clinic_backup_enc_key';
  static final _localAuth = LocalAuthentication();

  static Future<bool> isPinSet() async {
    final pin = await _storage.read(key: _pinKey);
    return pin != null && pin.isNotEmpty;
  }

  static Future<void> setPin(String pin) async {
    await _storage.write(key: _pinKey, value: pin);
  }

  static Future<bool> verifyPin(String pin) async {
    final storedPin = await _storage.read(key: _pinKey);
    return storedPin == pin;
  }
  
  static Future<bool> verifyBiometrics() async {
    try {
      final canAuthenticateWithBiometrics = await _localAuth.canCheckBiometrics;
      final canAuthenticate = canAuthenticateWithBiometrics || await _localAuth.isDeviceSupported();
      
      if (!canAuthenticate) return false;
      
      return await _localAuth.authenticate(
        localizedReason: 'Unlock your EMR Data',
        biometricOnly: false,
        sensitiveTransaction: true,
        authMessages: const <AuthMessages>[
          AndroidAuthMessages(
            signInTitle: 'PulseDesk Authentication required',
            cancelButton: 'Use PIN',
          ),
          IOSAuthMessages(
            cancelButton: 'Use PIN',
          ),
        ],
      );
    } on PlatformException catch (_) {
      return false;
    }
  }

  static Future<String> getBackupEncryptionKey() async {
    String? key = await _storage.read(key: _backupKey);
    if (key == null) {
      key = DateTime.now().millisecondsSinceEpoch.toString() + 'backupSecret';
      await _storage.write(key: _backupKey, value: key);
    }
    return key;
  }
}

