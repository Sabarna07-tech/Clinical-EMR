import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';

class PilotFeedbackScreen extends StatefulWidget {
  const PilotFeedbackScreen({super.key});

  @override
  State<PilotFeedbackScreen> createState() => _PilotFeedbackScreenState();
}

class _PilotFeedbackScreenState extends State<PilotFeedbackScreen> {
  final _feedbackController = TextEditingController();
  bool _isSaving = false;

  Future<void> _saveFeedback() async {
    if (_feedbackController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter feedback first.')));
      return;
    }

    setState(() => _isSaving = true);
    try {
      final info = await PackageInfo.fromPlatform();
      final appDocDir = await getApplicationDocumentsDirectory();
      
      final feedbackDir = Directory(p.join(appDocDir.path, 'pilot_feedback'));
      if (!await feedbackDir.exists()) {
        await feedbackDir.create(recursive: true);
      }

      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final fileName = 'feedback_$timestamp.json';
      final file = File(p.join(feedbackDir.path, fileName));

      final feedbackData = {
        'timestamp': DateTime.now().toIso8601String(),
        'app_version': info.version,
        'build_number': info.buildNumber,
        'os': Platform.operatingSystem,
        'os_version': Platform.operatingSystemVersion,
        'feedback_text': _feedbackController.text.trim(),
      };

      await file.writeAsString(jsonEncode(feedbackData));

      if (mounted) {
        _feedbackController.clear();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Feedback saved locally at ${file.path}'),
          duration: const Duration(seconds: 4),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to save feedback: $e')));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Pilot Feedback')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DashboardCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              color: AppColors.primary.withValues(alpha: 0.05),
              child: const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.volunteer_activism, color: AppColors.primary),
                      SizedBox(width: AppSpacing.sm),
                      Text('Pilot Testing Phase', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primary)),
                    ],
                  ),
                  SizedBox(height: AppSpacing.sm),
                  Text('Thank you for testing the PulseDesk app. Please log any bugs, feature requests, or UX issues below. This feedback will be saved securely on your device for manual export.'),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _feedbackController,
              maxLines: 8,
              decoration: const InputDecoration(
                labelText: 'Your Feedback / Notes',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
                hintText: 'Describe what happened, what you expected, or any ideas you have...',
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            PrimaryButton(
              onPressed: _isSaving ? () {} : _saveFeedback,
              icon: Icons.save,
              text: _isSaving ? 'Saving...' : 'Save Feedback Locally',
              isFullWidth: true,
            ),
          ],
        ),
      ),
    );
  }
}
