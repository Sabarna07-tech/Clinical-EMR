import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/visit.dart';
import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:clinic_domain/models/audit_log.dart';
import 'package:clinic_domain/models/invoice.dart';
import 'package:clinic_domain/models/appointment.dart';

void main() {
  group('Patient Model', () {
    test('toMap and fromMap roundtrip', () {
      final p = Patient(
        patientId: '1',
        name: 'Test Patient',
        age: 30,
        sex: 'Male',
        phone: '9876543210',
        address: '123 Test St',
        createdAt: '2026-01-01',
      );
      final map = p.toMap();
      final p2 = Patient.fromMap(map);
      expect(p2.name, p.name);
      expect(p2.age, p.age);
      expect(p2.sex, p.sex);
      expect(p2.phone, p.phone);
      expect(p2.address, p.address);
      expect(p2.createdAt, p.createdAt);
    });

    test('allergies defaults to empty string', () {
      final p = Patient(
        name: 'Test',
        age: 25,
        sex: 'Female',
        phone: '123',
        address: 'Addr',
        createdAt: '2026-01-01',
      );
      expect(p.allergies, '');
    });
  });

  group('Visit Model', () {
    test('toMap and fromMap roundtrip', () {
      final v = Visit(
        visitId: '1',
        patientId: '1',
        date: '2026-01-15',
        symptoms: 'Fever',
        diagnosis: 'Viral Fever',
        notes: 'Rest advised',
        advice: 'Follow-up in 3 days',
        investigation: 'CBC',
      );
      final map = v.toMap();
      final v2 = Visit.fromMap(map);
      expect(v2.patientId, v.patientId);
      expect(v2.date, v.date);
      expect(v2.symptoms, v.symptoms);
      expect(v2.diagnosis, v.diagnosis);
      expect(v2.notes, v.notes);
      expect(v2.advice, v.advice);
      expect(v2.investigation, v.investigation);
    });

    test('optional fields default to empty', () {
      final v = Visit(
        patientId: '1',
        date: '2026-01-01',
        symptoms: 'S',
        diagnosis: 'D',
      );
      expect(v.notes, '');
      expect(v.advice, '');
      expect(v.investigation, '');
    });
  });

  group('Medicine Model', () {
    test('toMap and fromMap roundtrip', () {
      final m = Medicine(
        medicineId: '1',
        visitId: '1',
        medicineName: 'Paracetamol',
        dosage: '1-0-1',
        frequency: '1-0-1',
        duration: '5 days',
      );
      final map = m.toMap();
      final m2 = Medicine.fromMap(map);
      expect(m2.medicineName, m.medicineName);
      expect(m2.dosage, m.dosage);
      expect(m2.duration, m.duration);
    });
  });

  group('Report Model', () {
    test('isImage returns true for jpg', () {
      final r = Report(
        reportId: '1',
        patientId: '1',
        visitId: '1',
        filePath: '/test/photo.jpg',
        reportType: 'image',
        date: '2026-01-01',
      );
      expect(r.isImage, true);
      expect(r.isPdf, false);
    });

    test('isPdf returns true for pdf', () {
      final r = Report(
        reportId: '1',
        patientId: '1',
        filePath: '/test/report.pdf',
        reportType: 'pdf',
        date: '2026-01-01',
      );
      expect(r.isPdf, true);
      expect(r.isImage, false);
    });

    test('categoryLabel returns proper labels', () {
      expect(Report.categoryLabel('lab_report'), 'Lab Report');
      expect(Report.categoryLabel('xray'), 'X-Ray');
      expect(Report.categoryLabel('other'), 'Other');
    });

    test('visitId is nullable', () {
      final r = Report(
        reportId: '1',
        patientId: '1',
        filePath: '/test/file.png',
        reportType: 'image',
        date: '2026-01-01',
      );
      expect(r.visitId, isNull);
    });
  });

  group('AuditLog Model', () {
    test('actionIcon returns correct icons', () {
      final log = AuditLog(
        entityType: 'patient',
        entityId: '1',
        action: 'create',
        timestamp: '',
        summary: '',
      );
      expect(log.actionIcon, '➕');

      final del = AuditLog(
        entityType: 'patient',
        entityId: '1',
        action: 'delete',
        timestamp: '',
        summary: '',
      );
      expect(del.actionIcon, '🗑️');

      final res = AuditLog(
        entityType: 'patient',
        entityId: '1',
        action: 'restore',
        timestamp: '',
        summary: '',
      );
      expect(res.actionIcon, '♻️');
    });
  });

  group('Invoice Model', () {
    test('toMap and fromMap roundtrip', () {
      final inv = Invoice(
        id: '1',
        patientId: '1',
        visitId: '1',
        invoiceDate: '2026-01-01',
        subtotal: 500.0,
        totalAmount: 500.0,
        discountAmount: 50.0,
        status: 'paid',
      );
      final map = inv.toMap();
      final inv2 = Invoice.fromMap(map);
      expect(inv2.totalAmount, 500.0);
      expect(inv2.discountAmount, 50.0);
      expect(inv2.status, 'paid');
    });
  });

  group('Appointment Model', () {
    test('status defaults to booked', () {
      final a = Appointment(
        patientId: '1',
        appointmentDate: '2026-01-01',
        appointmentTime: '10:00',
      );
      expect(a.status, 'booked');
    });

    test('followUpFromVisitId is nullable', () {
      final a = Appointment(
        patientId: '1',
        appointmentDate: '2026-01-01',
        appointmentTime: '10:00',
      );
      expect(a.followUpFromVisitId, isNull);
    });
  });
}
