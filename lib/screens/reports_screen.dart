import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:printing/printing.dart';
import 'package:image/image.dart' as img;
import '../models/report.dart';
import '../services/database_helper.dart';

class ReportsScreen extends StatefulWidget {
  final int patientId;
  final int? visitId;

  const ReportsScreen({Key? key, required this.patientId, this.visitId}) : super(key: key);

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Report> _reports = [];
  bool _isLoading = true;
  String _categoryFilter = 'all';

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    setState(() => _isLoading = true);
    List<Report> reports;
    if (_categoryFilter == 'all') {
      if (widget.visitId != null) {
        reports = await DatabaseHelper.instance.getReportsForVisit(widget.visitId!);
      } else {
        reports = await DatabaseHelper.instance.getReportsForPatient(widget.patientId);
      }
    } else {
      reports = await DatabaseHelper.instance.getReportsFiltered(
        patientId: widget.patientId,
        category: _categoryFilter,
      );
    }
    if (mounted) setState(() { _reports = reports; _isLoading = false; });
  }

  Future<String> _copyToInternal(String originalPath) async {
    final appDocDir = await getApplicationDocumentsDirectory();
    final reportsDir = Directory(p.join(appDocDir.path, 'clinic_reports'));
    if (!await reportsDir.exists()) await reportsDir.create(recursive: true);

    final ext = p.extension(originalPath);
    final uniqueName = '${DateTime.now().millisecondsSinceEpoch}$ext';
    final newPath = p.join(reportsDir.path, uniqueName);

    await File(originalPath).copy(newPath);
    return newPath;
  }

  Future<void> _addReportWithMeta(List<String> filePaths) async {
    if (filePaths.isEmpty) return;

    // Show category & notes dialog
    String category = 'other';
    final notesController = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Attach ${filePaths.length} file(s)'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: Report.categories.map((c) =>
                  DropdownMenuItem(value: c, child: Text(Report.categoryLabel(c)))
                ).toList(),
                onChanged: (val) => setDialogState(() => category = val!),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                decoration: const InputDecoration(labelText: 'Notes (optional)'),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Attach')),
          ],
        ),
      ),
    );

    if (confirmed != true) { notesController.dispose(); return; }

    for (var path in filePaths) {
      final internalPath = await _copyToInternal(path);
      final ext = p.extension(path).toLowerCase();
      final type = (ext == '.pdf') ? 'Document' : 'Image';

      final report = Report(
        patientId: widget.patientId,
        visitId: widget.visitId,
        filePath: internalPath,
        reportType: type,
        date: DateTime.now().toIso8601String(),
        category: category,
        notes: notesController.text.trim(),
      );
      await DatabaseHelper.instance.insertReport(report);
    }
    notesController.dispose();
    _loadReports();
  }

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'png', 'jpeg'],
        allowMultiple: true,
      );
      if (result != null) {
        final paths = result.files
            .where((f) => f.path != null)
            .map((f) => f.path!)
            .toList();
        await _addReportWithMeta(paths);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pick failed: $e')));
      }
    }
  }

  Future<void> _scanDocument() async {
    try {
      final picker = ImagePicker();
      final photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 95);
      if (photo == null) return;

      // Crop
      final cropped = await ImageCropper().cropImage(
        sourcePath: photo.path,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Crop Document',
            toolbarColor: Colors.teal,
            toolbarWidgetColor: Colors.white,
            lockAspectRatio: false,
          ),
        ],
      );

      final finalPath = cropped?.path ?? photo.path;

      // Ask for enhancement
      if (mounted) {
        final enhanceChoice = await showDialog<String>(
          context: context,
          builder: (ctx) => SimpleDialog(
            title: const Text('Enhance Image?'),
            children: [
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'none'),
                child: const Text('No Enhancement'),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'contrast'),
                child: const Text('Increase Contrast'),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'grayscale'),
                child: const Text('Convert to Grayscale'),
              ),
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, 'both'),
                child: const Text('Grayscale + Contrast'),
              ),
            ],
          ),
        );

        String processedPath = finalPath;
        if (enhanceChoice != null && enhanceChoice != 'none') {
          processedPath = await _processImage(finalPath, enhanceChoice);
        }

        await _addReportWithMeta([processedPath]);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Scan failed: $e')));
      }
    }
  }

  Future<String> _processImage(String path, String mode) async {
    final bytes = await File(path).readAsBytes();
    var image = img.decodeImage(bytes);
    if (image == null) return path;

    if (mode == 'grayscale' || mode == 'both') {
      image = img.grayscale(image);
    }
    if (mode == 'contrast' || mode == 'both') {
      image = img.adjustColor(image, contrast: 1.5);
    }

    final appDocDir = await getApplicationDocumentsDirectory();
    final outPath = p.join(appDocDir.path, 'clinic_reports', 'scan_${DateTime.now().millisecondsSinceEpoch}.jpg');
    await File(outPath).writeAsBytes(img.encodeJpg(image, quality: 90));
    return outPath;
  }

  void _openPreview(Report report) {
    if (report.isPdf) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(report.filePath.split(Platform.pathSeparator).last)),
            body: PdfPreview(
              build: (_) => File(report.filePath).readAsBytes(),
              canChangePageFormat: false,
              canChangeOrientation: false,
              canDebug: false,
            ),
          ),
        ),
      );
    } else if (report.isImage) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              backgroundColor: Colors.black,
              title: Text(Report.categoryLabel(report.category)),
            ),
            body: InteractiveViewer(
              child: Center(
                child: Image.file(File(report.filePath)),
              ),
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.visitId != null ? 'Visit Reports' : 'Patient Reports'),
      ),
      body: Column(
        children: [
          // Filter bar
          Padding(
            padding: const EdgeInsets.all(12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _filterChip('All', 'all'),
                  ...Report.categories.map((c) => _filterChip(Report.categoryLabel(c), c)),
                ],
              ),
            ),
          ),
          // Reports list
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _reports.isEmpty
                    ? const Center(child: Text('No reports found.', style: TextStyle(fontSize: 16)))
                    : ListView.builder(
                        itemCount: _reports.length,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        itemBuilder: (context, index) {
                          final report = _reports[index];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: InkWell(
                              onTap: () => _openPreview(report),
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    // Thumbnail
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(8),
                                      child: SizedBox(
                                        width: 60,
                                        height: 60,
                                        child: report.isImage
                                            ? Image.file(
                                                File(report.filePath),
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    const Icon(Icons.broken_image, size: 40),
                                              )
                                            : Container(
                                                color: Colors.red.shade50,
                                                child: const Icon(Icons.picture_as_pdf, color: Colors.red, size: 36),
                                              ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    // Info
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            Report.categoryLabel(report.category),
                                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            report.date.split('T').first,
                                            style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                                          ),
                                          if (report.notes.isNotEmpty)
                                            Padding(
                                              padding: const EdgeInsets.only(top: 4),
                                              child: Text(
                                                report.notes,
                                                style: TextStyle(color: Colors.grey.shade700, fontSize: 13),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    // Category chip
                                    Chip(
                                      label: Text(
                                        report.reportType,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                      backgroundColor: report.isImage ? Colors.blue.shade50 : Colors.red.shade50,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton(
            heroTag: 'scan',
            onPressed: _scanDocument,
            backgroundColor: Colors.teal.shade700,
            child: const Icon(Icons.document_scanner),
            tooltip: 'Scan Document',
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'camera',
            onPressed: () async {
              final picker = ImagePicker();
              final photo = await picker.pickImage(source: ImageSource.camera);
              if (photo != null) await _addReportWithMeta([photo.path]);
            },
            backgroundColor: Colors.teal.shade300,
            child: const Icon(Icons.camera_alt),
            tooltip: 'Take Photo',
          ),
          const SizedBox(height: 12),
          FloatingActionButton(
            heroTag: 'file',
            onPressed: _pickFiles,
            child: const Icon(Icons.attach_file),
            tooltip: 'Pick Files',
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    final isSelected = _categoryFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: isSelected,
        selectedColor: Colors.teal.shade200,
        onSelected: (sel) {
          if (sel) {
            setState(() => _categoryFilter = value);
            _loadReports();
          }
        },
      ),
    );
  }
}
