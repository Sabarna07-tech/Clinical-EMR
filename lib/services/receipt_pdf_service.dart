import 'dart:io';
import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/invoice.dart';
import '../models/invoice_item.dart';
import '../services/settings_service.dart';
import '../services/database_helper.dart';

class ReceiptPdfService {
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
        margin: const pw.EdgeInsets.all(24),
        build: (context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              // Header
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  if (logoImage != null)
                    pw.Container(
                      width: 50,
                      height: 50,
                      margin: const pw.EdgeInsets.only(right: 12),
                      child: pw.Image(logoImage),
                    ),
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          profile['clinic_name'] ?? 'Clinic',
                          style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
                        ),
                        if (profile['clinic_address']!.isNotEmpty)
                          pw.Text(profile['clinic_address']!, style: const pw.TextStyle(fontSize: 9)),
                        if (profile['clinic_phone']!.isNotEmpty)
                          pw.Text('Phone: ${profile['clinic_phone']}', style: const pw.TextStyle(fontSize: 9)),
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('RECEIPT', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                      pw.Text('#${invoice.id}', style: const pw.TextStyle(fontSize: 10)),
                      pw.Text('Date: ${invoice.invoiceDate}', style: const pw.TextStyle(fontSize: 9)),
                    ],
                  ),
                ],
              ),
              pw.Divider(),
              pw.SizedBox(height: 8),

              // Patient Info
              pw.Text('Patient: $patientName', style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 12),

              // Item Table
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
                cellStyle: const pw.TextStyle(fontSize: 10),
                headerDecoration: pw.BoxDecoration(color: PdfColor.fromHex('#E0F2F1')),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                headers: ['#', 'Description', 'Type', 'Amount'],
                columnWidths: {
                  0: const pw.FixedColumnWidth(25),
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
              pw.SizedBox(height: 12),

              // Totals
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
                          child: pw.Text('(${invoice.discountReason})', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                        ),
                    ],
                    pw.Divider(),
                    _pdfTotalRow('Total', invoice.totalAmount, bold: true),
                  ],
                ),
              ),
              pw.SizedBox(height: 12),

              // Payment Info
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: PdfColor.fromHex('#E8F5E9'),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Payment Mode:', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    pw.Text(paymentMode.toUpperCase(), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                decoration: pw.BoxDecoration(
                  color: invoice.status == 'paid' ? PdfColor.fromHex('#E8F5E9') : PdfColor.fromHex('#FFF3E0'),
                  borderRadius: pw.BorderRadius.circular(4),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('Status:', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                    pw.Text(invoice.status.toUpperCase(), style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),

              pw.Spacer(),

              // Footer
              pw.Divider(),
              pw.Text(
                profile['footer_text']!.isNotEmpty ? profile['footer_text']! : 'Thank you for your visit!',
                style: const pw.TextStyle(fontSize: 9),
                textAlign: pw.TextAlign.center,
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _pdfTotalRow(String label, double amount, {bool bold = false}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.end,
        children: [
          pw.SizedBox(
            width: 80,
            child: pw.Text(label, style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          ),
          pw.SizedBox(
            width: 80,
            child: pw.Text(
              amount.toStringAsFixed(2),
              style: pw.TextStyle(fontSize: 10, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal),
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
