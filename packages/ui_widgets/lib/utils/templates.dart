import 'package:clinic_domain/models/medicine.dart';

class DiseaseTemplate {
  final String name;
  final String symptoms;
  final String diagnosis;
  final List<Medicine> medicines;

  const DiseaseTemplate({
    required this.name,
    required this.symptoms,
    required this.diagnosis,
    required this.medicines,
  });
}

class PrescriptionTemplates {
  static final List<DiseaseTemplate> templates = [
    DiseaseTemplate(
      name: 'Fever',
      symptoms: 'High body temperature, chills, body ache',
      diagnosis: 'Viral Fever',
      medicines: [
        Medicine(
          visitId: '0',
          medicineName: 'Paracetamol',
          dosage: '500mg',
          frequency: 'TDS',
          duration: '3 days',
          instructions: 'After meals',
        ),
      ],
    ),
    DiseaseTemplate(
      name: 'Cold & Cough',
      symptoms: 'Runny nose, sore throat, cough',
      diagnosis: 'Common Cold',
      medicines: [
        Medicine(
          visitId: '0',
          medicineName: 'Cetirizine',
          dosage: '10mg',
          frequency: 'OD',
          duration: '3 days',
          instructions: 'At night',
        ),
        Medicine(
          visitId: '0',
          medicineName: 'Cough Syrup',
          dosage: '2 tsp',
          frequency: 'TDS',
          duration: '5 days',
          instructions: 'With warm water',
        ),
      ],
    ),
    DiseaseTemplate(
      name: 'Diabetes',
      symptoms: 'Frequent urination, thirst, fatigue',
      diagnosis: 'Type 2 Diabetes Mellitus',
      medicines: [
        Medicine(
          visitId: '0',
          medicineName: 'Metformin',
          dosage: '500mg',
          frequency: 'BD',
          duration: '30 days',
          instructions: 'After meals',
        ),
      ],
    ),
    DiseaseTemplate(
      name: 'Hypertension',
      symptoms: 'Headache, dizziness',
      diagnosis: 'Essential Hypertension',
      medicines: [
        Medicine(
          visitId: '0',
          medicineName: 'Amlodipine',
          dosage: '5mg',
          frequency: 'OD',
          duration: '30 days',
          instructions: 'Morning',
        ),
      ],
    ),
  ];
}
