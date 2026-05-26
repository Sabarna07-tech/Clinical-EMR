/// Pediatric liquid dose calculator.
///
/// Given the patient's weight in kg, the prescribed dose in mg/kg,
/// and the medicine's concentration (strength per base volume), this
/// utility computes how many millilitres of liquid should be given.
class PediatricDoseCalculator {
  PediatricDoseCalculator._(); // non-instantiable utility class

  /// Calculates the required liquid volume for a paediatric patient.
  ///
  /// - [weightKg]        Patient weight in kilograms.
  /// - [dosePerKg]       Prescribed dose in mg per kg of body weight.
  /// - [concentrationMg] Amount of active ingredient (mg) in [concentrationMl].
  /// - [concentrationMl] Base volume (ml) that contains [concentrationMg] mg.
  ///
  /// Returns a human-readable string, e.g. `"Give 5.5 ml"`.
  static String calculateLiquidDose({
    required double weightKg,
    required double dosePerKg,
    required double concentrationMg,
    required double concentrationMl,
  }) {
    assert(concentrationMg > 0, 'concentrationMg must be greater than zero');
    assert(concentrationMl > 0, 'concentrationMl must be greater than zero');

    final double totalDose = weightKg * dosePerKg; // mg
    final double volume = (totalDose / concentrationMg) * concentrationMl; // ml
    return 'Give ${volume.toStringAsFixed(1)} ml';
  }

  /// Returns just the computed total dose in mg (for display purposes).
  static double computeTotalDoseMg({
    required double weightKg,
    required double dosePerKg,
  }) {
    return weightKg * dosePerKg;
  }
}
