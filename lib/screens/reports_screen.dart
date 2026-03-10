import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import '../models/report.dart';
import '../services/database_helper.dart';

class ReportsScreen extends StatefulWidget {
  final int visitId;

  const ReportsScreen({Key? key, required this.visitId}) : super(key: key);

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<Report> _reports = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    final reports = await DatabaseHelper.instance.getReportsForVisit(
      widget.visitId,
    );
    setState(() {
      _reports = reports;
      _isLoading = false;
    });
  }

  Future<void> _pickFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'png', 'jpeg'],
      );

      if (result != null && result.files.single.path != null) {
        await _saveReport(result.files.single.path!, 'Document');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to pick file: $e')));
      }
    }
  }

  Future<void> _takePhoto() async {
    try {
      final ImagePicker picker = ImagePicker();
      final XFile? photo = await picker.pickImage(source: ImageSource.camera);

      if (photo != null) {
        await _saveReport(photo.path, 'Image');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to take photo: $e')));
      }
    }
  }

  Future<void> _saveReport(String originalPath, String type) async {
    try {
      // Create reports directory if it doesn't exist
      final appDocDir = await getApplicationDocumentsDirectory();
      final reportsDir = Directory(p.join(appDocDir.path, 'clinic_reports'));
      if (!await reportsDir.exists()) {
        await reportsDir.create(recursive: true);
      }

      // Generate a unique filename and copy the file
      final extension = p.extension(originalPath);
      final uniqueFilename = '${DateTime.now().millisecondsSinceEpoch}$extension';
      final newFilePath = p.join(reportsDir.path, uniqueFilename);
      
      final originalFile = File(originalPath);
      await originalFile.copy(newFilePath);

      // Save the new internal path to the database
      final report = Report(
        visitId: widget.visitId,
        filePath: newFilePath,
        reportType: type,
        date: DateTime.now().toIso8601String(),
      );
      await DatabaseHelper.instance.insertReport(report);
      _loadReports();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save file internally: $e'))
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Visit Reports')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _reports.isEmpty
          ? const Center(child: Text('No reports attached.'))
          : ListView.builder(
              itemCount: _reports.length,
              itemBuilder: (context, index) {
                final report = _reports[index];
                final isImage =
                    report.reportType == 'Image' ||
                    report.filePath.toLowerCase().endsWith('.jpg') ||
                    report.filePath.toLowerCase().endsWith('.png');
                return Card(
                  margin: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  child: ListTile(
                    leading: Icon(
                      isImage ? Icons.image : Icons.picture_as_pdf,
                      color: Colors.teal,
                    ),
                    title: Text(
                      report.filePath.split(Platform.pathSeparator).last,
                    ),
                    subtitle: Text(report.date.split('T').first),
                    trailing: IconButton(
                      icon: const Icon(Icons.open_in_new),
                      onPressed: () {
                        // File opening logic can be implemented here (e.g. open_file package)
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'File viewer not implemented in basic version',
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          FloatingActionButton(
            heroTag: 'camera',
            onPressed: _takePhoto,
            backgroundColor: Colors.teal.shade300,
            child: const Icon(Icons.camera_alt),
          ),
          const SizedBox(height: 16),
          FloatingActionButton(
            heroTag: 'file',
            onPressed: _pickFile,
            child: const Icon(Icons.attach_file),
          ),
        ],
      ),
    );
  }
}
