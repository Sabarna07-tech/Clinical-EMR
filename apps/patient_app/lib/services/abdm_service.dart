import 'package:flutter/foundation.dart';

/// Service interface for ABDM / NDHM sandbox integration.
/// Currently uses a mock placeholder flow.
class AbdmService {
  /// Links an ABHA ID (Address or Number).
  /// TODO: Implement real ABDM sandbox integration.
  /// 1. Request OTP via /v0.5/users/auth/init
  /// 2. Verify OTP via /v0.5/users/auth/confirm
  /// 3. Link account with health locker
  Future<bool> linkAbhaId(String abhaId) async {
    // Placeholder implementation
    debugPrint('Mock linking ABHA ID: $abhaId');
    await Future<void>.delayed(const Duration(seconds: 1));
    return true;
  }
}
