import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/clinic_domain.dart';

void main() {
  group('resolveDosageDefaults', () {
    final formulary = MedicineMaster(
      brandName: 'Paracetamol 500mg',
      genericName: 'Paracetamol',
      strength: '500 mg',
      form: 'Tablet',
      commonFrequency: 'SOS',
      commonDuration: '3 days',
      notes: '',
      searchKeywords: 'fever',
    );

    test('prefers the doctor\'s own frequent-meds regimen over the formulary', () {
      final result = resolveDosageDefaults(
        medicineName: 'Paracetamol 500mg',
        frequentMedicines: [
          {
            'medicine_name': 'Paracetamol 500mg',
            'dosage': '1 tab',
            'frequency': 'TDS',
            'duration': '5 days',
            'route': 'Oral',
          },
        ],
        formularyMatch: formulary,
      );

      expect(result.frequency, 'TDS');
      expect(result.duration, '5 days');
      expect(result.dosage, '1 tab');
    });

    test('is case-insensitive when matching the frequent-meds list', () {
      final result = resolveDosageDefaults(
        medicineName: 'paracetamol 500MG',
        frequentMedicines: [
          {'medicine_name': 'Paracetamol 500mg', 'frequency': 'BD'},
        ],
      );
      expect(result.frequency, 'BD');
    });

    test('falls back to the curated formulary when there is no frequent-meds match', () {
      final result = resolveDosageDefaults(
        medicineName: 'Paracetamol 500mg',
        frequentMedicines: const [],
        formularyMatch: formulary,
      );
      expect(result.frequency, 'SOS');
      expect(result.duration, '3 days');
      expect(result.dosage, isNull);
    });

    test('returns blank when neither frequent meds nor formulary have a match', () {
      final result = resolveDosageDefaults(medicineName: 'Some Unknown Drug');
      expect(result.frequency, isNull);
      expect(result.duration, isNull);
      expect(result.dosage, isNull);
    });

    test('returns blank for an empty medicine name', () {
      final result = resolveDosageDefaults(medicineName: '   ');
      expect(result.frequency, isNull);
    });
  });
}
