import 'package:clinic_domain/models/report.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/patient_dashboard_provider.dart';

class PatientRecordsScreen extends StatelessWidget {
  const PatientRecordsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PatientDashboardProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('Health Vault')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showUploadSheet(context),
        icon: const Icon(Icons.upload_file),
        label: const Text('Upload Record'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Container(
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
          const SizedBox(height: AppSpacing.md),
          if (provider.records.isEmpty)
            const EmptyStateCard(
              icon: Icons.folder_off,
              title: 'No records yet',
              message: 'Upload your first report or prescription to begin.',
            )
          else
            ...provider.records.map(_buildRecordCard),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }

  Widget _buildRecordCard(Report record) {
    final categoryLabel = Report.categoryLabel(record.category);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DashboardCard(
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
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take Photo'),
                onTap: () => Navigator.of(context).pop(),
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined),
                title: const Text('Upload PDF'),
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        );
      },
    );
  }
}
