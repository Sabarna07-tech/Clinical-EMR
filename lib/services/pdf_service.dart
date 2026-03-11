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
import '../services/database_helper.dart';
import '../models/prescription_print_payload.dart';
import '../services/translation_service.dart';
import '../services/gemini_translation_service.dart';

class PdfService {
  static TranslationService _translationService = GeminiTranslationService();

  /// Allow overriding the service for testing or future DI
  static void setTranslationService(TranslationService service) {
    _translationService = service;
  }

  static Future<bool> isTranslationAvailable() async {
    return await _translationService.isTranslationAvailable();
  }

  static Future<PrescriptionPrintPayload> buildPrintPayload(
    Patient patient,
    Visit visit,
    List<Medicine> medicines, {
    String? targetLanguage,
  }) async {
    final db = DatabaseHelper.instance;
    final doctor = await db.getActiveDoctor();
    final clinic = await db.getClinicProfile();
    final legacyProfile = await SettingsService.getClinicProfile();
    final lang = targetLanguage ?? await SettingsService.getDefaultPrintLanguage();

    return PrescriptionPrintPayload(
      doctor: DoctorDisplay(
        name: doctor?.fullName ?? '',
        qualification: doctor?.qualification ?? '',
        specialization: doctor?.specializationLabel ?? '',
        registrationNumber: doctor?.registrationNumber ?? '',
        signaturePath: doctor?.signaturePath ?? '',
      ),
      clinic: ClinicDisplay(
        name: clinic?.clinicName ?? legacyProfile['clinic_name'] ?? 'CLINIC NAME',
        address: clinic?.clinicAddress ?? legacyProfile['clinic_address'] ?? '',
        phone: clinic?.clinicPhone ?? legacyProfile['clinic_phone'] ?? '',
        logoPath: clinic?.logoPath ?? legacyProfile['logo_path'] ?? '',
      ),
      patient: PatientDisplay(
        patientId: patient.patientId?.toString() ?? 'PRN-000',
        name: patient.name,
        ageAndSex: '${patient.age} Yrs / ${patient.sex}',
        phone: patient.phone,
        date: visit.date.split('T').first,
      ),
      content: TranslatableContent(
        medicines: medicines.map((med) => TranslatableMedicine(
          originalName: med.medicineName,
          dosage: med.dosage,
          frequency: med.frequency,
          duration: med.duration,
          originalInstruction: med.instructions,
        )).toList(),
        adviceLines: visit.advice.isNotEmpty ? visit.advice.split('\n') : [],
        diagnosisSummary: visit.diagnosis,
        followUpNote: legacyProfile['follow_up_note'] ?? '',
      ),
      printLanguageCode: lang,
    );
  }

  static Future<Uint8List> generatePrescription(
    Patient patient,
    Visit visit,
    List<Medicine> medicines, {
    String? targetLanguage,
  }) async {
    final initialPayload = await buildPrintPayload(patient, visit, medicines, targetLanguage: targetLanguage);
    final finalPayload = await _translationService.translatePrescriptionPayload(initialPayload, initialPayload.printLanguageCode);
    final config = await SettingsService.getPrintConfig();
    return _generateFromPayload(finalPayload, config, visit.symptoms, visit.investigation);
  }

