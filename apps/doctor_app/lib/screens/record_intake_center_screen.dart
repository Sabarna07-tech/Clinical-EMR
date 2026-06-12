import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:clinic_domain/models/inbound_record.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';
import '../services/ai_assist_service.dart';
import '../services/settings_service.dart';
import '../services/api_report_repository.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';

class RecordIntakeCenterScreen extends StatefulWidget {
  const RecordIntakeCenterScreen({super.key});

  @override
  State<RecordIntakeCenterScreen> createState() =>
      _RecordIntakeCenterScreenState();
}

class _RecordIntakeCenterScreenState extends State<RecordIntakeCenterScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<InboundRecord> _pendingRecords = [];
  List<InboundRecord> _linkedRecords = [];
  List<InboundRecord> _archivedRecords = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _selectedCategory = 'All';

  static const List<String> _categories = [
    'All',
    'lab_test',
    'prescription',
    'scan',
    'discharge_summary',
    'vaccination',
    'consultation_note',
    'invoice',
    'other',
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadRecords();
  }

  Future<void> _loadRecords() async {
    setState(() => _isLoading = true);
    final pending = await DatabaseHelper.instance.getInboundRecords(
      status: 'pending',
    );
    final linked = await DatabaseHelper.instance.getInboundRecords(
      status: 'linked',
    );
    final archivedRej = await DatabaseHelper.instance.getInboundRecords();

    _pendingRecords = pending;
    _linkedRecords = linked;
    _archivedRecords = archivedRej
        .where(
          (r) => r.reviewStatus == 'rejected' || r.reviewStatus == 'archived',
        )
        .toList();

    if (mounted) setState(() => _isLoading = false);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<InboundRecord> _filterRecords(List<InboundRecord> records) {
    return records.where((r) {
      final matchesCategory =
          _selectedCategory == 'All' || r.category == _selectedCategory;
      final query = _searchQuery.toLowerCase();
      final matchesSearch =
          query.isEmpty ||
          r.title.toLowerCase().contains(query) ||
          (r.extractedSummary?.toLowerCase().contains(query) ?? false);
      return matchesCategory && matchesSearch;
    }).toList();
  }

  Future<void> _simulateMockUpload() async {
    final now = DateTime.now().toIso8601String();
    final mockRecord = InboundRecord(
      title: 'Mock Patient Upload - Blood Test',
      category: 'lab_test',
      sourceType: 'patient_app',
      createdAt: now,
      updatedAt: now,
      payloadJson: jsonEncode({
        'note': 'Uploaded from mock patient app simulation',
      }),
      extractedSummary:
          'Draft summary: Hemoglobin 14.2 g/dL. Everything looks normal.',
      tags: 'blood, routine',
    );
    await DatabaseHelper.instance.insertInboundRecord(mockRecord);
    await AuditService.logCreate(
      'inbound_record',
      '0',
      'Simulated mock patient upload',
    );
    _loadRecords();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Mock record injected to queue!')),
      );
    }
  }

  void _showRecordDetails(InboundRecord record) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (ctx, scrollController) => _RecordDetailSheet(
          record: record,
          scrollController: scrollController,
          onStatusChanged: _loadRecords,
        ),
      ),
    );
  }

  Widget _buildRecordList(List<InboundRecord> records) {
    final filtered = _filterRecords(records);
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (filtered.isEmpty) {
      return Center(
        child: Text(
          _searchQuery.isEmpty
              ? 'No records found.'
              : 'No records match your search.',
          style: const TextStyle(fontSize: 16, color: Colors.grey),
        ),
      );
    }
    return ListView.builder(
      itemCount: filtered.length,
      padding: const EdgeInsets.all(12),
      itemBuilder: (context, index) {
        final record = filtered[index];
        return DashboardCard(
          padding: EdgeInsets.zero,
          child: ListTile(
            contentPadding: const EdgeInsets.all(AppSpacing.md),
            leading: CircleAvatar(
              backgroundColor: _getCategoryColor(record.category),
              child: Icon(
                _getCategoryIcon(record.category),
                color: Colors.white,
              ),
            ),
            title: Text(
              record.title,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 4),
                Text(
                  'Date: ${record.createdAt.split('T').first}',
                  style: const TextStyle(fontSize: 12),
                ),
                if (record.patientId != null)
                  Text(
                    'Linked Patient ID: ${record.patientId}',
                    style: const TextStyle(fontSize: 12, color: Colors.teal),
                  ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    PillFilterChip(
                      label: record.category.replaceAll('_', ' ').toUpperCase(),
                      isSelected: false,
                      onSelected: (_) {},
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    PillFilterChip(
                      label: record.sourceType
                          .replaceAll('_', ' ')
                          .toUpperCase(),
                      isSelected: true,
                      onSelected: (_) {},
                    ),
                  ],
                ),
              ],
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showRecordDetails(record),
          ),
        );
      },
    );
  }

  IconData _getCategoryIcon(String category) {
    switch (category) {
      case 'lab_test':
        return Icons.science;
      case 'prescription':
        return Icons.medication;
      case 'scan':
        return Icons.broken_image;
      case 'discharge_summary':
        return Icons.summarize;
      case 'vaccination':
        return Icons.vaccines;
      case 'consultation_note':
        return Icons.note_alt;
      case 'invoice':
        return Icons.receipt;
      default:
        return Icons.description;
    }
  }

  Color _getCategoryColor(String category) {
    switch (category) {
      case 'lab_test':
        return AppColors.primary;
      case 'prescription':
        return AppColors.secondary;
      case 'scan':
        return Colors.purple;
      case 'discharge_summary':
        return AppColors.warning;
      case 'vaccination':
        return AppColors.success;
      case 'consultation_note':
        return Colors.indigo;
      case 'invoice':
        return AppColors.textTertiary;
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shared Records Intake'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_to_queue),
            tooltip: 'Inject Mock Upload',
            onPressed: _simulateMockUpload,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(110),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 8.0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _selectedCategory,
                            isExpanded: true,
                            items: _categories
                                .map(
                                  (c) => DropdownMenuItem(
                                    value: c,
                                    child: Text(
                                      c == 'All'
                                          ? 'All Categories'
                                          : c
                                                .replaceAll('_', ' ')
                                                .toUpperCase(),
                                      style: const TextStyle(fontSize: 14),
                                    ),
                                  ),
                                )
                                .toList(),
                            onChanged: (v) =>
                                setState(() => _selectedCategory = v ?? 'All'),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 3,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: TextField(
                          decoration: const InputDecoration(
                            hintText: 'Search...',
                            prefixIcon: Icon(Icons.search, size: 20),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 14),
                          ),
                          onChanged: (v) => setState(() => _searchQuery = v),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              TabBar(
                controller: _tabController,
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(text: 'Pending (${_pendingRecords.length})'),
                  Tab(text: 'Linked (${_linkedRecords.length})'),
                  Tab(text: 'Archived'),
                ],
              ),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildRecordList(_pendingRecords),
          _buildRecordList(_linkedRecords),
          _buildRecordList(_archivedRecords),
        ],
      ),
    );
  }
}

