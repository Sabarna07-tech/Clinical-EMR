import 'package:flutter_test/flutter_test.dart';

import 'package:patient_app/main.dart';
import 'package:patient_app/services/mock_patient_repository.dart';

void main() {
  test('Patient app entry widget is constructible', () {
    expect(PatientApp(repository: MockPatientRepository()), isA<PatientApp>());
  });
}
