import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/visit.dart';
import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_ui_widgets/utils/short_forms.dart';
import '../services/settings_service.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:clinic_domain/models/prescription_print_payload.dart';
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

  // ── Brand colors for PDF ──
  static const _brandPrimary = PdfColor.fromInt(0xFF2563EB);
  static const _brandTeal = PdfColor.fromInt(0xFF14B8A6);
  static const _brandTealDark = PdfColor.fromInt(0xFF0F766E);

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
        margin: const pw.EdgeInsets.all(36),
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
            // ── BRANDED ACCENT BAR ──
            if (templateType != 2)
              pw.Container(
                height: 4,
                decoration: const pw.BoxDecoration(
                  gradient: pw.LinearGradient(
                    colors: [_brandPrimary, _brandTeal],
                  ),
                ),
              ),

            if (templateType != 2) pw.SizedBox(height: 16),

            // ── HEADER ──
            if (templateType == 2)
              pw.SizedBox(height: 100) // Empty space for Letterhead
            else
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logoImage != null) ...[
                    pw.Container(
                      width: 56,
                      height: 56,
                      decoration: pw.BoxDecoration(
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.ClipRRect(
                        horizontalRadius: 8,
                        verticalRadius: 8,
                        child: pw.Image(logoImage, height: 56, width: 56, fit: pw.BoxFit.cover),
                      ),
                    ),
                    pw.SizedBox(width: 14),
                  ],
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: templateType == 0 ? pw.CrossAxisAlignment.center : pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          payload.clinic.name.isNotEmpty ? payload.clinic.name : 'CLINIC NAME',
                          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: _brandTealDark),
                        ),
                        pw.SizedBox(height: 3),
                        pw.Text(
                          payload.doctor.name.isNotEmpty ? 'Dr. ${payload.doctor.name}' : 'DOCTOR NAME',
                          style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800),
                        ),
                        pw.SizedBox(height: 2),
                        if (payload.doctor.qualification.isNotEmpty)
                          pw.Text(
                            '${payload.doctor.qualification}${payload.doctor.specialization.isNotEmpty ? '  •  ${payload.doctor.specialization}' : ''}',
                            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                          ),
                        if (payload.doctor.registrationNumber.isNotEmpty)
                          pw.Text('Reg. No: ${payload.doctor.registrationNumber}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey500)),
                        pw.SizedBox(height: 4),
                        if (payload.clinic.address.isNotEmpty)
                          pw.Text(payload.clinic.address, style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                        if (payload.clinic.phone.isNotEmpty)
                          pw.Text('Tel: ${payload.clinic.phone}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                      ],
                    ),
                  ),
                ],
              ),

            if (templateType != 2) pw.SizedBox(height: 12),
            if (templateType != 2)
              pw.Divider(thickness: 1, color: PdfColor.fromInt(0xFFE2E8F0)),
            if (templateType != 2) pw.SizedBox(height: 12),

            // ── PATIENT INFO ──
            if (templateType != 0) ...[
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromInt(0xFFF8FAFC),
                  borderRadius: pw.BorderRadius.circular(4),
                  border: pw.Border.all(color: PdfColor.fromInt(0xFFE2E8F0)),
                ),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Patient: ${payload.patient.name}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                          if (config['show_age'] || config['show_sex'])
                            pw.Text(payload.patient.ageAndSex, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                          if (config['show_contact'])
                            pw.Text('Contact: ${payload.patient.phone}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                        ],
                      ),
                    ),
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        if (config['show_date'])
                          pw.Text('Date: ${payload.patient.date}', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
                        if (config['show_patient_id'])
                          pw.Text('ID: ${payload.patient.patientId}', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 14),
            ],

            // ── VISIT DETAILS ──
            if (untranslatedSymptoms.isNotEmpty || payload.content.diagnosisSummary.isNotEmpty) ...[
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (untranslatedSymptoms.isNotEmpty)
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Chief Complaints', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.SizedBox(height: 2),
                          pw.Text(untranslatedSymptoms, style: const pw.TextStyle(fontSize: 10)),
                        ],
                      ),
                    ),
                  if (untranslatedSymptoms.isNotEmpty && payload.content.diagnosisSummary.isNotEmpty)
                    pw.SizedBox(width: 20),
                  if (payload.content.diagnosisSummary.isNotEmpty)
                    pw.Expanded(
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text('Diagnosis', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.SizedBox(height: 2),
                          pw.Text(payload.content.diagnosisSummary, style: const pw.TextStyle(fontSize: 10)),
                        ],
                      ),
                    ),
                ],
              ),
              pw.SizedBox(height: 14),
            ],

            if (untranslatedInvestigation.isNotEmpty) ...[
              pw.Text('Investigations', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              pw.SizedBox(height: 2),
              pw.Text(untranslatedInvestigation, style: const pw.TextStyle(fontSize: 10)),
              pw.SizedBox(height: 14),
            ],

            // ── Rx SECTION ──
            pw.Container(
              padding: const pw.EdgeInsets.only(left: 10, top: 4, bottom: 4),
              decoration: const pw.BoxDecoration(
                border: pw.Border(left: pw.BorderSide(color: _brandTeal, width: 3)),
              ),
              child: pw.Text('Rx', style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, fontStyle: pw.FontStyle.italic, color: _brandTealDark)),
            ),
            pw.SizedBox(height: 12),

            if (payload.content.medicines.isEmpty)
              pw.Padding(padding: const pw.EdgeInsets.only(left: 14), child: pw.Text('No medicines prescribed.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)))
            else
              ...payload.content.medicines.asMap().entries.map((entry) {
                final idx = entry.key;
                final med = entry.value;
                final freq = ShortForms.expand(med.frequency);
                return pw.Container(
                  margin: const pw.EdgeInsets.only(bottom: 10),
                  padding: const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: pw.BoxDecoration(
                    color: idx % 2 == 0 ? PdfColor.fromInt(0xFFF8FAFC) : PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(3),
                  ),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        '${idx + 1}. ${med.originalName}  –  ${med.dosage}',
                        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
                      ),
                      pw.SizedBox(height: 3),
                      pw.Text(
                        '$freq  ×  ${med.duration}',
                        style: const pw.TextStyle(fontSize: 11, color: PdfColors.grey800),
                      ),
                      if (config['show_instructions'] && med.originalInstruction.isNotEmpty) ...[
                        pw.SizedBox(height: 2),
                        pw.Text(
                          '↳ ${med.originalInstruction}',
                          style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600, fontStyle: pw.FontStyle.italic),
                        ),
                      ],
                    ],
                  ),
                );
              }),

            pw.SizedBox(height: 18),

            // ── ADVICE ──
            if (payload.content.adviceLines.isNotEmpty) ...[
              pw.Text('Advice', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              pw.SizedBox(height: 4),
              ...payload.content.adviceLines.map((advice) => pw.Padding(
                padding: const pw.EdgeInsets.only(left: 8, bottom: 2),
                child: pw.Text('• $advice', style: const pw.TextStyle(fontSize: 10)),
              )),
              pw.SizedBox(height: 16),
            ],

            // ── FOLLOW UP ──
            if (payload.content.followUpNote.isNotEmpty) ...[
              pw.Text('Follow Up', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
              pw.SizedBox(height: 2),
              pw.Text(payload.content.followUpNote, style: const pw.TextStyle(fontSize: 10)),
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
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'Thank you for your visit.',
                          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500),
                        ),
                        pw.SizedBox(height: 2),
                        pw.Text(
                          'Generated by PulseDesk',
                          style: pw.TextStyle(fontSize: 7, color: PdfColors.grey400, fontStyle: pw.FontStyle.italic),
                        ),
                      ],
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
                        pw.Container(width: 100, height: 0.5, color: PdfColors.grey400),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          payload.doctor.name.isNotEmpty ? 'Dr. ${payload.doctor.name}' : 'Doctor Signature',
                          style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
                        ),
                      ],
                    )
                ],
              ),
              pw.SizedBox(height: 8),
              pw.Divider(thickness: 0.5, color: PdfColor.fromInt(0xFFE2E8F0)),
              pw.SizedBox(height: 4),
              pw.Center(
                child: pw.Text(
                  'Page ${context.pageNumber} of ${context.pagesCount}',
                  style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey400),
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

  /// Generates the prescription PDF and immediately opens the native OS
  /// share sheet so the doctor can send it via WhatsApp, email, etc.
  ///
  /// The PDF is written to the device's temporary directory before sharing.
  static Future<void> generateAndSharePrescription(
    Patient patient,
    Visit visit,
    List<Medicine> medicines, {
    String? targetLanguage,
  }) async {
    final pdfBytes = await generatePrescription(
      patient,
      visit,
      medicines,
      targetLanguage: targetLanguage,
    );

    final tempDir = await getTemporaryDirectory();
    final safeName =
        patient.name.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    final dateStr = visit.date.split('T').first;
    final filePath = '${tempDir.path}/prescription_${safeName}_$dateStr.pdf';
    final file = File(filePath);
    await file.writeAsBytes(pdfBytes);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(filePath)],
        subject: 'Prescription – ${patient.name} ($dateStr)',
      ),
    );
  }
}