// ----------------------------------------------------
// Details & Review Bottom Sheet
// ----------------------------------------------------
class _RecordDetailSheet extends StatefulWidget {
  final InboundRecord record;
  final ScrollController scrollController;
  final VoidCallback onStatusChanged;

  const _RecordDetailSheet({
    required this.record,
    required this.scrollController,
    required this.onStatusChanged,
  });

  @override
  State<_RecordDetailSheet> createState() => _RecordDetailSheetState();
}

class _RecordDetailSheetState extends State<_RecordDetailSheet> {
  late InboundRecord _record;
  bool _isGeneratingSummary = false;
  Patient? _linkedPatient;

  @override
  void initState() {
    super.initState();
    _record = widget.record;
    _loadLinkedPatient();
  }

  Future<void> _loadLinkedPatient() async {
    if (_record.patientId != null) {
      final patients = await DatabaseHelper.instance.getAllPatients();
      final found = patients
          .where((p) => p.patientId == _record.patientId)
          .toList();
      if (found.isNotEmpty && mounted) {
        setState(() => _linkedPatient = found.first);
      }
    }
  }

  Future<void> _generateDraftSummary() async {
    final aiService = AiAssistService();
    if (!await aiService.isAiAvailable()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Configure Gemini API Key to use AI.')),
      );
      return;
    }

    setState(() => _isGeneratingSummary = true);

