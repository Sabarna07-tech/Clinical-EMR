/// Advisory-only threshold rules for monitoring data.
/// These flag abnormal values for the doctor's review — never auto-act.
class HealthMonitoringRules {
  // Blood Pressure (mmHg)
  static bool isBpSystolicHigh(double sys) => sys > 140;
  static bool isBpSystolicLow(double sys) => sys < 90;
  static bool isBpDiastolicHigh(double dia) => dia > 90;
  static bool isBpDiastolicLow(double dia) => dia < 60;

  // Pulse (bpm)
  static bool isPulseHigh(double pulse) => pulse > 100;
  static bool isPulseLow(double pulse) => pulse < 60;

  // Temperature (°C)
  static bool isTempHigh(double temp) => temp > 38.0;
  static bool isTempLow(double temp) => temp < 35.0;

  // SPO2 (%)
  static bool isSpo2Low(double spo2) => spo2 < 95;

  // Blood Glucose (mg/dL)
  static bool isFastingGlucoseHigh(double val) => val > 125;
  static bool isFastingGlucoseLow(double val) => val < 70;
  static bool isPostprandialGlucoseHigh(double val) => val > 180;
  static bool isRandomGlucoseHigh(double val) => val > 200;

  // BMI
  static bool isBmiUnderweight(double bmi) => bmi < 18.5;
  static bool isBmiOverweight(double bmi) => bmi >= 25 && bmi < 30;
  static bool isBmiObese(double bmi) => bmi >= 30;

  /// Returns a human-readable flag string, or null if normal.
  static String? flagVital(String vitalType, double value, {double? value2}) {
    switch (vitalType) {
      case 'blood_pressure':
        final flags = <String>[];
        if (isBpSystolicHigh(value)) flags.add('SYS HIGH');
        if (isBpSystolicLow(value)) flags.add('SYS LOW');
        if (value2 != null && isBpDiastolicHigh(value2)) flags.add('DIA HIGH');
        if (value2 != null && isBpDiastolicLow(value2)) flags.add('DIA LOW');
        return flags.isEmpty ? null : flags.join(', ');
      case 'pulse':
        if (isPulseHigh(value)) return 'HIGH';
        if (isPulseLow(value)) return 'LOW';
        return null;
      case 'temperature':
        if (isTempHigh(value)) return 'FEVER';
        if (isTempLow(value)) return 'HYPOTHERMIA';
        return null;
      case 'spo2':
        if (isSpo2Low(value)) return 'LOW';
        return null;
      default:
        return null;
    }
  }

  static String? flagGlucose(String glucoseType, double value) {
    switch (glucoseType) {
      case 'fasting':
        if (isFastingGlucoseHigh(value)) return 'HIGH';
        if (isFastingGlucoseLow(value)) return 'LOW';
        return null;
      case 'postprandial':
        if (isPostprandialGlucoseHigh(value)) return 'HIGH';
        return null;
      case 'random':
        if (isRandomGlucoseHigh(value)) return 'HIGH';
        return null;
      default:
        return null;
    }
  }

  static String? flagBmi(double bmi) {
    if (isBmiObese(bmi)) return 'OBESE';
    if (isBmiOverweight(bmi)) return 'OVERWEIGHT';
    if (isBmiUnderweight(bmi)) return 'UNDERWEIGHT';
    return null;
  }
}
