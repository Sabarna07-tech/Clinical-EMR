import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/visit.dart';
import '../providers/ai_provider.dart';
import '../providers/auth_provider.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/pdf_service.dart';
import '../services/settings_service.dart';
import '../services/audit_service.dart';
import 'add_visit_screen.dart';
import 'reports_screen.dart';
import 'add_appointment_screen.dart';
import 'create_invoice_screen.dart';
import 'edit_patient_screen.dart';
import 'patient_monitoring_screen.dart';
import 'patient_communication_screen.dart';
import 'medication_history_screen.dart';
import '../services/api_clinical_safety_service.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/shimmer_loading.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';

class PatientDetailsScreen extends StatefulWidget {
  final Patient patient;

  const PatientDetailsScreen({super.key, required this.patient});

  @override
  State<PatientDetailsScreen> createState() => _PatientDetailsScreenState();
}

class _PatientDetailsScreenState extends State<PatientDetailsScreen> {
  late Patient _patient;
  List<Visit> _visits = [];
  bool _isLoading = true;
  late final AiProvider _aiProvider;
  final ApiClinicalSafetyService _safetyService = ApiClinicalSafetyService();
  final List<dynamic> _allergies = [];

  @override
  void initState() {
    super.initState();
    _patient = widget.patient;
    _aiProvider = AiProvider();
    _loadVisits();
    // Actually we need to fetch allergies if we are going to show them.
    // For now we will mock fetch or handle it.
    // We'll leave it empty to start.
  }

  @override
  void dispose() {
    _aiProvider.dispose();
    super.dispose();
  }

  Future<void> _refreshPatient() async {
    final patients = await DatabaseHelper.instance.getAllPatients();
    final found = patients
        .where((p) => p.patientId == _patient.patientId)
        .toList();
    if (found.isNotEmpty && mounted) {
      setState(() => _patient = found.first);
    }
  }

  Future<void> _loadVisits() async {
    final visits = await DatabaseHelper.instance.getVisitsForPatient(
      widget.patient.patientId!,
    );
    setState(() {
      _visits = visits;
      _isLoading = false;
    });
  }

