import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/patient.dart';
import '../models/visit.dart';
import '../models/medicine.dart';
import '../utils/short_forms.dart';

class PdfService {
  static Future<Uint8List> generatePrescription(
    Patient patient,
    Visit visit,
    List<Medicine> medicines,
  ) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Center(
                child: pw.Text(
                  'DR. JOHN CLINIC',
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.Center(
                child: pw.Text(
                  'MBBS, MD (General Medicine)',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
              pw.Center(
                child: pw.Text(
                  '123 Health Clinic, Medical Square, City',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
              pw.Center(
                child: pw.Text(
                  'Phone: +1 234 567 8900',
                  style: const pw.TextStyle(fontSize: 10),
                ),
              ),
              pw.SizedBox(height: 15),
              pw.Divider(thickness: 1.5),
              pw.SizedBox(height: 10),

              // Patient Info
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Name: ${patient.name}',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
                  pw.Text(
                    'Date: ${visit.date.split('T').first}',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
                ],
              ),
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(
                    'Age/Sex: ${patient.age} Y / ${patient.sex}',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
                  pw.Text(
                    'Patient ID: PRN-${patient.patientId}',
                    style: const pw.TextStyle(fontSize: 12),
                  ),
                ],
              ),
              pw.SizedBox(height: 15),
              pw.Divider(thickness: 1),
              pw.SizedBox(height: 15),

              // Rx Symbol
              pw.Text(
                'Rx',
                style: pw.TextStyle(
                  fontSize: 22,
                  fontWeight: pw.FontWeight.bold,
                  fontStyle: pw.FontStyle.italic,
                ),
              ),
              pw.SizedBox(height: 15),

              // Medicines
              if (medicines.isEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 10),
                  child: pw.Text('No medicines prescribed.'),
                )
              else
                ...medicines.map((med) {
                  final freq = ShortForms.expand(med.frequency);
                  return pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 12, left: 10),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          '${med.medicineName} - ${med.dosage}',
                          style: pw.TextStyle(
                            fontSize: 12,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Sig: $freq for ${med.duration}',
                          style: const pw.TextStyle(fontSize: 11),
                        ),
                        if (med.instructions.isNotEmpty)
                          pw.Text(
                            'Note: ${med.instructions}',
                            style: const pw.TextStyle(
                              fontSize: 10,
                              color: PdfColors.grey700,
                            ),
                          ),
                      ],
                    ),
                  );
                }).toList(),

              pw.Spacer(),

              // Footer
              pw.Align(
                alignment: pw.Alignment.bottomRight,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.SizedBox(height: 40),
                    pw.Text(
                      'Signature',
                      style: const pw.TextStyle(fontSize: 10),
                    ),
                    pw.SizedBox(height: 2),
                    pw.Container(width: 80, height: 1, color: PdfColors.black),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static Future<void> printPrescription(
    Patient patient,
    Visit visit,
    List<Medicine> medicines,
  ) async {
    final pdfBytes = await generatePrescription(patient, visit, medicines);
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name:
          'prescription_${patient.name.replaceAll(' ', '_')}_${visit.date.split('T').first}',
    );
  }
}
