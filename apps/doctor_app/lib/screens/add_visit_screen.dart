import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:clinic_domain/models/visit.dart';
import 'package:clinic_domain/models/medicine.dart';
import 'package:clinic_domain/models/medicine_master.dart';
import 'package:clinic_domain/models/diagnosis_template.dart';
import 'package:clinic_domain/utils/dosage_defaults.dart';
import '../providers/auth_provider.dart';
import '../providers/prescription_language_provider.dart';
import '../utils/prescription_translator.dart';
import '../utils/dose_calculator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import '../services/api_ai_repository.dart';
import '../services/api_medicine_repository.dart';
import '../services/api_visit_repository.dart';
import '../services/api_diagnoses_service.dart';
import '../services/api_clinical_safety_service.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/ai_assist_service.dart';
import '../services/settings_service.dart';
import '../services/api_prescription_repository.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'create_invoice_screen.dart';
import 'order_tests_sheet.dart';

class AddVisitScreen extends StatefulWidget {
  final String patientId;

  /// Injectable service seams for tests (default to the real API-backed
  /// implementations so production behavior is unchanged).
  final ApiVisitRepository? visitRepository;
  final ApiPrescriptionRepository? prescriptionRepository;
  final ApiClinicalSafetyService? safetyService;

  const AddVisitScreen({
    super.key,
    required this.patientId,
    this.visitRepository,
    this.prescriptionRepository,
    this.safetyService,
  });

  @override
  State<AddVisitScreen> createState() => _AddVisitScreenState();
}

