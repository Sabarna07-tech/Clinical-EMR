import 'dart:math';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/visit.dart';
import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_domain/models/invoice.dart';
import 'package:clinic_domain/models/invoice_item.dart';
import 'package:clinic_domain/models/payment.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';

class DemoDataService {
  static final _rng = Random();

  static final _firstNames = [
    'Rajesh',
    'Priya',
    'Amit',
    'Sunita',
    'Vikram',
    'Meena',
    'Suresh',
    'Kavitha',
    'Arjun',
    'Lakshmi',
  ];
  static final _lastNames = [
    'Kumar',
    'Sharma',
    'Patel',
    'Singh',
    'Verma',
    'Gupta',
    'Reddy',
    'Nair',
    'Das',
    'Iyer',
  ];
  static final _diagnoses = [
    'Acute Upper Respiratory Infection',
    'Type 2 Diabetes Mellitus',
    'Essential Hypertension',
    'Viral Fever',
    'Gastroesophageal Reflux Disease',
    'Allergic Rhinitis',
    'Urinary Tract Infection',
    'Osteoarthritis - Knee',
    'Migraine',
    'Iron Deficiency Anemia',
  ];
  static final _symptoms = [
    'Fever, cough, runny nose',
    'Increased thirst, frequent urination',
    'Headache, dizziness',
    'Body aches, fatigue',
    'Heartburn, chest discomfort',
    'Sneezing, nasal congestion',
    'Burning urination, frequency',
    'Joint pain, stiffness',
    'Severe headache, nausea',
    'Fatigue, pallor',
  ];
  static final _medicines = [
    ['Paracetamol 500mg', '1-0-1', '5 days'],
    ['Amoxicillin 500mg', '1-1-1', '7 days'],
    ['Metformin 500mg', '1-0-1', '30 days'],
    ['Amlodipine 5mg', '0-0-1', '30 days'],
    ['Omeprazole 20mg', '1-0-0', '14 days'],
    ['Cetirizine 10mg', '0-0-1', '7 days'],
    ['Ibuprofen 400mg', '1-0-1', '5 days'],
    ['Atorvastatin 10mg', '0-0-1', '30 days'],
    ['Vitamin B12', '1-0-0', '30 days'],
    ['Iron + Folic Acid', '1-0-0', '30 days'],
  ];

  static Future<void> seedDemoData() async {
    final db = DatabaseHelper.instance;
    final now = DateTime.now();

    // Create 10 patients
    final patientIds = <String>[];
    for (int i = 0; i < 10; i++) {
      final name = '${_firstNames[i]} ${_lastNames[i]}';
      final age = 25 + _rng.nextInt(45);
      final sex = i % 3 == 0 ? 'Female' : 'Male';
      final phone = '98${_rng.nextInt(99999999).toString().padLeft(8, '0')}';
      final createdAt = now
          .subtract(Duration(days: _rng.nextInt(180)))
          .toIso8601String();

      final id = await db.insertPatient(
        Patient(
          name: name,
          age: age,
          sex: sex,
          phone: phone,
          address: 'Demo Address ${i + 1}',
          createdAt: createdAt,
        ),
      );
      patientIds.add(id.toString());
    }

    // Create 25 visits spread across patients
    final visitIds = <String>[];
    for (int i = 0; i < 25; i++) {
      final patientId = patientIds[i % 10];
      final diagIdx = i % _diagnoses.length;
      final date = now
          .subtract(Duration(days: _rng.nextInt(60)))
          .toIso8601String()
          .split('T')
          .first;

      final vid = await db.insertVisit(
        Visit(
          patientId: patientId,
          date: date,
          symptoms: _symptoms[diagIdx],
          diagnosis: _diagnoses[diagIdx],
          notes: 'Demo visit ${i + 1}',
          advice: 'Follow-up in 1 week',
          investigation: i % 3 == 0 ? 'CBC, Blood Sugar' : '',
        ),
      );
      visitIds.add(vid.toString());

      // Add 1-3 medicines per visit
      final medCount = 1 + _rng.nextInt(3);
      for (int m = 0; m < medCount; m++) {
        final med = _medicines[(diagIdx + m) % _medicines.length];
        await db.insertMedicine(
          Medicine(
            visitId: vid.toString(),
            medicineName: med[0],
            dosage: med[1],
            frequency: med[1],
            duration: med[2],
          ),
        );
      }
    }

    // Create 8 appointments
    for (int i = 0; i < 8; i++) {
      final patientId = patientIds[i % 10];
      final date = now
          .add(Duration(days: i))
          .toIso8601String()
          .split('T')
          .first;
      final statuses = [
        'booked',
        'booked',
        'completed',
        'completed',
        'no_show',
        'booked',
        'cancelled',
        'booked',
      ];

      await db.insertAppointment(
        Appointment(
          patientId: patientId,
          appointmentDate: date,
          appointmentTime: '${9 + i}:00',
          status: statuses[i],
          reason: 'Follow-up / Consultation',
          followUpFromVisitId: i < visitIds.length ? visitIds[i] : null,
        ),
      );
    }

    // Create 6 invoices
    for (int i = 0; i < 6; i++) {
      final patientId = patientIds[i % 10];
      final visitId = visitIds[i % visitIds.length];
      final date = now
          .subtract(Duration(days: i * 5))
          .toIso8601String()
          .split('T')
          .first;
      final fee = 300.0 + _rng.nextInt(500).toDouble();
      final discAmt = i % 3 == 0 ? 50.0 : 0.0;
      final status = i < 4 ? 'paid' : 'unpaid';

      final invId = await db.insertInvoice(
        Invoice(
          patientId: patientId,
          visitId: visitId,
          invoiceDate: date,
          subtotal: fee,
          discountAmount: discAmt,
          totalAmount: fee - discAmt,
          status: status,
        ),
      );

      await db.insertInvoiceItem(
        InvoiceItem(
          invoiceId: invId.toString(),
          description: 'Consultation Fee',
          itemType: 'consultation',
          amount: fee,
        ),
      );

      if (status == 'paid') {
        final modes = ['cash', 'upi', 'card', 'cash'];
        await db.insertPayment(
          Payment(
            invoiceId: invId.toString(),
            amount: fee - discAmt,
            paymentMode: modes[i % modes.length],
            paymentDate: date,
          ),
        );
      }
    }

    await AuditService.logAction(
      entityType: 'system',
      entityId: '0',
      action: 'create',
      summary:
          'Seeded demo data: 10 patients, 25 visits, appointments, invoices',
    );
  }
}
