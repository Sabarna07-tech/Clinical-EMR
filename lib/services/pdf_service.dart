import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/patient.dart';
import '../models/visit.dart';
import '../models/medicine.dart';
import '../utils/short_forms.dart';
import '../services/settings_service.dart';

class PdfService {
  static Future<Uint8List> generatePrescription(
    Patient patient,
    Visit visit,
    List<Medicine> medicines,
  ) async {
    final pdf = pw.Document();

    final profile = await SettingsService.getClinicProfile();
    final config = await SettingsService.getPrintConfig();

    // 0 = Minimal, 1 = Detailed, 2 = Letterhead
    final templateType = config['print_template'] as int;

    // Load Images if available
    pw.MemoryImage? logoImage;
    if (profile['logo_path']!.isNotEmpty) {
      final file = File(profile['logo_path']!);
      if (file.existsSync()) logoImage = pw.MemoryImage(file.readAsBytesSync());
    }

    pw.MemoryImage? signatureImage;
    if (profile['signature_path']!.isNotEmpty) {
      final file = File(profile['signature_path']!);
      if (file.existsSync()) signatureImage = pw.MemoryImage(file.readAsBytesSync());
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) {
          return [
            // --- HEADER ---
            if (templateType == 2)
              pw.SizedBox(height: 100) // Empty space for Letterhead
            else
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logoImage != null) ...[
                    pw.Image(logoImage, height: 60, width: 60),
                    pw.SizedBox(width: 16),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: templateType == 0 ? pw.CrossAxisAlignment.center : pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          profile['clinic_name']!.isNotEmpty ? profile['clinic_name']! : 'CLINIC NAME',
                          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.teal800),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          profile['doctor_name']!.isNotEmpty ? 'Dr. ${profile['doctor_name']}' : 'DOCTOR NAME',
                          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                        ),
                        if (profile['qualification']!.isNotEmpty)
                          pw.Text(profile['qualification']!, style: const pw.TextStyle(fontSize: 12)),
                        if (profile['reg_number']!.isNotEmpty)
                          pw.Text('Reg No: ${profile['reg_number']}', style: const pw.TextStyle(fontSize: 10)),
                        pw.SizedBox(height: 4),
                        if (profile['clinic_address']!.isNotEmpty)
                          pw.Text(profile['clinic_address']!, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                        if (profile['clinic_phone']!.isNotEmpty)
                          pw.Text('Phone: ${profile['clinic_phone']}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      ],
                    ),
                  ),
                ],
              ),
            
            if (templateType != 2) pw.SizedBox(height: 10),
            if (templateType != 2) pw.Divider(thickness: 1.5, color: PdfColors.teal),
            if (templateType != 2) pw.SizedBox(height: 10),

            // --- PATIENT INFO ---
            if (templateType != 0) ...[
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Patient: ${patient.name}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                        if (config['show_age'] || config['show_sex'])
                          pw.Text('${config['show_age'] ? '${patient.age} Yrs' : ''} ${config['show_sex'] ? '/ ${patient.sex}' : ''}', style: const pw.TextStyle(fontSize: 11)),
                        if (config['show_contact'])
                          pw.Text('Contact: ${patient.phone}', style: const pw.TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      if (config['show_date'])
                        pw.Text('Date: ${visit.date.split('T').first}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                      if (config['show_patient_id'])
                        pw.Text('ID: PRN-${patient.patientId}', style: const pw.TextStyle(fontSize: 11)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 0.5, color: PdfColors.grey400),
              pw.SizedBox(height: 15),
            ],

            // --- VISIT DETAILS (Diagnosis, Symptoms, Investigation) ---
            if (visit.symptoms.isNotEmpty || visit.diagnosis.isNotEmpty) ...[
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (visit.symptoms.isNotEmpty)
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Symptoms/Complaints:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.Text(visit.symptoms, style: const pw.TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  if (visit.diagnosis.isNotEmpty)
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Diagnosis:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.Text(visit.diagnosis, style: const pw.TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                ],
              ),
              pw.SizedBox(height: 15),
            ],

            if (visit.investigation.isNotEmpty) ...[
              pw.Text('Investigations:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              pw.Text(visit.investigation, style: const pw.TextStyle(fontSize: 11)),
              pw.SizedBox(height: 15),
            ],

            // --- Rx (Medicines) ---
            pw.Text('Rx', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, fontStyle: pw.FontStyle.italic, color: PdfColors.teal)),
            pw.SizedBox(height: 15),

            if (medicines.isEmpty)
              pw.Padding(padding: const pw.EdgeInsets.only(left: 10), child: pw.Text('No medicines prescribed.'))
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
                        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Sig: $freq for ${med.duration}',
                        style: const pw.TextStyle(fontSize: 12),
                      ),
                      if (config['show_instructions'] && med.instructions.isNotEmpty)
                        pw.Text(
                          'Note: ${med.instructions}',
                          style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
                        ),
                    ],
                  ),
                );
              }).toList(),

            pw.SizedBox(height: 20),

            // --- ADVICE ---
            if (visit.advice.isNotEmpty) ...[
              pw.Text('Advice:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              pw.Text(visit.advice, style: const pw.TextStyle(fontSize: 11)),
              pw.SizedBox(height: 20),
            ],

            // --- FOLLOW UP ---
            if (profile['follow_up_note']!.isNotEmpty) ...[
              pw.Text('Follow Up:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              pw.Text(profile['follow_up_note']!, style: const pw.TextStyle(fontSize: 11)),
            ],
          ];
        },
        footer: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      profile['footer_text']!,
                      style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
                    ),
                  ),
                  if (config['show_signature'])
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.center,
                      children: [
                        if (signatureImage != null)
                          pw.Image(signatureImage, height: 40, width: 80)
                        else
                          pw.SizedBox(height: 40),
                        pw.Container(width: 100, height: 1, color: PdfColors.black),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          profile['doctor_name']!.isNotEmpty ? 'Dr. ${profile['doctor_name']}' : 'Doctor Signature',
                          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    )
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Center(
                child: pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey),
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
      name: 'prescription_${patient.name.replaceAll(' ', '_')}_${visit.date.split('T').first}',
    );
  }
}