  Future<void> _handlePrint(Visit visit) async {
    try {
      final profile = await SettingsService.getClinicProfile();
      if (profile['clinic_name']!.isEmpty || profile['doctor_name']!.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Please configure your Clinic Name and Doctor Name in settings first.',
            ),
            backgroundColor: Colors.orange,
            duration: Duration(seconds: 4),
          ),
        );
        return;
      }

      final defaultLang = await SettingsService.getDefaultPrintLanguage();
      String? selectedLang = defaultLang;

      if (!mounted) return;
      selectedLang = await showDialog<String>(
        context: context,
        builder: (ctx) {
          String tempLang = defaultLang;
          return StatefulBuilder(
            builder: (context, setState) {
              return AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
                title: const Text('Print Prescription'),
                content: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('Select output language:'),
                    const SizedBox(height: 16),
                    DropdownButtonFormField<String>(
                      initialValue: tempLang,
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'en', child: Text('English')),
                        DropdownMenuItem(
                          value: 'hi',
                          child: Text('Hindi (हिन्दी)'),
                        ),
                        DropdownMenuItem(
                          value: 'bn',
                          child: Text('Bengali (বাংলা)'),
                        ),
                      ],
                      onChanged: (val) => setState(() => tempLang = val!),
                    ),
                  ],
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                  ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, tempLang),
                    child: const Text('Print'),
                  ),
                ],
              );
            },
          );
        },
      );

      if (selectedLang == null) return; // cancelled

      if (selectedLang != 'en') {
        final isAvailable = await PdfService.isTranslationAvailable();
        if (!isAvailable && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Translation unavailable. Printing in English.'),
            ),
          );
        }
      }

      final meds = await DatabaseHelper.instance.getMedicinesForVisit(
        visit.visitId!,
      );
      await PdfService.printPrescription(
        widget.patient,
        visit,
        meds,
        targetLanguage: selectedLang,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to generate PDF: $e')));
      }
    }
  }

  /// Generates the prescription PDF for [visit] and opens the native share sheet.
  Future<void> _handleShare(Visit visit) async {
    try {
      final meds = await DatabaseHelper.instance.getMedicinesForVisit(
        visit.visitId!,
      );
      await PdfService.generateAndSharePrescription(
        widget.patient,
        visit,
        meds,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to share prescription: $e')),
        );
      }
    }
  }

  Future<void> _archivePatient() async {
    final hasActive = await DatabaseHelper.instance.hasActiveRecords(
      widget.patient.patientId!,
    );
    if (hasActive) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Cannot Delete'),
            content: const Text(
              'This patient has active visits, invoices, or appointments. '
              'You can archive this patient instead, which will hide them from the main list. '
              'Archived patients can be restored from the Recycle Bin.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final navigator = Navigator.of(context);
                  Navigator.pop(ctx);
                  await DatabaseHelper.instance.softDelete(
                    'patients',
                    'patient_id',
                    widget.patient.patientId!,
                  );
                  await AuditService.logDelete(
                    'patient',
                    widget.patient.patientId!,
                    'Archived ${widget.patient.name}',
                  );
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Patient archived')),
                    );
                    navigator.pop();
                  }
                },
                child: const Text('Archive'),
              ),
            ],
          ),
        );
      }
    } else {
      if (!mounted) return;
      final messenger2 = ScaffoldMessenger.of(context);
      final navigator2 = Navigator.of(context);
      final confirmed =
          await showDialog<bool>(
            context: context,
            builder: (ctx) => AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: AppRadius.lgBorder),
              title: const Text('Archive Patient?'),
              content: Text(
                'Archive "${widget.patient.name}"? They will be moved to the Recycle Bin.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                  ),
                  child: const Text('Archive'),
                ),
              ],
            ),
          ) ??
          false;

      if (confirmed) {
        await DatabaseHelper.instance.softDelete(
          'patients',
          'patient_id',
          widget.patient.patientId!,
        );
        await AuditService.logDelete(
          'patient',
          widget.patient.patientId!,
          'Archived ${widget.patient.name}',
        );
        if (mounted) {
          messenger2.showSnackBar(
            const SnackBar(content: Text('Patient archived')),
          );
          navigator2.pop();
        }
      }
    }
  }

  Future<void> _generateAiClinicalSummary() async {
    final patientId = _patient.patientId;
    final clinicId = context.read<AuthProvider>().currentUser?.clinicId ?? '';

    if (patientId == null || patientId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Patient ID is missing for this record.')),
      );
      return;
    }

    if (clinicId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Clinic session is missing. Please log in again.'),
        ),
      );
      return;
    }

    final ok = await _aiProvider.generateClinicalSummary(
      patientId: patientId,
      clinicId: clinicId,
    );
    if (!mounted) return;

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _aiProvider.error ?? 'Failed to generate AI clinical summary.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<AiProvider>.value(
      value: _aiProvider,
      child: Builder(
        builder: (context) {
          final aiState = context.watch<AiProvider>();
          return Scaffold(
            body: DefaultTabController(
              length: 4,
              child: NestedScrollView(
                headerSliverBuilder: (context, innerBoxIsScrolled) => [
                  SliverAppBar(
                    title: Text(widget.patient.name),
                    pinned: true,
                    floating: true,
                    actions: [
                      IconButton(
                        icon: const Icon(Icons.edit),
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) =>
                                  EditPatientScreen(patient: _patient),
                            ),
                          ).then((result) {
                            if (result == true) _refreshPatient();
                          });
                        },
                      ),
                      if (aiState.isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: AppSpacing.sm,
                          ),
                          child: SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      else
                        IconButton(
                          tooltip: 'Generate AI Clinical Summary',
                          icon: const Icon(
                            Icons.auto_awesome,
                            color: AppColors.secondary,
                          ),
                          onPressed: _generateAiClinicalSummary,
                        ),
                      IconButton(
                        icon: const Icon(Icons.archive_outlined),
                        tooltip: 'Archive Patient',
                        onPressed: () => _archivePatient(),
                      ),
                    ],
                  ),
                  SliverToBoxAdapter(child: _buildPatientInfoCard()),
                  SliverPersistentHeader(
                    pinned: true,
                    delegate: _SliverAppBarDelegate(
                      const TabBar(
                        labelColor: AppColors.primary,
                        unselectedLabelColor: AppColors.textSecondary,
                        indicatorColor: AppColors.primary,
                        isScrollable: true,
                        tabs: [
                          Tab(text: 'Overview'),
                          Tab(text: 'Visits'),
                          Tab(text: 'Records'),
                          Tab(text: 'Monitoring'),
                        ],
                      ),
                    ),
                  ),
                ],
                body: TabBarView(
                  children: [
                    _buildOverviewTab(context),
                    _buildVisitsTab(),
                    ReportsScreen(
                      patientId: widget.patient.patientId!,
                      isEmbedded: true,
                    ),
                    PatientMonitoringScreen(
                      patientId: widget.patient.patientId!,
                      patientName: widget.patient.name,
                      isEmbedded: true,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildOverviewTab(BuildContext context) {
    final aiState = context.watch<AiProvider>();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Quick Actions'),
          GridView.count(
            crossAxisCount: 2,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 2.6,
            children: [
              _actionCard(Icons.medical_services, 'Add Visit', Colors.teal, () {
                final patientId = widget.patient.patientId!;
                debugPrint('Opening AddVisitScreen for patientId: $patientId');
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AddVisitScreen(patientId: patientId),
                  ),
                ).then((_) => _loadVisits());
              }),
              _actionCard(Icons.calendar_month, 'Book Appt', Colors.blue, () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AddAppointmentScreen(
                      patientId: widget.patient.patientId!,
                      patientName: widget.patient.name,
                    ),
                  ),
                );
              }),
              _actionCard(Icons.attach_file, 'Records', Colors.cyan, () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) =>
                        ReportsScreen(patientId: widget.patient.patientId!),
                  ),
                );
              }),
              _actionCard(Icons.monitor_heart, 'Monitoring', Colors.purple, () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PatientMonitoringScreen(
                      patientId: widget.patient.patientId!,
                      patientName: widget.patient.name,
                    ),
                  ),
                );
              }),
              _actionCard(
                Icons.medical_information,
                'Medications',
                Colors.redAccent,
                () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MedicationHistoryScreen(
                        patientId: widget.patient.patientId!,
                        patientName: widget.patient.name,
                      ),
                    ),
                  );
                },
              ),
              _actionCard(Icons.message, 'Comms', Colors.indigo, () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PatientCommunicationScreen(
                      patientId: widget.patient.patientId!,
                      patientName: widget.patient.name,
                      patientLanguage: _patient.preferredLanguage,
                    ),
                  ),
                );
              }),
              _actionCard(Icons.receipt_long, 'Invoice', Colors.orange, () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => CreateInvoiceScreen(
                      patientId: widget.patient.patientId!,
                      patientName: widget.patient.name,
                    ),
                  ),
                );
              }),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'AI Clinical Copilot'),
          DashboardCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Generate an intelligent summary from backend patient context.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: aiState.isLoading
                        ? null
                        : _generateAiClinicalSummary,
                    icon: aiState.isLoading
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome),
                    label: Text(
                      aiState.isLoading
                          ? 'Generating Clinical Summary...'
                          : '✨ Generate AI Clinical Summary',
                    ),
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.md,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (aiState.hasResult) ...[
            const SizedBox(height: AppSpacing.md),
            _buildAiSummaryCard(context, aiState),
          ],
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Recent Visit Hint'),
          if (_isLoading)
            const Center(child: CircularProgressIndicator())
          else if (_visits.isEmpty)
            const Text(
              'No previous visits.',
              style: TextStyle(color: AppColors.textSecondary),
            )
          else
            DashboardCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                title: Text(
                  'Date: ${_visits.first.date.split('T').first}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  'Diagnosis: ${_visits.first.diagnosis}\nSymptoms: ${_visits.first.symptoms}',
                ),
                isThreeLine: true,
              ),
            ),
          const SizedBox(height: AppSpacing.xl),
          const SectionHeader(title: 'Allergies'),
          DashboardCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_allergies.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(8.0),
                    child: Text(
                      'No allergies recorded.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                else
                  ..._allergies.map(
                    (a) => ListTile(
                      leading: const Icon(Icons.warning, color: Colors.orange),
                      title: Text(a['allergen']),
                      subtitle: Text('Severity: ${a['severity']}'),
                    ),
                  ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => _showAddAllergyDialog(),
                  icon: const Icon(Icons.add),
                  label: const Text('Add Allergy'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddAllergyDialog() async {
    final allergenCtrl = TextEditingController();
    String severity = 'unknown';

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Allergy'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: allergenCtrl,
              decoration: const InputDecoration(
                labelText: 'Allergen (e.g. Penicillin)',
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: severity,
              items: const [
                DropdownMenuItem(value: 'mild', child: Text('Mild')),
                DropdownMenuItem(value: 'moderate', child: Text('Moderate')),
                DropdownMenuItem(value: 'severe', child: Text('Severe')),
                DropdownMenuItem(value: 'unknown', child: Text('Unknown')),
              ],
              onChanged: (val) {
                if (val != null) severity = val;
              },
              decoration: const InputDecoration(labelText: 'Severity'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (allergenCtrl.text.trim().isEmpty) return;
              try {
                final newAllergy = await _safetyService.addPatientAllergy(
                  patientId: widget.patient.patientId!,
                  allergen: allergenCtrl.text.trim(),
                  severity: severity,
                );
                setState(() {
                  _allergies.add(newAllergy);
                });
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                }
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('Failed: $e')));
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Widget _buildAiSummaryCard(BuildContext context, AiProvider aiState) {
    return DashboardCard(
      color: AppColors.primary.withValues(alpha: 0.04),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.xs),
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.16),
                  borderRadius: AppRadius.smBorder,
                ),
                child: const Icon(
                  Icons.psychology_alt,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(
                'AI Clinical Summary',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            aiState.clinicalSummary ?? 'No clinical summary available.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Abnormal Flags',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.error,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (aiState.abnormalFlags.isEmpty)
            Text(
              'No abnormal flags reported.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            )
          else
            ...aiState.abnormalFlags.map(
              (flag) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.error,
                      size: 18,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(child: Text(flag)),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Recommended Next Steps',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          if (aiState.recommendedNextSteps.isEmpty)
            Text(
              'No recommendations available.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            )
          else
            ...aiState.recommendedNextSteps.map(
              (step) => Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xxs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.check_circle_outline,
                      color: AppColors.primary,
                      size: 18,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(child: Text(step)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildVisitsTab() {
    if (_isLoading) {
      return ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: List.generate(
          3,
          (_) => const Padding(
            padding: EdgeInsets.only(bottom: AppSpacing.sm),
            child: ShimmerLoading(height: 88),
          ),
        ),
      );
    }
    if (_visits.isEmpty) {
      return const EmptyStateCard(
        icon: Icons.history_toggle_off,
        title: 'No previous visits',
        message: 'Visits recorded for this patient will appear here.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(AppSpacing.md),
      itemCount: _visits.length,
      itemBuilder: (context, index) {
        final visit = _visits[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
          child: ListItemCard(
            animate: true,
            index: index,
            onTap: () => _handlePrint(visit),
            title: 'Date: ${visit.date.split('T').first}',
            subtitle: 'Diagnosis: ${visit.diagnosis}\nSymptoms: ${visit.symptoms}',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.attach_file, color: Colors.teal),
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ReportsScreen(
                          patientId: widget.patient.patientId!,
                          visitId: visit.visitId!,
                        ),
                      ),
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.print, color: Colors.teal),
                  onPressed: () => _handlePrint(visit),
                ),
                IconButton(
                  tooltip: 'Share Prescription',
                  icon: const Icon(Icons.share, color: Colors.deepPurple),
                  onPressed: () => _handleShare(visit),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPatientInfoCard() {
    final p = _patient;
    const langLabels = {
      'en': 'English',
      'hi': 'Hindi',
      'bn': 'Bengali',
      'ta': 'Tamil',
      'te': 'Telugu',
      'mr': 'Marathi',
      'gu': 'Gujarati',
      'kn': 'Kannada',
    };
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: DashboardCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Basic row
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.1),
                  foregroundColor: AppColors.primary,
                  child: Text(
                    p.name.isNotEmpty ? p.name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${p.age} yrs • ${p.sex}',
                        style: const TextStyle(fontSize: 16),
                      ),
                      Text(
                        p.phone,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                // Badges
                if (p.bloodGroup != null && p.bloodGroup!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xs,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.errorBg,
                      borderRadius: AppRadius.mdBorder,
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Text(
                      p.bloodGroup!,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppColors.error,
                        fontSize: 13,
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.xs,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: AppRadius.mdBorder,
                  ),
                  child: Text(
                    langLabels[p.preferredLanguage] ?? p.preferredLanguage,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // DOB & City row
            Wrap(
              spacing: 16,
              runSpacing: 4,
              children: [
                if (p.dateOfBirth != null && p.dateOfBirth!.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.cake, size: 14, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text(
                        'DOB: ${p.dateOfBirth}',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                if (p.city != null && p.city!.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.location_city,
                        size: 14,
                        color: Colors.grey.shade600,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        [
                          p.city,
                          p.state,
                          p.pincode,
                        ].where((s) => s != null && s.isNotEmpty).join(', '),
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
              ],
            ),
            // Address
            if (p.address.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.home, color: Colors.teal, size: 16),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      p.address,
                      style: const TextStyle(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ],
            // Emergency contact
            if (p.emergencyContact != null &&
                p.emergencyContact!.isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.emergency,
                    size: 14,
                    color: Colors.orange.shade700,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Emergency: ${p.emergencyContact}',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.orange.shade800,
                    ),
                  ),
                  if (p.emergencyPhone != null && p.emergencyPhone!.isNotEmpty)
                    Text(
                      ' (${p.emergencyPhone})',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.orange.shade600,
                      ),
                    ),
                ],
              ),
            ],
            // Allergies
            if (p.allergies.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.errorBg,
                  borderRadius: AppRadius.mdBorder,
                  border: Border.all(
                    color: AppColors.error.withValues(alpha: 0.3),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.error,
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'ALLERGIES: ${p.allergies}',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            // Source badge
            if (p.profileSource != 'entered_by_doctor') ...[
              const SizedBox(height: AppSpacing.sm),
              Chip(
                label: Text(
                  p.profileSource.replaceAll('_', ' ').toUpperCase(),
                  style: const TextStyle(fontSize: 10),
                ),
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest,
                padding: EdgeInsets.zero,
                side: BorderSide.none,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _actionCard(
    IconData icon,
    String label,
    Color color,
    VoidCallback onTap,
  ) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.mdBorder,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: AppRadius.mdBorder,
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.xs,
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: color,
                  fontSize: 13,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar _tabBar;
  _SliverAppBarDelegate(this._tabBar);

  @override
  double get minExtent => _tabBar.preferredSize.height;
  @override
  double get maxExtent => _tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: _tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) => false;
}