  static Future<Uint8List> _generateFromPayload(
    PrescriptionPrintPayload payload,
    Map<String, dynamic> config,
    String untranslatedSymptoms,
    String untranslatedInvestigation,
  ) async {
    final pdf = pw.Document();

    // 0 = Minimal, 1 = Detailed, 2 = Letterhead
    final templateType = config['print_template'] as int;

    // Load Images if available
    pw.MemoryImage? logoImage;
    if (payload.clinic.logoPath.isNotEmpty) {
      final file = File(payload.clinic.logoPath);
      if (file.existsSync()) logoImage = pw.MemoryImage(file.readAsBytesSync());
    }

    pw.MemoryImage? signatureImage;
    if (payload.doctor.signaturePath.isNotEmpty) {
      final file = File(payload.doctor.signaturePath);
      if (file.existsSync()) signatureImage = pw.MemoryImage(file.readAsBytesSync());
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        theme: pw.ThemeData.withFont(
          base: await PdfGoogleFonts.notoSansRegular(),
          bold: await PdfGoogleFonts.notoSansBold(),
          fontFallback: [
            await PdfGoogleFonts.notoSansBengaliRegular(),
            await PdfGoogleFonts.notoSansDevanagariRegular(),
          ],
        ),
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
                          payload.clinic.name.isNotEmpty ? payload.clinic.name : 'CLINIC NAME',
                          style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.teal800),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          payload.doctor.name.isNotEmpty ? 'Dr. ${payload.doctor.name}' : 'DOCTOR NAME',
                          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                        ),
                        if (payload.doctor.qualification.isNotEmpty)
                          pw.Text(payload.doctor.qualification, style: const pw.TextStyle(fontSize: 12)),
                        if (payload.doctor.registrationNumber.isNotEmpty)
                          pw.Text('Reg No: ${payload.doctor.registrationNumber}', style: const pw.TextStyle(fontSize: 10)),
                        pw.SizedBox(height: 4),
                        if (payload.clinic.address.isNotEmpty)
                          pw.Text(payload.clinic.address, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                        if (payload.clinic.phone.isNotEmpty)
                          pw.Text('Phone: ${payload.clinic.phone}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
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
                        pw.Text('Patient: ${payload.patient.name}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                        if (config['show_age'] || config['show_sex'])
                          pw.Text(payload.patient.ageAndSex, style: const pw.TextStyle(fontSize: 11)),
                        if (config['show_contact'])
                          pw.Text('Contact: ${payload.patient.phone}', style: const pw.TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      if (config['show_date'])
                        pw.Text('Date: ${payload.patient.date}', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                      if (config['show_patient_id'])
                        pw.Text('ID: ${payload.patient.patientId}', style: const pw.TextStyle(fontSize: 11)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 0.5, color: PdfColors.grey400),
              pw.SizedBox(height: 15),
            ],

            // --- VISIT DETAILS (Diagnosis, Symptoms, Investigation) ---
            if (untranslatedSymptoms.isNotEmpty || payload.content.diagnosisSummary.isNotEmpty) ...[
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (untranslatedSymptoms.isNotEmpty)
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Symptoms/Complaints:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.Text(untranslatedSymptoms, style: const pw.TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  if (payload.content.diagnosisSummary.isNotEmpty)
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Diagnosis:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.Text(payload.content.diagnosisSummary, style: const pw.TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                ],
              ),
              pw.SizedBox(height: 15),
            ],

            if (untranslatedInvestigation.isNotEmpty) ...[
              pw.Text('Investigations:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              pw.Text(untranslatedInvestigation, style: const pw.TextStyle(fontSize: 11)),
              pw.SizedBox(height: 15),
            ],

            // --- Rx (Medicines) ---
            pw.Text('Rx', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, fontStyle: pw.FontStyle.italic, color: PdfColors.teal)),
            pw.SizedBox(height: 15),

            if (payload.content.medicines.isEmpty)
              pw.Padding(padding: const pw.EdgeInsets.only(left: 10), child: pw.Text('No medicines prescribed.'))
            else
              ...payload.content.medicines.map((med) {
                final freq = ShortForms.expand(med.frequency);
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 12, left: 10),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '${med.originalName} - ${med.dosage}',
                        style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.SizedBox(height: 2),
                      pw.Text(
                        'Sig: $freq for ${med.duration}',
                        style: const pw.TextStyle(fontSize: 12),
                      ),
                      if (config['show_instructions'] && med.originalInstruction.isNotEmpty)
                        pw.Text(
                          'Note: ${med.originalInstruction}',
                          style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey700),
                        ),
                    ],
                  ),
                );
              }).toList(),

            pw.SizedBox(height: 20),

            // --- ADVICE ---
            if (payload.content.adviceLines.isNotEmpty) ...[
              pw.Text('Advice:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              ...payload.content.adviceLines.map((advice) => pw.Text(advice, style: const pw.TextStyle(fontSize: 11))),
              pw.SizedBox(height: 20),
            ],

            // --- FOLLOW UP ---
            if (payload.content.followUpNote.isNotEmpty) ...[
              pw.Text('Follow Up:', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              pw.Text(payload.content.followUpNote, style: const pw.TextStyle(fontSize: 11)),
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
                      'Thank you for your visit!',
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
                          payload.doctor.name.isNotEmpty ? 'Dr. ${payload.doctor.name}' : 'Doctor Signature',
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
    List<Medicine> medicines, {
    String? targetLanguage,
  }) async {
    final pdfBytes = await generatePrescription(patient, visit, medicines, targetLanguage: targetLanguage);
    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: 'prescription_${patient.name.replaceAll(' ', '_')}_${visit.date.split('T').first}',
    );
  }
}
