import 'dart:io';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class AnalyticsExportService {
  /// Export data as CSV and share
  static Future<void> exportCsv({
    required String reportName,
    required List<String> headers,
    required List<List<String>> rows,
  }) async {
    final buffer = StringBuffer();
    buffer.writeln(headers.join(','));
    for (var row in rows) {
      buffer.writeln(row.map((c) => '"${c.replaceAll('"', '""')}"').join(','));
    }

    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, '${reportName.replaceAll(' ', '_')}.csv'));
    await file.writeAsString(buffer.toString());

    await SharePlus.instance.share(
      ShareParams(files: [XFile(file.path)], text: reportName),
    );
  }

  /// Export data as PDF table and share
  static Future<void> exportPdf({
    required String reportName,
    required List<String> headers,
    required List<List<String>> rows,
    String? subtitle,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text(reportName, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
          ),
          if (subtitle != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 12),
              child: pw.Text(subtitle, style: const pw.TextStyle(fontSize: 12)),
            ),
          pw.TableHelper.fromTextArray(
            headers: headers,
            data: rows,
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10),
            cellStyle: const pw.TextStyle(fontSize: 9),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey300),
            cellAlignments: {for (var i = 0; i < headers.length; i++) i: pw.Alignment.centerLeft},
          ),
          pw.SizedBox(height: 20),
          pw.Text(
            'Generated on ${DateTime.now().toString().split('.').first}',
            style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
          ),
        ],
      ),
    );

    final bytes = await pdf.save();
    await Printing.sharePdf(bytes: bytes, filename: '${reportName.replaceAll(' ', '_')}.pdf');
  }
}
