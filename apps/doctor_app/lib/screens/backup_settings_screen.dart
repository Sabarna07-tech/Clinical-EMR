import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

import 'package:intl/intl.dart';

import '../services/backup_service.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';

class BackupSettingsScreen extends StatefulWidget {
  const BackupSettingsScreen({super.key});

  @override
  State<BackupSettingsScreen> createState() => _BackupSettingsScreenState();
}

class _BackupSettingsScreenState extends State<BackupSettingsScreen> {
  bool _isAutoBackupEnabled = false;
  bool _isProcessing = false;
  String? _lastBackupDate;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final enabled = await BackupService.isAutoBackupEnabled();
    final lastDate = await BackupService.getLastBackupDate();
    setState(() {
      _isAutoBackupEnabled = enabled;
      _lastBackupDate = lastDate;
    });
  }

  Future<void> _toggleAutoBackup(bool value) async {
    await BackupService.setAutoBackup(value);
    setState(() {
      _isAutoBackupEnabled = value;
    });
  }

  Future<void> _exportJson() async {
    setState(() => _isProcessing = true);
    try {
      final dir = await BackupService.getBackupDirectory();
      final path = '${dir.path}/clinic_export.json';
      final file = await BackupService.exportJson(path);

      if (mounted) {
        _lastBackupDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('JSON Exported to: ${file.path}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export Failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _createZipBackup() async {
    setState(() => _isProcessing = true);
    try {
      final file = await BackupService.executeBackup();
      if (mounted) {
        _lastBackupDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup created at: ${file.path}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Backup Failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _restoreZipBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );

    if (result != null && result.files.single.path != null) {
      if (!mounted) return;
      
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Confirm Restore'),
          content: const Text(
            'Restoring a backup will ERASE your current data and replace it entirely with the backup data. Are you sure you want to proceed?'
          ),
          actions: [
            GhostButton(
              onPressed: () => Navigator.pop(ctx, false),
              text: 'Cancel',
            ),
            PrimaryButton(
              onPressed: () => Navigator.pop(ctx, true),
              text: 'ERASE & RESTORE',
              backgroundColor: AppColors.error,
              isFullWidth: false,
            ),
          ],
        ),
      );

      if (confirm == true) {
        setState(() => _isProcessing = true);
        try {
          final file = File(result.files.single.path!);
          await BackupService.restoreBackup(file);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Restore Successful! Please restart the app.')),
            );
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Restore Failed: $e')),
            );
          }
        } finally {
          if (mounted) setState(() => _isProcessing = false);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Backup & Restore'),
      ),
      body: _isProcessing 
        ? const Center(child: CircularProgressIndicator()) 
        : ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              SwitchListTile(
                title: const Text('Auto Daily Backup'),
                subtitle: const Text('Automatically backup data when the app opens once per day.'),
                value: _isAutoBackupEnabled,
                onChanged: _toggleAutoBackup,
                activeTrackColor: AppColors.secondary,
              ),
              const Divider(height: AppSpacing.xl),
              SectionHeader(
                title: 'Manual Backup',
                actionWidget: _lastBackupDate != null ? _buildBackupBadge() : null,
              ),
              if (_lastBackupDate == null)
                const Padding(
                  padding: EdgeInsets.only(top: 4.0),
                  child: Text('No backup recorded yet.', style: TextStyle(color: Colors.grey, fontSize: 13)),
                ),
              const SizedBox(height: AppSpacing.md),
              PrimaryButton(
                onPressed: _createZipBackup,
                icon: Icons.archive,
                text: 'Create Full ZIP Backup',
                isFullWidth: true,
              ),
              const SizedBox(height: AppSpacing.md),
              PrimaryButton(
                onPressed: _exportJson,
                icon: Icons.data_object,
                text: 'Export Raw JSON Data',
                backgroundColor: AppColors.textTertiary,
                isFullWidth: true,
              ),
              const SizedBox(height: AppSpacing.xl),
              const Divider(height: AppSpacing.xl),
              const SectionHeader(title: 'Restore'),
              SecondaryButton(
                onPressed: _restoreZipBackup,
                icon: Icons.unarchive,
                text: 'Restore from ZIP Backup',
                sideColor: AppColors.errorBg,
                foregroundColor: AppColors.error,
                isFullWidth: true,
              ),
            ],
          ),
    );
  }

  Widget _buildBackupBadge() {
    if (_lastBackupDate == null) return const SizedBox.shrink();
    
    final lastDate = DateFormat('yyyy-MM-dd').parse(_lastBackupDate!);
    final diff = DateTime.now().difference(lastDate).inDays;
    
    final isStale = diff > 7;
    final label = isStale ? 'Last Backup: $_lastBackupDate ($diff days ago)' : 'Last Backup: $_lastBackupDate';
    if (isStale) {
      return StatusChip.error(label);
    } else {
      return StatusChip.success(label);
    }
  }
}