class _AddVisitScreenState extends State<AddVisitScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _formKey = GlobalKey<FormState>();
  final _symptomsController = TextEditingController();
  final _symptomsFocus = FocusNode();
  final _diagnosisController = TextEditingController();
  final _diagnosisFocus = FocusNode();
  final _notesController = TextEditingController();
  final _notesFocus = FocusNode();
  final _adviceController = TextEditingController();
  final _adviceFocus = FocusNode();
  final _investigationController = TextEditingController();
  final _investigationFocus = FocusNode();

  final _dictationController = TextEditingController();
  bool _isParsing = false;

  final AudioRecorder _audioRecorder = AudioRecorder();
  final ApiAiRepository _aiRepository = ApiAiRepository();
  bool _isRecording = false;
  bool _isScribing = false;

  List<Map<String, dynamic>> _inlineSafetyWarnings = const [];
  bool _isCheckingSafetyInline = false;

  final List<Medicine> _medicines = [];
  List<DiagnosisTemplate> _availableTemplates = [];
  late final ApiVisitRepository _apiVisitRepository;
  final ApiMedicineRepository _medicineRepository = ApiMedicineRepository();
  final ApiDiagnosesService _diagnosesService = ApiDiagnosesService();
  late final ApiClinicalSafetyService _safetyService;
  late final ApiPrescriptionRepository _prescriptionRepository;

  // Doctor prescribing profile (favorites/frequent meds) + server-synced Rx
  // templates. Loaded once; failures are swallowed (fail-open, same posture
  // as the inline safety check) so a flaky network never blocks prescribing.
  List<Map<String, dynamic>> _frequentMedicines = [];
  List<Map<String, dynamic>> _favoriteMedicines = [];
  List<Map<String, dynamic>> _serverTemplates = [];

  Future<void> _loadTemplates() async {
    final templates = await DatabaseHelper.instance.getAllDiagnosisTemplates();
    if (mounted) {
      setState(() {
        _availableTemplates = templates;
      });
    }
  }

  Future<void> _loadPrescribingProfile() async {
    try {
      final results = await Future.wait([
        _prescriptionRepository.getFrequentMedicines(),
        _prescriptionRepository.listFavoriteMedicines(),
        _prescriptionRepository.listPrescriptionTemplates(),
      ]);
      if (!mounted) return;
      setState(() {
        _frequentMedicines = results[0];
        _favoriteMedicines = results[1];
        _serverTemplates = results[2];
      });
    } catch (_) {
      // Fail open: quick-add chips just don't appear this session.
    }
  }

  /// Adds a medicine row fully populated from a regimen map (a frequent-meds
  /// entry, a favorite, or a template item) — the one-tap quick-add path.
  void _addMedicineFromRegimen(Map<String, dynamic> regimen) {
    setState(() {
      _medicines.add(
        Medicine(
          visitId: 'draft-visit',
          medicineName: (regimen['medicine_name'] as String?) ?? '',
          composition: (regimen['composition'] as String?) ?? '',
          dosage: (regimen['dosage'] as String?) ?? '',
          frequency: (regimen['frequency'] as String?) ?? '',
          duration: (regimen['duration'] as String?) ?? '',
          route: (regimen['route'] as String?) ?? '',
          timing: (regimen['timing'] as String?) ?? '',
          quantity: (regimen['quantity'] as String?) ?? '',
          instructions: (regimen['instructions'] as String?) ?? '',
        ),
      );
    });
    _saveDraft();
    _runInlineSafetyCheck();
  }

  /// One-tap chronic-care repeat: pulls the patient's most recent
  /// prescription and adds its items to this (not-yet-saved) draft. Uses the
  /// list endpoint rather than `POST /repeat-last` because this screen hasn't
  /// created a visit yet — that endpoint clones into a draft attached to an
  /// *existing* visit, which doesn't exist until Save.
  Future<void> _repeatLastPrescription() async {
    final recent = await _prescriptionRepository.getRecentPrescriptions(
      widget.patientId,
    );
    if (recent.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No prior prescription found for this patient.')),
        );
      }
      return;
    }
    final items = (recent.first['items'] as List?) ?? const [];
    if (items.isEmpty) return;
    setState(() {
      for (final item in items.whereType<Map<String, dynamic>>()) {
        _medicines.add(
          Medicine(
            visitId: 'draft-visit',
            medicineName: (item['medicine_name'] as String?) ?? '',
            composition: (item['composition'] as String?) ?? '',
            dosage: (item['dosage'] as String?) ?? '',
            frequency: (item['frequency'] as String?) ?? '',
            duration: (item['duration'] as String?) ?? '',
            route: (item['route'] as String?) ?? '',
            timing: (item['timing'] as String?) ?? '',
            quantity: (item['quantity'] as String?) ?? '',
            instructions: (item['instructions'] as String?) ?? '',
          ),
        );
      }
    });
    _saveDraft();
    _runInlineSafetyCheck();
  }

  Future<void> _unstarFavorite(Map<String, dynamic> favorite) async {
    final id = favorite['id'] as String?;
    if (id == null) return;
    setState(() => _favoriteMedicines.removeWhere((f) => f['id'] == id));
    try {
      await _prescriptionRepository.unstarFavoriteMedicine(id);
    } catch (_) {
      // Fail open — worst case the chip reappears next time the profile loads.
    }
  }

  Widget _buildQuickAddSection() {
    final hasQuickAdds =
        _frequentMedicines.isNotEmpty ||
        _favoriteMedicines.isNotEmpty ||
        _serverTemplates.isNotEmpty;
    if (!hasQuickAdds) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _repeatLastPrescription,
                icon: const Icon(Icons.replay, size: 16),
                label: const Text(
                  'Repeat last Rx',
                  style: TextStyle(fontSize: 12),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  visualDensity: VisualDensity.compact,
                ),
              ),
              if (_serverTemplates.isNotEmpty) ...[
                const SizedBox(width: 8),
                PopupMenuButton<Map<String, dynamic>>(
                  tooltip: 'Apply an Rx template',
                  onSelected: _applyServerTemplate,
                  itemBuilder: (context) => _serverTemplates
                      .map(
                        (t) => PopupMenuItem(
                          value: t,
                          child: Text((t['name'] as String?) ?? 'Template'),
                        ),
                      )
                      .toList(),
                  child: const Chip(
                    avatar: Icon(Icons.description_outlined, size: 16),
                    label: Text('Templates', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ],
            ],
          ),
          if (_favoriteMedicines.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'Favorites',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _favoriteMedicines.map((fav) {
                return InputChip(
                  avatar: const Icon(Icons.star, size: 16, color: Colors.amber),
                  label: Text(
                    (fav['medicine_name'] as String?) ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () => _addMedicineFromRegimen(fav),
                  onDeleted: () => _unstarFavorite(fav),
                  deleteIcon: const Icon(Icons.close, size: 14),
                );
              }).toList(),
            ),
          ],
          if (_frequentMedicines.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.xs),
            const Text(
              'Your frequent meds',
              style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: _frequentMedicines.map((freq) {
                return ActionChip(
                  avatar: const Icon(Icons.history, size: 16),
                  label: Text(
                    (freq['medicine_name'] as String?) ?? '',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onPressed: () => _addMedicineFromRegimen(freq),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  void _applyServerTemplate(Map<String, dynamic> template) {
    final items = (template['items'] as List?) ?? const [];
    setState(() {
      for (final item in items.whereType<Map<String, dynamic>>()) {
        _medicines.add(
          Medicine(
            visitId: 'draft-visit',
            medicineName: (item['medicine_name'] as String?) ?? '',
            composition: (item['composition'] as String?) ?? '',
            dosage: (item['dosage'] as String?) ?? '',
            frequency: (item['frequency'] as String?) ?? '',
            duration: (item['duration'] as String?) ?? '',
            route: (item['route'] as String?) ?? '',
            timing: (item['timing'] as String?) ?? '',
            quantity: (item['quantity'] as String?) ?? '',
            instructions: (item['instructions'] as String?) ?? '',
          ),
        );
      }
    });
    _saveDraft();
    _runInlineSafetyCheck();
  }

  Future<void> _loadDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final draftJson = prefs.getString('visit_draft_${widget.patientId}');
    if (draftJson != null && mounted) {
      final data = jsonDecode(draftJson) as Map<String, dynamic>;
      setState(() {
        _symptomsController.text = data['symptoms'] ?? '';
        _diagnosisController.text = data['diagnosis'] ?? '';
        _notesController.text = data['notes'] ?? '';
        _adviceController.text = data['advice'] ?? '';
        _investigationController.text = data['investigation'] ?? '';

        if (data['medicines'] != null) {
          _medicines.clear();
          for (var m in (data['medicines'] as List)) {
            _medicines.add(Medicine.fromMap(m));
          }
        }
      });
    }
  }

  Future<void> _saveDraft() async {
    final prefs = await SharedPreferences.getInstance();
    final data = {
      'symptoms': _symptomsController.text,
      'diagnosis': _diagnosisController.text,
      'notes': _notesController.text,
      'advice': _adviceController.text,
      'investigation': _investigationController.text,
      'medicines': _medicines.map((m) => m.toMap()).toList(),
    };
    await prefs.setString('visit_draft_${widget.patientId}', jsonEncode(data));
  }

  void _onFieldChanged() {
    _saveDraft();
  }

  @override
  void initState() {
    super.initState();
    debugPrint('AddVisitScreen loaded for patientId: ${widget.patientId}');
    _apiVisitRepository = widget.visitRepository ?? ApiVisitRepository();
    _safetyService = widget.safetyService ?? ApiClinicalSafetyService();
    _prescriptionRepository =
        widget.prescriptionRepository ?? ApiPrescriptionRepository();
    _tabController = TabController(length: 2, vsync: this);
    _loadTemplates();
    _loadDraft();
    _loadPrescribingProfile();

    _symptomsController.addListener(_onFieldChanged);
    _diagnosisController.addListener(_onFieldChanged);
    _notesController.addListener(_onFieldChanged);
    _adviceController.addListener(_onFieldChanged);
    _investigationController.addListener(_onFieldChanged);
  }

  @override
  void dispose() {
    _symptomsController.removeListener(_onFieldChanged);
    _diagnosisController.removeListener(_onFieldChanged);
    _notesController.removeListener(_onFieldChanged);
    _adviceController.removeListener(_onFieldChanged);
    _investigationController.removeListener(_onFieldChanged);

    _symptomsFocus.dispose();
    _diagnosisFocus.dispose();
    _notesFocus.dispose();
    _adviceFocus.dispose();
    _investigationFocus.dispose();
    _dictationController.dispose();
    _audioRecorder.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _toggleScribeRecording() async {
    if (_isRecording) {
      final path = await _audioRecorder.stop();
      setState(() => _isRecording = false);
      if (path != null) {
        await _runScribe(path);
      }
      return;
    }

    if (!await _audioRecorder.hasPermission()) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Microphone permission is required.')),
        );
      }
      return;
    }

    final directory = await getTemporaryDirectory();
    final filePath =
        '${directory.path}/scribe_${DateTime.now().millisecondsSinceEpoch}.m4a';
    await _audioRecorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc),
      path: filePath,
    );
    if (mounted) {
      setState(() => _isRecording = true);
    }
  }

  Future<void> _runScribe(String audioPath) async {
    setState(() => _isScribing = true);
    try {
      final note = await _aiRepository.scribeEncounter(audioPath);
      if (!mounted) return;

      setState(() {
        final chiefComplaint = (note['chief_complaint'] ?? '').toString();
        final hpi = (note['history_of_present_illness'] ?? '').toString();
        final symptoms = [
          chiefComplaint,
          hpi,
        ].where((part) => part.isNotEmpty).join('\n');
        if (symptoms.isNotEmpty) {
          _symptomsController.text = symptoms;
        }

        final diagnosis = (note['diagnosis'] ?? '').toString();
        if (diagnosis.isNotEmpty) {
          _diagnosisController.text = diagnosis;
        }

        final advice = note['advice'];
        if (advice is List && advice.isNotEmpty) {
          _adviceController.text = advice.map((a) => a.toString()).join('\n');
        }

        final investigations = note['investigations'];
        if (investigations is List && investigations.isNotEmpty) {
          _investigationController.text =
              investigations.map((i) => i.toString()).join(', ');
        }

        final examFindings = (note['examination_findings'] ?? '').toString();
        final followUp = (note['follow_up'] ?? '').toString();
        final notes = [
          if (examFindings.isNotEmpty) 'Exam: $examFindings',
          if (followUp.isNotEmpty) 'Follow Up: $followUp',
        ].join('\n');
        if (notes.isNotEmpty) {
          _notesController.text = notes;
        }

        final prescriptions = note['prescriptions'];
        if (prescriptions is List) {
          for (final raw in prescriptions) {
            if (raw is! Map) continue;
            final name = (raw['medicine_name'] ?? '').toString();
            if (name.isEmpty) continue;
            _medicines.add(
              Medicine(
                visitId: 'draft-visit',
                medicineName: name,
                dosage: (raw['dosage'] ?? '').toString(),
                frequency: (raw['frequency'] ?? '').toString(),
                duration: (raw['duration'] ?? '').toString(),
                instructions: (raw['instructions'] ?? '').toString(),
              ),
            );
          }
        }

        final transcript = (note['transcript'] ?? '').toString();
        if (transcript.isNotEmpty) {
          _dictationController.text = transcript;
        }
      });

      _saveDraft();
      _runInlineSafetyCheck();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Scribe complete. Form populated — please review.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Scribe failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() => _isScribing = false);
      }
    }
  }

  Future<void> _handleSmartParse() async {
    final text = _dictationController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter dictation text')),
      );
      return;
    }

    final aiService = AiAssistService();
    if (!await aiService.isAiAvailable()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please configure Gemini API Key in Settings to use Smart Parse.',
          ),
        ),
      );
      return;
    }

    setState(() => _isParsing = true);

    try {
      final draft = await aiService.smartParseVisit(text);
      setState(() => _isParsing = false);

      if (draft == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to parse text. Please try again.'),
            ),
          );
        }
        return;
      }

      setState(() {
        if (draft.symptoms.isNotEmpty) {
          _symptomsController.text = draft.symptoms;
        }
        if (draft.diagnosisSummary.isNotEmpty) {
          _diagnosisController.text = draft.diagnosisSummary;
        }

        if (draft.adviceLines.isNotEmpty) {
          final existingAdvice = _adviceController.text;
          _adviceController.text = existingAdvice.isEmpty
              ? draft.adviceLines.join('\n')
              : '$existingAdvice\n${draft.adviceLines.join('\n')}';
        }

        if (draft.investigationCandidates.isNotEmpty) {
          final existingInv = _investigationController.text;
          _investigationController.text = existingInv.isEmpty
              ? draft.investigationCandidates.join(', ')
              : '$existingInv, ${draft.investigationCandidates.join(', ')}';
        }

        if (draft.followUpNote.isNotEmpty) {
          final existingNotes = _notesController.text;
          _notesController.text = existingNotes.isEmpty
              ? 'Follow Up: ${draft.followUpNote}'
              : '$existingNotes\nFollow Up: ${draft.followUpNote}';
        }

        for (var med in draft.medicines) {
          _medicines.add(
            Medicine(
              visitId: 'draft-visit',
              medicineName: med.medicineName,
              dosage: med.dosage,
              frequency: med.frequency,
              duration: med.duration,
              instructions: med.instructions,
            ),
          );
        }
      });

      _saveDraft();
      _runInlineSafetyCheck();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Form populated from dictation. Please review.'),
          ),
        );
      }
    } catch (e) {
      setState(() => _isParsing = false);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  /// Runs a silent drug-drug / drug-allergy check whenever the medicine
  /// list changes and surfaces results in an inline warning banner.
  Future<void> _runInlineSafetyCheck() async {
    if (_medicines.isEmpty) {
      if (mounted) {
        setState(() => _inlineSafetyWarnings = const []);
      }
      return;
    }

    setState(() => _isCheckingSafetyInline = true);
    try {
      final medsPayload = _medicines
          .map(
            (m) => {
              'medicine_name': m.medicineName,
              'composition': m.composition.isNotEmpty ? m.composition : m.medicineName,
              'dosage': m.dosage,
              'frequency': m.frequency,
            },
          )
          .toList();

      final result = await _safetyService.checkPrescriptionSafety(
        patientId: widget.patientId,
        medicines: medsPayload,
      );

      if (!mounted) return;
      final warnings = result['warnings'];
      setState(() {
        _inlineSafetyWarnings = warnings is List
            ? warnings
                  .whereType<Map>()
                  .map((w) => Map<String, dynamic>.from(w))
                  .toList()
            : const [];
      });
    } catch (_) {
      // Offline or backend unavailable — fail open without blocking workflow.
      if (mounted) {
        setState(() => _inlineSafetyWarnings = const []);
      }
    } finally {
      if (mounted) {
        setState(() => _isCheckingSafetyInline = false);
      }
    }
  }

  Color _severityColor(String severity) {
    switch (severity.toLowerCase()) {
      case 'severe':
      case 'high':
        return AppColors.error;
      case 'moderate':
        return Colors.orange;
      default:
        return Colors.amber.shade700;
    }
  }

  Widget _buildSafetyBanner() {
    if (_isCheckingSafetyInline) {
      return const Padding(
        padding: EdgeInsets.only(bottom: AppSpacing.sm),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }
    if (_inlineSafetyWarnings.isEmpty) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: DashboardCard(
        color: AppColors.error.withValues(alpha: 0.06),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.warning_amber, color: AppColors.error),
                SizedBox(width: AppSpacing.sm),
                Text(
                  'Clinical Safety Alerts',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.error,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ..._inlineSafetyWarnings.map((warning) {
              final severity = (warning['severity'] ?? 'mild').toString();
              final message =
                  (warning['message'] ?? warning['description'] ?? '')
                      .toString();
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _severityColor(severity).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        severity.toUpperCase(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: _severityColor(severity),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(child: Text(message)),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }

  Future<void> _checkSafety() async {
    if (_medicines.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No medicines added to check.')),
      );
      return;
    }

    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => const Center(child: CircularProgressIndicator()),
      );

      final List<Map<String, dynamic>> medsPayload = _medicines
          .map(
            (m) => {
              'medicine_name': m.medicineName,
              'composition': m.composition.isNotEmpty ? m.composition : m.medicineName,
              'dosage': m.dosage,
              'frequency': m.frequency,
            },
          )
          .toList();

      final result = await _safetyService.checkPrescriptionSafety(
        patientId: widget.patientId,
        medicines: medsPayload,
      );

      if (mounted) Navigator.pop(context); // close loader

      if (result['has_warnings'] == true) {
        final warnings = result['warnings'] as List;
        if (mounted) {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Row(
                children: [
                  Icon(Icons.warning_amber, color: Colors.orange),
                  SizedBox(width: 8),
                  Text('Safety Warnings'),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: warnings.length,
                  itemBuilder: (context, index) {
                    final w = warnings[index];
                    return ListTile(
                      leading: Icon(
                        w['severity'] == 'critical'
                            ? Icons.dangerous
                            : Icons.warning,
                        color: w['severity'] == 'critical'
                            ? Colors.red
                            : Colors.orange,
                      ),
                      title: Text('${w['drug_a']} + ${w['drug_b']}'),
                      subtitle: Text(w['description']),
                    );
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Acknowledge'),
                ),
              ],
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('No safety issues detected.'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); // close loader
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Failed to check safety: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New Visit & Prescription'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'Repeat Last Medicines',
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final visits = await DatabaseHelper.instance.getVisitsForPatient(
                widget.patientId,
              );
              if (visits.isNotEmpty) {
                final lastVisit = visits.first; // Assuming ordered DESC by date
                final previousMedicines = await DatabaseHelper.instance
                    .getMedicinesForVisit(lastVisit.visitId!);

                if (previousMedicines.isNotEmpty) {
                  setState(() {
                    for (var pm in previousMedicines) {
                      _medicines.add(
                        Medicine(
                          visitId: 'draft-visit',
                          medicineName: pm.medicineName,
                          dosage: pm.dosage,
                          frequency: pm.frequency,
                          duration: pm.duration,
                          instructions: pm.instructions,
                        ),
                      );
                    }
                  });
                  _saveDraft();
                  _runInlineSafetyCheck();
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(
                        content: Text('Medicines copied from last visit'),
                      ),
                    );
                  }
                } else if (mounted) {
                  messenger.showSnackBar(
                    const SnackBar(
                      content: Text('No medicines found in last visit'),
                    ),
                  );
                }
              } else if (mounted) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('No previous visits found')),
                );
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.save_as),
            tooltip: 'Save as Template',
            onPressed: () async {
              final messenger2 = ScaffoldMessenger.of(context);
              if (_diagnosisController.text.trim().isEmpty) {
                messenger2.showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Please enter a Diagnosis to save as template',
                    ),
                  ),
                );
                return;
              }

              final templateName = _diagnosisController.text.trim();

              // Simplistic save logic: create the template and dummy medicines if there are no relations setup yet
              final newTemplate = DiagnosisTemplate(
                diagnosisName: templateName,
                defaultAdvice: _adviceController.text.trim(),
                defaultInvestigation: _investigationController.text.trim(),
              );

              // In a real scenario, we'd save this to `diagnosis_template` and then map `prescription_template`
              // Note: The data model requires medicine_master_id for prescription templates, which we don't
              // strictly map back from free-text medicines. We will skip full deep saving of medicines to template for now,
              // or just save the diagnosis template metadata.

              await DatabaseHelper.instance.insertDiagnosisTemplate(
                newTemplate,
              );
              await _loadTemplates();

              if (mounted) {
                messenger2.showSnackBar(
                  SnackBar(
                    content: Text(
                      "Template '$templateName' saved successfully",
                    ),
                  ),
                );
              }
            },
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            TabBar(
              controller: _tabController,
              tabs: const [
                Tab(text: 'New Visit'),
                Tab(text: 'Prescription'),
              ],
            ),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [_buildNewVisitTab(), _buildPrescriptionTab()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNewVisitTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DashboardCard(
            padding: const EdgeInsets.all(AppSpacing.md),
            color: Colors.purple.withValues(alpha: 0.05),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.auto_awesome, color: Colors.purple),
                    SizedBox(width: AppSpacing.sm),
                    Text(
                      'AI Smart Parse (Optional)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.purple,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                TextField(
                  controller: _dictationController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: 'Type or dictate rough clinical notes here...',
                    border: OutlineInputBorder(
                      borderRadius: AppRadius.mdBorder,
                    ),
                    filled: true,
                    fillColor: Theme.of(context).colorScheme.surface,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_isScribing)
                      const Padding(
                        padding: EdgeInsets.only(right: AppSpacing.sm),
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: _toggleScribeRecording,
                        style: OutlinedButton.styleFrom(
                          foregroundColor:
                              _isRecording ? AppColors.surface : Colors.purple,
                          backgroundColor:
                              _isRecording ? Colors.red : null,
                          shape: RoundedRectangleBorder(
                            borderRadius: AppRadius.mdBorder,
                          ),
                        ),
                        icon: Icon(
                          _isRecording ? Icons.stop : Icons.mic,
                          size: 18,
                        ),
                        label: Text(
                          _isRecording ? 'Stop & Scribe' : 'Scribe Encounter',
                        ),
                      ),
                    const SizedBox(width: AppSpacing.sm),
                    _isParsing
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : ElevatedButton.icon(
                            onPressed: _handleSmartParse,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.purple,
                              foregroundColor: AppColors.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: AppRadius.mdBorder,
                              ),
                            ),
                            icon: const Icon(Icons.flash_on, size: 18),
                            label: const Text('Parse into Form'),
                          ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Clinical Notes'),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (_availableTemplates.isNotEmpty)
                DropdownButton<DiagnosisTemplate>(
                  hint: const Text('Load Template'),
                  onChanged: (template) async {
                    if (template != null) {
                      final presTemplates = await DatabaseHelper.instance
                          .getPrescriptionTemplates(template.id!);
                      final List<Medicine> newMedicines = [];

                      for (var pt in presTemplates) {
                        final masterMed = await DatabaseHelper.instance
                            .getMedicineMasterById(pt.medicineMasterId);
                        if (masterMed != null) {
                          newMedicines.add(
                            Medicine(
                              visitId: 'draft-visit',
                              medicineName: masterMed.brandName,
                              dosage: pt.dosage,
                              frequency: pt.frequency,
                              duration: pt.duration,
                              instructions: pt.instructions,
                            ),
                          );
                        }
                      }

                      setState(() {
                        _diagnosisController.text = template.diagnosisName;
                        _adviceController.text = template.defaultAdvice;
                        _investigationController.text =
                            template.defaultInvestigation;
                        _medicines
                          ..clear()
                          ..addAll(newMedicines);
                      });
                    }
                  },
                  items: _availableTemplates
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(t.diagnosisName),
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          DashboardCard(
            child: Column(
              children: [
                _buildTextField(
                  _symptomsController,
                  'Symptoms',
                  Icons.sick,
                  maxLines: 2,
                  focusNode: _symptomsFocus,
                  nextFocus: _diagnosisFocus,
                ),
                const SizedBox(height: AppSpacing.md),
                Autocomplete<Map<String, dynamic>>(
                  optionsBuilder: (TextEditingValue textEditingValue) async {
                    if (textEditingValue.text.isEmpty) {
                      return await _diagnosesService.searchDiagnoses('');
                    }
                    try {
                      return await _diagnosesService.searchDiagnoses(
                        textEditingValue.text,
                      );
                    } catch (e) {
                      return const Iterable<Map<String, dynamic>>.empty();
                    }
                  },
                  displayStringForOption: (option) =>
                      '${option['code']} - ${option['description']}',
                  onSelected: (option) {
                    _diagnosisController.text =
                        '${option['code']} - ${option['description']}';
                    _saveDraft();
                  },
                  fieldViewBuilder:
                      (context, controller, focusNode, onEditingComplete) {
                        // Sync the autocomplete controller with our diagnosis controller
                        controller.text = _diagnosisController.text;
                        controller.addListener(() {
                          if (_diagnosisController.text != controller.text) {
                            _diagnosisController.text = controller.text;
                          }
                        });

                        return TextFormField(
                          controller: controller,
                          focusNode: focusNode,
                          decoration: InputDecoration(
                            labelText: 'Diagnosis (ICD-10)',
                            prefixIcon: const Icon(Icons.local_hospital),
                            border: OutlineInputBorder(
                              borderRadius: AppRadius.mdBorder,
                            ),
                          ),
                          onFieldSubmitted: (_) =>
                              FocusScope.of(context).requestFocus(_notesFocus),
                        );
                      },
                ),
                const SizedBox(height: AppSpacing.md),
                _buildTextField(
                  _notesController,
                  'Notes (Optional)',
                  Icons.notes,
                  maxLines: 2,
                  required: false,
                  focusNode: _notesFocus,
                  nextFocus: _adviceFocus,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const SectionHeader(title: 'Advice & Investigations'),
          DashboardCard(
            child: Column(
              children: [
                _buildTextField(
                  _adviceController,
                  'Advice (Optional)',
                  Icons.lightbulb_outline,
                  maxLines: 2,
                  required: false,
                  focusNode: _adviceFocus,
                  nextFocus: _investigationFocus,
                  trailing: IconButton(
                    icon: const Icon(Icons.list),
                    tooltip: 'Pick Advice',
                    onPressed: _showAdvicePicker,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                _buildTextField(
                  _investigationController,
                  'Investigations (Optional)',
                  Icons.search,
                  maxLines: 2,
                  required: false,
                  focusNode: _investigationFocus,
                  trailing: IconButton(
                    icon: const Icon(Icons.list),
                    tooltip: 'Pick Investigation',
                    onPressed: _showInvestigationPicker,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPrescriptionTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeader(
            title: 'Medicines',
            actionWidget: TextButton.icon(
              onPressed: _showAddMedicineDialog,
              icon: const Icon(Icons.add, color: AppColors.primary),
              label: const Text(
                'Add Medicine',
                style: TextStyle(color: AppColors.primary),
              ),
            ),
          ),
          _buildQuickAddSection(),
          const SizedBox(height: AppSpacing.xs),
          _buildSafetyBanner(),
          // Language toggle for prescription display
          Consumer<PrescriptionLanguageProvider>(
            builder: (context, langProvider, _) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Language selector row
                  Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: Row(
                      children: PrescriptionTranslator.supportedLanguages.map((
                        code,
                      ) {
                        final isSelected = langProvider.langCode == code;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: FilterChip(
                            label: Text(
                              PrescriptionTranslator.languageLabels[code]!,
                              style: TextStyle(
                                fontSize: 12,
                                color: isSelected
                                    ? Colors.white
                                    : AppColors.primary,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                            selected: isSelected,
                            onSelected: (_) => langProvider.setLanguage(code),
                            selectedColor: AppColors.primary,
                            backgroundColor: AppColors.primary.withValues(
                              alpha: 0.08,
                            ),
                            checkmarkColor: Colors.white,
                            side: BorderSide(
                              color: isSelected
                                  ? AppColors.primary
                                  : AppColors.primary.withValues(alpha: 0.3),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  // Medicine list
                  if (_medicines.isEmpty)
                    DashboardCard(
                      child: const Padding(
                        padding: EdgeInsets.all(AppSpacing.md),
                        child: Center(
                          child: Text(
                            'No medicines added yet.',
                            style: TextStyle(color: AppColors.textSecondary),
                          ),
                        ),
                      ),
                    )
                  else
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: _medicines.length,
                      itemBuilder: (context, index) {
                        final med = _medicines[index];
                        final translated = PrescriptionTranslator.translate(
                          med.frequency,
                          med.timing,
                          langProvider.langCode,
                        );
                        final metaParts = [
                          if (med.route.isNotEmpty) med.route,
                          if (med.quantity.isNotEmpty) 'Qty: ${med.quantity}',
                          if (med.instructions.isNotEmpty) med.instructions,
                        ];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                          child: DashboardCard(
                            padding: EdgeInsets.zero,
                            child: ListTile(
                              title: Text(
                                med.medicineName,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${med.dosage} | ${med.frequency} | ${med.duration}',
                                  ),
                                  if (translated.isNotEmpty &&
                                      translated != med.frequency)
                                    Text(
                                      translated,
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                        fontStyle: FontStyle.italic,
                                      ),
                                    ),
                                  if (metaParts.isNotEmpty)
                                    Text(
                                      metaParts.join(' · '),
                                      style: const TextStyle(
                                        color: AppColors.textSecondary,
                                        fontSize: 12,
                                      ),
                                    ),
                                ],
                              ),
                              isThreeLine: true,
                              trailing: IconButton(
                                icon: const Icon(
                                  Icons.delete,
                                  color: AppColors.error,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _medicines.removeAt(index);
                                  });
                                  _runInlineSafetyCheck();
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            onPressed: _checkSafety,
            icon: const Icon(Icons.health_and_safety, color: Colors.green),
            label: const Text(
              'Check Interactions & Safety',
              style: TextStyle(color: Colors.green),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Colors.green),
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
          PrimaryButton(
            onPressed: _saveVisitAndPrescription,
            text: 'Save Visit',
            icon: Icons.check,
          ),
        ],
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label,
    IconData icon, {
    int maxLines = 1,
    bool required = true,
    Widget? trailing,
    FocusNode? focusNode,
    FocusNode? nextFocus,
  }) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      maxLines: maxLines,
      textInputAction: nextFocus != null
          ? TextInputAction.next
          : TextInputAction.done,
      onFieldSubmitted: (_) {
        if (nextFocus != null) {
          FocusScope.of(context).requestFocus(nextFocus);
        }
      },
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        suffixIcon: trailing,
        border: OutlineInputBorder(borderRadius: AppRadius.mdBorder),
      ),
      validator: required
          ? (value) {
              if (value == null || value.trim().isEmpty) {
                return 'Please enter $label';
              }
              return null;
            }
          : null,
    );
  }

  Future<void> _showAdvicePicker() async {
    final adviceList = await DatabaseHelper.instance.getAllAdvice();
    if (adviceList.isEmpty) return;

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Pick Advice'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: adviceList.length,
              itemBuilder: (context, index) {
                final advice = adviceList[index];
                return ListTile(
                  title: Text(advice.adviceText),
                  subtitle: Text(advice.category),
                  onTap: () {
                    setState(() {
                      final currentText = _adviceController.text;
                      if (currentText.isEmpty) {
                        _adviceController.text = advice.adviceText;
                      } else {
                        _adviceController.text =
                            '$currentText\n${advice.adviceText}';
                      }
                    });
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showInvestigationPicker() async {
    final invList = await DatabaseHelper.instance.getAllInvestigations();
    if (invList.isEmpty) return;

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Pick Investigation'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: invList.length,
              itemBuilder: (context, index) {
                final inv = invList[index];
                return ListTile(
                  title: Text(inv.name),
                  subtitle: Text(inv.category),
                  onTap: () {
                    setState(() {
                      final currentText = _investigationController.text;
                      if (currentText.isEmpty) {
                        _investigationController.text = inv.name;
                      } else {
                        _investigationController.text =
                            '$currentText\n${inv.name}';
                      }
                    });
                    Navigator.pop(context);
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        );
      },
    );
  }

  // ── Pediatric Calculator Sheet ──

  /// Opens a bottom sheet that calculates the required liquid volume for a
  /// paediatric patient and appends the result to [routeCtrl] (instructions).
  Future<void> _showPediatricCalcSheet(
    StateSetter setDialogState,
    TextEditingController routeCtrl,
  ) async {
    // Try to fetch the patient's most recent weight from vitals.
    double? knownWeight;
    try {
      final vitals = await DatabaseHelper.instance.getVitalsForPatient(
        widget.patientId,
      );
      final weightVitals = vitals
          .where((v) => v.vitalType == 'weight' && v.isDeleted == 0)
          .toList();
      if (weightVitals.isNotEmpty) {
        knownWeight = weightVitals.first.value;
      }
    } catch (_) {
      // Non-fatal — user can enter weight manually.
    }

    if (!mounted) return;

    final weightCtrl = TextEditingController(
      text: knownWeight != null ? knownWeight.toStringAsFixed(1) : '',
    );
    final dosePerKgCtrl = TextEditingController();
    final concMgCtrl = TextEditingController();
    final concMlCtrl = TextEditingController();
    final calcFormKey = GlobalKey<FormState>();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          ),
          child: Form(
            key: calcFormKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Text(
                      '🧒 Pediatric Dose Calculator',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(sheetCtx),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                if (knownWeight != null)
                  Text(
                    'Patient weight on record: ${knownWeight.toStringAsFixed(1)} kg',
                    style: TextStyle(color: Colors.teal.shade700, fontSize: 12),
                  )
                else
                  const Text(
                    'No weight recorded — enter manually below.',
                    style: TextStyle(color: Colors.orange, fontSize: 12),
                  ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: weightCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Patient Weight (kg)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.monitor_weight_outlined),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Enter weight';
                    }
                    if (double.tryParse(v.trim()) == null) {
                      return 'Invalid number';
                    }
                    if (double.parse(v.trim()) <= 0) {
                      return 'Must be > 0';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: dosePerKgCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Dose Rule (mg / kg)',
                    border: OutlineInputBorder(),
                    prefixIcon: Icon(Icons.science_outlined),
                    hintText: 'e.g. 10',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Enter dose per kg';
                    }
                    if (double.tryParse(v.trim()) == null) {
                      return 'Invalid number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: concMgCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Concentration (mg)',
                          border: OutlineInputBorder(),
                          hintText: 'e.g. 120',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          final n = double.tryParse(v.trim());
                          if (n == null || n <= 0) return 'Must be > 0';
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: concMlCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Base Volume (ml)',
                          border: OutlineInputBorder(),
                          hintText: 'e.g. 5',
                        ),
                        validator: (v) {
                          if (v == null || v.trim().isEmpty) return 'Required';
                          final n = double.tryParse(v.trim());
                          if (n == null || n <= 0) return 'Must be > 0';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  icon: const Icon(Icons.calculate_outlined),
                  label: const Text('Calculate & Apply'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.teal,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () {
                    if (!calcFormKey.currentState!.validate()) return;

                    final weight = double.parse(weightCtrl.text.trim());
                    final dpkg = double.parse(dosePerKgCtrl.text.trim());
                    final concMg = double.parse(concMgCtrl.text.trim());
                    final concMl = double.parse(concMlCtrl.text.trim());

                    final totalDose =
                        PediatricDoseCalculator.computeTotalDoseMg(
                          weightKg: weight,
                          dosePerKg: dpkg,
                        );
                    final volumeStr =
                        PediatricDoseCalculator.calculateLiquidDose(
                          weightKg: weight,
                          dosePerKg: dpkg,
                          concentrationMg: concMg,
                          concentrationMl: concMl,
                        );

                    final calcNote =
                        '[Calculated: ${totalDose.toStringAsFixed(0)}mg -> $volumeStr]';

                    final existing = routeCtrl.text.trim();
                    routeCtrl.text = existing.isEmpty
                        ? calcNote
                        : '$existing $calcNote';

                    Navigator.pop(sheetCtx);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );

    weightCtrl.dispose();
    dosePerKgCtrl.dispose();
    concMgCtrl.dispose();
    concMlCtrl.dispose();
  }

  void _showAddMedicineDialog() {
    final dosageCtrl = TextEditingController();
    final freqCtrl = TextEditingController();
    final durationCtrl = TextEditingController();
    final routeCtrl = TextEditingController();
    final timingCtrl = TextEditingController();
    final quantityCtrl = TextEditingController();
    final instructionsCtrl = TextEditingController();
    String currentMedName = '';
    String currentComposition = '';

    Future<void> applySmartDefaults(
      String medicineName,
      void Function(void Function()) setDialogState,
    ) async {
      MedicineMaster? formularyMatch;
      try {
        final matches = await DatabaseHelper.instance.searchMedicineMaster(medicineName);
        formularyMatch = matches.firstWhere(
          (m) => m.brandName.toLowerCase() == medicineName.toLowerCase(),
          orElse: () => matches.isNotEmpty ? matches.first : throw StateError('none'),
        );
      } catch (_) {
        formularyMatch = null;
      }
      final defaults = resolveDosageDefaults(
        medicineName: medicineName,
        frequentMedicines: _frequentMedicines,
        formularyMatch: formularyMatch,
      );
      setDialogState(() {
        if (dosageCtrl.text.isEmpty && defaults.dosage != null) {
          dosageCtrl.text = defaults.dosage!;
        }
        if (freqCtrl.text.isEmpty && defaults.frequency != null) {
          freqCtrl.text = defaults.frequency!;
        }
        if (durationCtrl.text.isEmpty && defaults.duration != null) {
          durationCtrl.text = defaults.duration!;
        }
        if (routeCtrl.text.isEmpty && defaults.route != null) {
          routeCtrl.text = defaults.route!;
        }
        if (timingCtrl.text.isEmpty && defaults.timing != null) {
          timingCtrl.text = defaults.timing!;
        }
        if (quantityCtrl.text.isEmpty && defaults.quantity != null) {
          quantityCtrl.text = defaults.quantity!;
        }
        if (instructionsCtrl.text.isEmpty && defaults.instructions != null) {
          instructionsCtrl.text = defaults.instructions!;
        }
      });
    }

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Add Medicine'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Autocomplete<ApiMedicineMaster>(
                      optionsBuilder:
                          (TextEditingValue textEditingValue) async {
                            if (textEditingValue.text.length < 2) {
                              return const Iterable<ApiMedicineMaster>.empty();
                            }
                            return _medicineRepository.searchMedicines(
                              textEditingValue.text,
                            );
                          },
                      displayStringForOption: (ApiMedicineMaster option) =>
                          option.displayLabel,
                      onSelected: (ApiMedicineMaster selection) {
                        setDialogState(() {
                          currentMedName = selection.displayLabel;
                          currentComposition = selection.genericName;
                        });
                        applySmartDefaults(selection.name, setDialogState);
                      },
                      fieldViewBuilder:
                          (context, controller, focusNode, onEditingComplete) {
                            controller.addListener(() {
                              currentMedName = controller.text;
                            });
                            return TextField(
                              controller: controller,
                              focusNode: focusNode,
                              onEditingComplete: onEditingComplete,
                              decoration: const InputDecoration(
                                labelText: 'Medicine Name (Search or type)',
                              ),
                            );
                          },
                      optionsViewBuilder: (context, onSelected, options) {
                        return Align(
                          alignment: Alignment.topLeft,
                          child: Material(
                            elevation: 4,
                            child: SizedBox(
                              width: 320,
                              height: 220,
                              child: ListView.builder(
                                padding: EdgeInsets.zero,
                                itemCount: options.length,
                                itemBuilder: (context, index) {
                                  final option = options.elementAt(index);
                                  final salts = option.genericName;
                                  return ListTile(
                                    title: Text(
                                      option.name,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    subtitle: salts.isNotEmpty
                                        ? Text(
                                            salts,
                                            style: const TextStyle(
                                              color: Colors.grey,
                                              fontSize: 12,
                                            ),
                                          )
                                        : null,
                                    onTap: () => onSelected(option),
                                  );
                                },
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                    const SizedBox(height: 8),
                    TextField(
                      controller: dosageCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Dosage (e.g. 500mg)',
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () =>
                            _showPediatricCalcSheet(setDialogState, routeCtrl),
                        icon: const Text('🧒', style: TextStyle(fontSize: 16)),
                        label: const Text(
                          'Pediatric Calc',
                          style: TextStyle(fontSize: 12),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.teal,
                          padding: EdgeInsets.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 4,
                      children:
                          [
                                'Oral',
                                'Topical',
                                'Eye drop',
                                'Ear drop',
                                'IV',
                                'IM',
                                'SC',
                              ]
                              .map(
                                (r) => ActionChip(
                                  label: Text(
                                    r,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onPressed: () =>
                                      setDialogState(() => routeCtrl.text = r),
                                ),
                              )
                              .toList(),
                    ),
                    TextField(
                      controller: routeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Route (e.g. Oral, IV)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      children: ['OD', 'BD', 'TDS', 'QID', 'SOS', 'HS', 'Stat']
                          .map(
                            (f) => ActionChip(
                              label: Text(
                                f,
                                style: const TextStyle(fontSize: 12),
                              ),
                              onPressed: () =>
                                  setDialogState(() => freqCtrl.text = f),
                            ),
                          )
                          .toList(),
                    ),
                    TextField(
                      controller: freqCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Frequency (e.g. OD, BD)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      children:
                          [
                                '3 days',
                                '5 days',
                                '7 days',
                                '10 days',
                                '14 days',
                                '1 month',
                              ]
                              .map(
                                (d) => ActionChip(
                                  label: Text(
                                    d,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                  onPressed: () => setDialogState(
                                    () => durationCtrl.text = d,
                                  ),
                                ),
                              )
                              .toList(),
                    ),
                    TextField(
                      controller: durationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Duration (e.g. 5 days)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 4,
                      children: const [
                        'Before food',
                        'After food',
                        'With food',
                        'Empty stomach',
                        'Bedtime',
                      ].map((t) {
                        return ActionChip(
                          label: Text(t, style: const TextStyle(fontSize: 12)),
                          onPressed: () => setDialogState(() => timingCtrl.text = t),
                        );
                      }).toList(),
                    ),
                    TextField(
                      controller: timingCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Timing (e.g. After food)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: quantityCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Quantity to dispense (e.g. 10 tablets)',
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: instructionsCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Instructions (Optional)',
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final String name = currentMedName.trim();
                    if (name.isNotEmpty && dosageCtrl.text.isNotEmpty) {
                      setState(() {
                        _medicines.add(
                          Medicine(
                            visitId: 'draft-visit',
                            medicineName: name,
                            composition: currentComposition,
                            dosage: dosageCtrl.text.trim(),
                            frequency: freqCtrl.text.trim(),
                            duration: durationCtrl.text.trim(),
                            route: routeCtrl.text.trim(),
                            timing: timingCtrl.text.trim(),
                            quantity: quantityCtrl.text.trim(),
                            instructions: instructionsCtrl.text.trim(),
                          ),
                        );
                      });
                      _saveDraft();
                      _runInlineSafetyCheck();
                      Navigator.pop(context);
                    }
                  },
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _saveVisitAndPrescription() async {
    if (_formKey.currentState!.validate()) {
      final auth = context.read<AuthProvider>();
      final doctorId =
          auth.currentUser?.id ?? '00000000-0000-0000-0000-000000000000';
      final clinicId = auth.currentUser?.clinicId;
      final isOffline = await SettingsService.isOfflineMode();
      final visit = Visit(
        patientId: widget.patientId,
        date: DateTime.now().toIso8601String(),
        symptoms: _symptomsController.text.trim(),
        diagnosis: _diagnosisController.text.trim(),
        notes: _notesController.text.trim(),
        advice: _adviceController.text.trim(),
        investigation: _investigationController.text.trim(),
      );

      String? visitIdString;

      if (!isOffline) {
        // Backend Online Flow
        try {
          final visitResponse = await _apiVisitRepository.createVisit(
            visit: visit,
            doctorId: doctorId,
            prescriptions: _medicines,
            clinicId: clinicId,
          );

          if (visitResponse == null || visitResponse['id'] == null) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Failed to save visit to backend.'),
                ),
              );
            }
            return;
          }

          visitIdString = visitResponse['id'];

          // The visit is now durable, so a lab order can safely point at it.
          // This is intentionally optional: clinicians can finish the visit
          // without ordering investigations.
          if (mounted && visitIdString != null) {
            final orderTests = await showDialog<bool>(
              context: context,
              builder: (dialogContext) => AlertDialog(
                title: const Text('Order lab tests?'),
                content: const Text('You can select investigations from your clinic catalog.'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Not now')),
                  FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: const Text('Order tests')),
                ],
              ),
            );
            if (orderTests == true && mounted) {
              await showModalBottomSheet<bool>(context: context, isScrollControlled: true, builder: (_) => OrderTestsSheet(patientId: widget.patientId, visitId: visitIdString!));
            }
          }

          if (_medicines.isNotEmpty && visitIdString != null) {
            final presPayload = {
              'visit_id': visitIdString,
              'patient_id': widget.patientId,
              'doctor_id': doctorId,
              'instructions': _adviceController.text.trim(),
              'items': _medicines
                  .map(
                    (m) => {
                      'medicine_name': m.medicineName,
                      'composition': m.composition.isNotEmpty ? m.composition : null,
                      'dosage': m.dosage,
                      'frequency': m.frequency,
                      'duration': m.duration,
                      'route': m.route.isNotEmpty ? m.route : null,
                      'timing': m.timing.isNotEmpty ? m.timing : null,
                      'quantity': m.quantity.isNotEmpty ? m.quantity : null,
                      'instructions': m.instructions,
                    },
                  )
                  .toList(),
            };

            final presResp = await _prescriptionRepository.createPrescription(
              presPayload,
            );
            final orderId = presResp['id'];

            if (mounted && orderId != null) {
              final shouldSign = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Sign Prescription?'),
                  content: const Text(
                    'Do you want to digitally sign this prescription order now?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Later'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Sign'),
                    ),
                  ],
                ),
              );

              if (shouldSign == true) {
                await _prescriptionRepository.signPrescription(orderId);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Prescription Signed Successfully'),
                    ),
                  );
                }
              }
            }
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text('API Error: $e')));
          }
          return;
        }
      }

      // Always save to local database for caching / offline support
      final localVisitId = await DatabaseHelper.instance.insertVisit(visit);
      if (isOffline) {
        visitIdString = localVisitId.toString();
      }

      for (var med in _medicines) {
        final medicineToSave = Medicine(
          visitId: visitIdString ?? localVisitId.toString(),
          medicineName: med.medicineName,
          dosage: med.dosage,
          frequency: med.frequency,
          duration: med.duration,
          instructions: med.instructions,
        );
        await DatabaseHelper.instance.insertMedicine(medicineToSave);
      }

      if (mounted) {
        // Ask to create invoice
        final createInvoice = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Visit Saved'),
            content: const Text('Create an invoice for this visit?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Skip'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Create Invoice'),
              ),
            ],
          ),
        );

        if (createInvoice == true && mounted) {
          // Fetch patient name
          final patients = await DatabaseHelper.instance.getAllPatients();
          final match = patients.where((p) => p.patientId == widget.patientId);
          final patientName = match.isNotEmpty ? match.first.name : 'Patient';

          if (mounted) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => CreateInvoiceScreen(
                  patientId: widget.patientId,
                  patientName: patientName,
                  visitId: visitIdString ?? localVisitId.toString(),
                ),
              ),
            );
          }
        }

        if (mounted) Navigator.pop(context);
      }
    }
  }
}
