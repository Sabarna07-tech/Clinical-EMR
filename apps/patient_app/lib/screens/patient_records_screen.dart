import 'package:clinic_domain/models/report.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../providers/patient_dashboard_provider.dart';

class PatientRecordsScreen extends StatefulWidget {
  final String? initialFilter;
  const PatientRecordsScreen({super.key, this.initialFilter});

  @override
  State<PatientRecordsScreen> createState() => _PatientRecordsScreenState();
}

class _PatientRecordsScreenState extends State<PatientRecordsScreen> {
  // Bumped after an upload to force AsyncStateView to remount (and therefore
  // refetch), since it otherwise only refetches on its own internal Retry tap.
  int _refreshGeneration = 0;

  Future<List<Report>> _fetchRecords() async {
    final provider = context.read<PatientDashboardProvider>();
    // loadRecords() lets a failure (dropped connection, expired session)
    // propagate rather than swallowing it, so AsyncStateView's error+retry
    // path is reachable instead of the screen silently showing stale/empty
    // data.
    await provider.loadRecords();
    final all = provider.records;
    return widget.initialFilter == null
        ? all
        : all.where((r) => r.category == widget.initialFilter).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.initialFilter == 'prescription_copy' ? 'My Prescriptions' : 'Health Vault')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showUploadSheet(context),
        icon: const Icon(Icons.upload_file),
        label: const Text('Upload Record'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: AppRadius.lgBorder,
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: AppRadius.mdBorder,
                    ),
                    child: const Icon(
                      Icons.lock_outline,
                      color: AppColors.textInverse,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Secure Records Vault',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: AppColors.textInverse),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          'Your reports and prescriptions are organized and encrypted.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textInverse.withValues(alpha: 0.92),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: AsyncStateView<List<Report>>(
              key: ValueKey(_refreshGeneration),
              fetch: _fetchRecords,
              errorMessage: 'Could not load your records. Please try again.',
              emptyBuilder: (context) => const Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: EmptyStateCard(
                  icon: Icons.folder_off,
                  title: 'No records yet',
                  message: 'Upload your first report or prescription to begin.',
                ),
              ),
              builder: (context, records) => ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  0,
                  AppSpacing.md,
                  AppSpacing.xxl,
                ),
                children: records
                    .map((record) => _buildRecordCard(context, record))
                    .toList(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRecordCard(BuildContext context, Report record) {
    final categoryLabel = Report.categoryLabel(record.category);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DashboardCard(
        onTap: () => _handleRecordTap(context, record),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: _categoryColor(record.category).withValues(alpha: 0.12),
                borderRadius: AppRadius.mdBorder,
              ),
              child: Icon(
                _categoryIcon(record.category),
                color: _categoryColor(record.category),
                size: 20,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(record.reportType),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    categoryLabel,
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    record.date,
                    style: const TextStyle(color: AppColors.textTertiary),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleRecordTap(BuildContext context, Report record) {
    final visitId = record.visitId;
    if (visitId == null || visitId.trim().isEmpty) {
      return;
    }

    final translatedInstructions = _translateInstructions(record.notes);
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Visit #$visitId',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  record.reportType,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  translatedInstructions,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _translateInstructions(String input) {
    final normalized = input.trim();
    if (normalized.isEmpty) {
      return 'No prescription instructions available for this visit.';
    }

    return normalized
        .replaceAll(' OD ', ' once daily ')
        .replaceAll(' BD ', ' twice daily ')
        .replaceAll(' TDS ', ' three times daily ')
        .replaceAll(' HS ', ' at bedtime ');
  }

  IconData _categoryIcon(String category) {
    return switch (category) {
      'lab_report' => Icons.science,
      'xray' => Icons.medical_information,
      'prescription_copy' => Icons.description,
      'discharge_paper' => Icons.assignment_turned_in,
      _ => Icons.insert_drive_file,
    };
  }

  Color _categoryColor(String category) {
    return switch (category) {
      'lab_report' => AppColors.secondary,
      'xray' => AppColors.warning,
      'prescription_copy' => AppColors.primary,
      'discharge_paper' => AppColors.success,
      _ => AppColors.info,
    };
  }

  Future<void> _showUploadSheet(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take Photo'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _takePhoto(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: const Text('Upload PDF'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _uploadPdf(context);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _takePhoto(BuildContext context) async {
    final picker = ImagePicker();
    final image = await picker.pickImage(source: ImageSource.camera);
    if (image == null) return;

    if (!context.mounted) return;
    final provider = context.read<PatientDashboardProvider>();

    // In a real app we'd prompt for title/category, here we hardcode for demo
    await provider.uploadRecord(image.path, 'Camera Upload', 'other');
    if (mounted) setState(() => _refreshGeneration++);
  }

  Future<void> _uploadPdf(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );

    if (result == null || result.files.single.path == null) return;

    if (!context.mounted) return;
    final provider = context.read<PatientDashboardProvider>();

    await provider.uploadRecord(result.files.single.path!, 'Document Upload', 'other');
    if (mounted) setState(() => _refreshGeneration++);
  }
}
