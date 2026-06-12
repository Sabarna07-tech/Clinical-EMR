import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:clinic_domain/models/invoice.dart';
import 'package:clinic_domain/models/invoice_item.dart';
import '../services/settings_service.dart';
import 'package:clinic_local_cache/database_helper.dart';

class ReceiptPdfService {
  // ── Brand colors ──
  static const _brandPrimary = PdfColor.fromInt(0xFF2563EB);
  static const _brandTeal = PdfColor.fromInt(0xFF14B8A6);
  static const _brandTealDark = PdfColor.fromInt(0xFF0F766E);
  static const _slate100 = PdfColor.fromInt(0xFFF1F5F9);
  static const _slate200 = PdfColor.fromInt(0xFFE2E8F0);

  static Future<Uint8List> generateReceipt({
    required Invoice invoice,
    required List<InvoiceItem> items,
    required String patientName,
    required String paymentMode,
  }) async {
    final pdf = pw.Document();
    final db = DatabaseHelper.instance;
    final clinic = await db.getClinicProfile();
    final legacyProfile = await SettingsService.getClinicProfile();

    final profile = {
      'logo_path': clinic?.logoPath ?? '',
      'clinic_name': clinic?.clinicName ?? '',
      'clinic_address': clinic?.clinicAddress ?? '',
      'clinic_phone': clinic?.clinicPhone ?? '',
      'footer_text': legacyProfile['footer_text'] ?? '',
    };

    // Load logo if available
    pw.MemoryImage? logoImage;
    if (profile['logo_path']!.isNotEmpty) {
      final file = File(profile['logo_path']!);
      if (file.existsSync()) logoImage = pw.MemoryImage(file.readAsBytesSync());
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a5,
        margin: const pw.EdgeInsets.all(28),
        theme: pw.ThemeData.withFont(
          base: await PdfGoogleFonts.notoSansRegular(),
          bold: await PdfGoogleFonts.notoSansBold(),
        ),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // ── Accent Bar ──
              pw.Container(
                height: 3,
                decoration: const pw.BoxDecoration(
                  gradient: pw.LinearGradient(colors: [_brandPrimary, _brandTeal]),
                ),
              ),
              pw.SizedBox(height: 14),

              // ── Header ──
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logoImage != null)
                    pw.Container(
                      width: 44,
                      height: 44,
                      margin: const pw.EdgeInsets.only(right: 10),
                      child: pw.ClipRRect(
                        horizontalRadius: 6,
                        verticalRadius: 6,
                        child: pw.Image(logoImage, fit: pw.BoxFit.cover),
                      ),
                    ),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          profile['clinic_name']!.isNotEmpty ? profile['clinic_name']! : 'Clinic',
                          style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: _brandTealDark),
                        ),
                        if (profile['clinic_address']!.isNotEmpty)
                          pw.Text(profile['clinic_address']!, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                        if (profile['clinic_phone']!.isNotEmpty)
                          pw.Text('Tel: ${profile['clinic_phone']}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                      ],
                    ),
                  ),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: pw.BoxDecoration(
                      color: _slate100,
                      borderRadius: pw.BorderRadius.circular(4),
                      border: pw.Border.all(color: _slate200),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('RECEIPT', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: _brandTealDark)),
                        pw.SizedBox(height: 2),
                        pw.Text('#${invoice.id}', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                        pw.Text(invoice.invoiceDate, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500)),
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 0.5, color: _slate200),
              pw.SizedBox(height: 10),

              // ── Patient Info ──
              pw.Text('Patient: $patientName', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 12),

              // ── Item Table ──
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(color: _brandTealDark),
                rowDecoration: pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(color: _slate200, width: 0.5)),
                ),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.centerLeft,
                  2: pw.Alignment.centerLeft,
                  3: pw.Alignment.centerRight,
                },
                headers: ['#', 'Description', 'Type', 'Amount (₹)'],
                columnWidths: {
                  0: const pw.FixedColumnWidth(24),
                  1: const pw.FlexColumnWidth(3),
                  2: const pw.FlexColumnWidth(1.5),
                  3: const pw.FlexColumnWidth(1.2),
                },
                data: items.asMap().entries.map((e) => [
                  '${e.key + 1}',
                  e.value.description,
                  e.value.itemType,
                  e.value.amount.toStringAsFixed(2),
                ]).toList(),
              ),
              pw.SizedBox(height: 14),

              // ── Totals ──
              pw.Container(
                alignment: pw.Alignment.centerRight,
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    _pdfTotalRow('Subtotal', invoice.subtotal),
                    if (invoice.discountAmount > 0) ...[
                      _pdfTotalRow('Discount', -invoice.discountAmount),
                      if (invoice.discountReason != null && invoice.discountReason!.isNotEmpty)
                        pw.Padding(
                          padding: const pw.EdgeInsets.only(bottom: 4),
                          child: pw.Text('(${invoice.discountReason})', style: pw.TextStyle(fontSize: 7, color: PdfColors.grey500, fontStyle: pw.FontStyle.italic)),
                        ),
                    ],
                    pw.Container(width: 160, child: pw.Divider(thickness: 0.5, color: _slate200)),
                    _pdfTotalRow('Total', invoice.totalAmount, bold: true, color: _brandTealDark),
                  ],
                ),
              ),
              pw.SizedBox(height: 14),

              // ── Payment Info ──
              pw.Row(
                children: [
                  pw.Expanded(
                    child: pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: pw.BoxDecoration(
                        color: _slate100,
                        borderRadius: pw.BorderRadius.circular(4),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('Payment Mode', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                          pw.Text(paymentMode.toUpperCase(), style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: pw.BoxDecoration(
                      color: invoice.status == 'paid' ? PdfColor.fromInt(0xFFDCFCE7) : PdfColor.fromInt(0xFFFEF3C7),
                      borderRadius: pw.BorderRadius.circular(4),
                    ),
                    child: pw.Text(
                      invoice.status.toUpperCase(),
                      style: pw.TextStyle(
                        fontSize: 9,
                        fontWeight: pw.FontWeight.bold,
                        color: invoice.status == 'paid' ? PdfColor.fromInt(0xFF166534) : PdfColor.fromInt(0xFF92400E),
                      ),
                    ),
                  ),
                ],
              ),

              pw.Spacer(),

              // ── Footer ──
              pw.Divider(thickness: 0.5, color: _slate200),
              pw.SizedBox(height: 4),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      profile['footer_text']!.isNotEmpty ? profile['footer_text']! : 'Thank you for your visit.',
                      style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
                    ),
                  ),
                  pw.Text(
                    'Generated by PulseDesk',
                    style: pw.TextStyle(fontSize: 7, color: PdfColors.grey400, fontStyle: pw.FontStyle.italic),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _pdfTotalRow(String label, double amount, {bool bold = false, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.end,
        children: [
          pw.SizedBox(
            width: 80,
            child: pw.Text(label, style: pw.TextStyle(fontSize: 9, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color)),
          ),
          pw.SizedBox(
            width: 80,
            child: pw.Text(
              '₹${amount.toStringAsFixed(2)}',
              style: pw.TextStyle(fontSize: 9, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal, color: color),
              textAlign: pw.TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  static Future<void> printReceipt({
    required Invoice invoice,
    required List<InvoiceItem> items,
    required String patientName,
    required String paymentMode,
  }) async {
    final bytes = await generateReceipt(
      invoice: invoice,
      items: items,
      patientName: patientName,
      paymentMode: paymentMode,
    );
    await Printing.sharePdf(bytes: bytes, filename: 'receipt_${invoice.id}.pdf');
  }
}
