import re
import os

# 1. Update PatientAuthResponse
path1 = "e:/clinic_emr/apps/patient_app/lib/models/patient_auth_response.dart"
with open(path1, "r") as f:
    content1 = f.read()

# Add tokens to class
content1 = content1.replace("  final Patient? patient;\n", "  final Patient? patient;\n  final String? accessToken;\n  final String? refreshToken;\n")
content1 = content1.replace("    this.patient,\n  });", "    this.patient,\n    this.accessToken,\n    this.refreshToken,\n  });")
content1 = content1.replace("      patient: patientPayload == null ? null : _toPatient(patientPayload),\n    );", "      patient: patientPayload == null ? null : _toPatient(patientPayload),\n      accessToken: _toNullableString(json['access_token'] ?? json['accessToken']),\n      refreshToken: _toNullableString(json['refresh_token'] ?? json['refreshToken']),\n    );")

with open(path1, "w") as f:
    f.write(content1)

# 2. Update PatientAuthProvider
path2 = "e:/clinic_emr/apps/patient_app/lib/providers/patient_auth_provider.dart"
with open(path2, "r") as f:
    content2 = f.read()

storage_persist = """      await _persistPatientId(authResult.patientId);
      if (authResult.accessToken != null) {
        const storage = FlutterSecureStorage();
        await storage.write(key: 'jwt_token', value: authResult.accessToken);
      }
      if (authResult.refreshToken != null) {
        const storage = FlutterSecureStorage();
        await storage.write(key: 'refresh_token', value: authResult.refreshToken);
      }"""
content2 = content2.replace("      await _persistPatientId(authResult.patientId);", storage_persist)

clear_persist = """    unawaited(_clearPersistedPatientId());
    const storage = FlutterSecureStorage();
    unawaited(storage.delete(key: 'jwt_token'));
    unawaited(storage.delete(key: 'refresh_token'));"""
content2 = content2.replace("    unawaited(_clearPersistedPatientId());", clear_persist)

with open(path2, "w") as f:
    f.write(content2)

print("Flutter auth patched")