    try {
      final rawContext =
          "Title: ${_record.title}\nPayload: ${_record.payloadJson}\nTags: ${_record.tags ?? ''}";
      final draft = await aiService.getRecordTriageDraft(rawContext);

      if (draft != null) {
        final generatedText =
            "AI Triage Category: ${draft.category.toUpperCase()}\nDate found: ${draft.date}\nKey Terms: ${draft.keyTerms.join(', ')}\nSummary: ${draft.shortSummary}";
        final updated = _record.copyWith(
          category: draft.category, // Auto-update category suggestion
          extractedSummary: generatedText,
          updatedAt: DateTime.now().toIso8601String(),
        );
        await DatabaseHelper.instance.updateInboundRecord(updated);
        setState(() {
          _record = updated;
          _isGeneratingSummary = false;
        });
      } else {
        setState(() => _isGeneratingSummary = false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Failed to generate AI Triage Draft.'),
            ),
          );
        }
      }
    } catch (e) {
      setState(() => _isGeneratingSummary = false);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  Future<void> _linkToPatient() async {
    final patients = await DatabaseHelper.instance.getAllPatients();
    if (!mounted) return;

    final selectedPatientId = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Select Patient to Link'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: patients.length,
              itemBuilder: (c, i) => ListTile(
                title: Text(patients[i].name),
                subtitle: Text(
                  'ID: ${patients[i].patientId} | ${patients[i].phone}',
                ),
                onTap: () => Navigator.pop(ctx, patients[i].patientId),
              ),
            ),
          ),
        );
      },
    );

    if (selectedPatientId != null) {
      final now = DateTime.now().toIso8601String();
      // Only set link, don't auto-accept
      final updated = _record.copyWith(
        patientId: selectedPatientId,
        updatedAt: now,
      );
      await DatabaseHelper.instance.updateInboundRecord(updated);
      await AuditService.logUpdate(
        'inbound_record',
        _record.id!,
        'Linked to patient $selectedPatientId',
      );

      setState(() => _record = updated);
      await _loadLinkedPatient();
      widget.onStatusChanged();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Linked to patient!')));
      }
    }
  }

  Future<void> _updateStatus(String status) async {
    if (status == 'linked' && _record.patientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Must link to a patient before accepting.'),
        ),
      );
      return;
    }

    final now = DateTime.now().toIso8601String();
    final updated = _record.copyWith(
      reviewStatus: status,
      updatedAt: now,
      reviewedBy: 'doctor',
    );
    await DatabaseHelper.instance.updateInboundRecord(updated);

    // Auto convert to a `Report` if accepted and linked
    if (status == 'linked' && updated.patientId != null) {
      final newReport = Report(
        patientId: updated.patientId!,
        visitId: null, // Standalone report
        filePath:
            updated.filePath ??
            'import:${updated.id}', // reference to payload or file
        reportType: updated.category,
        date: updated.createdAt,
        category: updated.category,
        notes:
            "Imported via Share Center: ${updated.title}\n${updated.extractedSummary ?? ''}",
      );

      final isOffline = await SettingsService.isOfflineMode();
      if (!isOffline) {
        try {
          final repo = ApiReportRepository();
          await repo.uploadReport({
            'patient_id': newReport.patientId,
            'report_type': newReport.reportType,
            'date': newReport.date,
            'category': newReport.category,
            'notes': newReport.notes,
            'file_path': newReport.filePath,
          });
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to sync report to backend: $e')),
            );
          }
        }
      }

      await DatabaseHelper.instance.insertReport(newReport);
    }

    await AuditService.logUpdate(
      'inbound_record',
      _record.id!,
      'Status changed to $status',
    );
    widget.onStatusChanged();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(20),
      child: ListView(
        controller: widget.scrollController,
        children: [
          Text(
            _record.title,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              StatusChip.info('STATUS: ${_record.reviewStatus.toUpperCase()}'),
              PillFilterChip(
                label: 'CAT: ${_record.category.toUpperCase()}',
                isSelected: false,
                onSelected: (_) {},
              ),
              PillFilterChip(
                label: 'SRC: ${_record.sourceType.toUpperCase()}',
                isSelected: true,
                onSelected: (_) {},
              ),
            ],
          ),
          const Divider(height: AppSpacing.xl),

          const SectionHeader(title: 'Details'),
          const SizedBox(height: AppSpacing.sm),
          Text('Submission Date: ${_record.createdAt}'),
          const SizedBox(height: AppSpacing.md),

          if (_record.extractedSummary != null) ...[
            Container(
              padding: const EdgeInsets.all(AppSpacing.md),
              decoration: BoxDecoration(
                color: AppColors.secondary.withValues(alpha: 0.1),
                borderRadius: AppRadius.mdBorder,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        color: AppColors.secondary,
                        size: 16,
                      ),
                      SizedBox(width: AppSpacing.xs),
                      Text(
                        'AI Summary',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.secondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(_record.extractedSummary!),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],

          const SectionHeader(title: 'Link to Patient'),
          const SizedBox(height: AppSpacing.sm),
          ListTile(
            shape: RoundedRectangleBorder(
              borderRadius: AppRadius.mdBorder,
              side: const BorderSide(color: AppColors.borderDark),
            ),
            leading: const Icon(Icons.person),
            title: Text(_linkedPatient?.name ?? 'Not linked to any patient'),
            subtitle: _linkedPatient != null
                ? Text(
                    'ID: ${_linkedPatient!.patientId} | ${_linkedPatient!.phone}',
                  )
                : const Text('Tap to search and link'),
            trailing: _record.reviewStatus == 'pending'
                ? const Icon(Icons.link)
                : null,
            onTap: _record.reviewStatus == 'pending' ? _linkToPatient : null,
          ),

          const Divider(height: AppSpacing.xl),

          if (_record.reviewStatus == 'pending') ...[
            const SectionHeader(title: 'Review Actions'),
            const SizedBox(height: AppSpacing.md),
            if (_record.extractedSummary == null) ...[
              GhostButton(
                onPressed: _isGeneratingSummary ? null : _generateDraftSummary,
                icon: _isGeneratingSummary ? null : Icons.auto_awesome,
                text: _isGeneratingSummary
                    ? 'Drafting...'
                    : 'Request AI Draft Summary',
                color: AppColors.secondary,
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Row(
              children: [
                Expanded(
                  child: SecondaryButton(
                    onPressed: () => _updateStatus('rejected'),
                    text: 'Reject',
                    foregroundColor: AppColors.error,
                    sideColor: AppColors.errorBg,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: PrimaryButton(
                    onPressed: () => _updateStatus('linked'),
                    text: 'Accept & Save',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
