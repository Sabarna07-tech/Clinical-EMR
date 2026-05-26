import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_emr/utils/dose_calculator.dart';

void main() {
  group('PediatricDoseCalculator', () {
    test('standard syrup: 15 kg child, 10 mg/kg, 120 mg/5 ml', () {
      // Total dose = 150 mg; Volume = (150/120)*5 = 6.25 → 6.3 ml
      final result = PediatricDoseCalculator.calculateLiquidDose(
        weightKg: 15,
        dosePerKg: 10,
        concentrationMg: 120,
        concentrationMl: 5,
      );
      expect(result, 'Give 6.3 ml');
    });

    test('amoxicillin 250 mg/5 ml: 20 kg child, 25 mg/kg', () {
      // Total dose = 500 mg; Volume = (500/250)*5 = 10.0 ml
      final result = PediatricDoseCalculator.calculateLiquidDose(
        weightKg: 20,
        dosePerKg: 25,
        concentrationMg: 250,
        concentrationMl: 5,
      );
      expect(result, 'Give 10.0 ml');
    });

    test('computeTotalDoseMg returns correct total', () {
      final totalMg = PediatricDoseCalculator.computeTotalDoseMg(
        weightKg: 10,
        dosePerKg: 15,
      );
      expect(totalMg, closeTo(150.0, 0.001));
    });

    test('low weight child: 5 kg, 8 mg/kg, 100 mg/5 ml', () {
      // Total dose = 40 mg; Volume = (40/100)*5 = 2.0 ml
      final result = PediatricDoseCalculator.calculateLiquidDose(
        weightKg: 5,
        dosePerKg: 8,
        concentrationMg: 100,
        concentrationMl: 5,
      );
      expect(result, 'Give 2.0 ml');
    });
  });
}
