import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import '../models/appointment_request.dart';
import '../models/ai_assist_models.dart';
import '../services/database_helper.dart';
import '../services/appointment_request_service.dart';
import '../services/ai_assist_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_radius.dart';
import '../widgets/common/buttons.dart';
import '../widgets/common/cards.dart';
import '../widgets/common/chips.dart';

class AppointmentRequestInboxScreen extends StatefulWidget {
  const AppointmentRequestInboxScreen({super.key});

  @override
  State<AppointmentRequestInboxScreen> createState() => _AppointmentRequestInboxScreenState();
}

class _AppointmentRequestInboxScreenState extends State<AppointmentRequestInboxScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<AppointmentRequest> _pendingRequests = [];
  List<AppointmentRequest> _processedRequests = [];
  bool _isLoading = false;

  final Map<int, StructuredAppointmentTriage> _aiTriageDrafts = {};
  final Set<int> _loadingTriage = {};

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadRequests();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadRequests() async {
    setState(() => _isLoading = true);
    try {
      final pending = await DatabaseHelper.instance.getAppointmentRequestsByStatus('pending');
      final all = await DatabaseHelper.instance.getAllAppointmentRequests();
      final processed = all.where((r) => r.status != 'pending').toList();

      if (mounted) {
        setState(() {
          _pendingRequests = pending;
          _processedRequests = processed;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading requests: $e')),
        );
      }
    }
  }

  Future<void> _approveRequest(AppointmentRequest req) async {
    final patientIdController = TextEditingController();
    final timeController = TextEditingController(text: req.preferredTimeRange.split('-').first);

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Approve Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Requester: ${req.requesterName}'),
            Text('Date: ${req.preferredDate}'),
            Text('Time Range: ${req.preferredTimeRange}'),
            const SizedBox(height: 16),
            TextField(
              controller: patientIdController,
              decoration: const InputDecoration(
                labelText: 'Patient ID (enter existing or 0 for new)',
                border: OutlineInputBorder(),
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: timeController,
              decoration: const InputDecoration(
                labelText: 'Appointment Time (HH:MM)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('Approve'),
          ),
        ],
      ),
    );

    if (result == true) {
      final patientId = int.tryParse(patientIdController.text) ?? 0;
      final time = timeController.text.isNotEmpty ? timeController.text : '09:00';

      await AppointmentRequestService.instance.approveRequest(req, patientId, time);
      _loadRequests();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request approved and appointment created')),
        );
      }
    }
  }

  Future<void> _rejectRequest(AppointmentRequest req) async {
    final reasonController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Request'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Rejecting request from ${req.requesterName}'),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              decoration: const InputDecoration(
                labelText: 'Rejection Reason',
                border: OutlineInputBorder(),
              ),
              maxLines: 2,
            ),
          ],
        ),
        actions: [
          GhostButton(
            onPressed: () => Navigator.pop(ctx, false),
            text: 'Cancel',
          ),
          PrimaryButton(
            onPressed: () => Navigator.pop(ctx, true),
            backgroundColor: AppColors.error,
            text: 'Reject',
            isFullWidth: false,
          ),
        ],
      ),
    );

    if (result == true) {
      final reason = reasonController.text.isNotEmpty ? reasonController.text : 'No reason provided';
      await AppointmentRequestService.instance.rejectRequest(req, reason);
      _loadRequests();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request rejected')),
        );
      }
    }
  }

  Future<void> _proposeNewSlot(AppointmentRequest req) async {
    DateTime selectedDate = DateTime.now().add(const Duration(days: 1));
    TimeOfDay startTime = const TimeOfDay(hour: 10, minute: 0);
    TimeOfDay endTime = const TimeOfDay(hour: 11, minute: 0);

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Propose New Slot'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Counter-proposing for ${req.requesterName}'),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Date: ${selectedDate.toLocal().toString().split(' ')[0]}'),
                trailing: const Icon(Icons.calendar_today, color: Colors.teal),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: selectedDate,
                    firstDate: DateTime.now(),
                    lastDate: DateTime(2101),
                  );
                  if (picked != null) {
                    setDialogState(() => selectedDate = picked);
                  }
                },
              ),
              Row(
                children: [
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('From: ${startTime.format(ctx)}'),
                      onTap: () async {
                        final picked = await showTimePicker(context: ctx, initialTime: startTime);
                        if (picked != null) setDialogState(() => startTime = picked);
                      },
                    ),
                  ),
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('To: ${endTime.format(ctx)}'),
                      onTap: () async {
                        final picked = await showTimePicker(context: ctx, initialTime: endTime);
                        if (picked != null) setDialogState(() => endTime = picked);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          actions: [
            GhostButton(
              onPressed: () => Navigator.pop(ctx, false),
              text: 'Cancel',
            ),
            PrimaryButton(
              onPressed: () => Navigator.pop(ctx, true),
              text: 'Propose',
              isFullWidth: false,
            ),
          ],
        ),
      ),
    );

    if (result == true) {
      final dateStr = "${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}";
      final timeRange = "${startTime.hour.toString().padLeft(2, '0')}:${startTime.minute.toString().padLeft(2, '0')}-${endTime.hour.toString().padLeft(2, '0')}:${endTime.minute.toString().padLeft(2, '0')}";
      await AppointmentRequestService.instance.proposeNewSlot(req, dateStr, timeRange);
      _loadRequests();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('New slot proposed')),
        );
      }
    }
  }

  Future<void> _simulateRequest() async {
    await AppointmentRequestService.instance.simulateIncomingRequest();
    _loadRequests();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Simulated request created')),
      );
    }
  }

  Future<void> _generateTriage(AppointmentRequest req) async {
    final aiService = AiAssistService();
    if (!await aiService.isAiAvailable()) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Configure Gemini API Key.')));
      return;
    }
    
    setState(() => _loadingTriage.add(req.id!));
    try {
      final textToAnalyze = "Specialty: ${req.specialty ?? 'Any'}\nReason: ${req.reasonForVisit ?? 'Routine checkup requested'}";
      final draft = await aiService.getAppointmentTriage(textToAnalyze);
      if (draft != null && mounted) {
        setState(() => _aiTriageDrafts[req.id!] = draft);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Failed to generate AI Triage.')));
      }
    } finally {
      if (mounted) setState(() => _loadingTriage.remove(req.id!));
    }
  }

  Widget _statusChipWidget(String status) {
    switch (status) {
      case 'pending': return StatusChip.warning('PENDING');
      case 'approved': return StatusChip.success('APPROVED');
      case 'rejected': return StatusChip.error('REJECTED');
      case 'reschedule_proposed': return StatusChip.info('RESCHEDULE PROPOSED');
      case 'expired': return StatusChip(label: 'EXPIRED', color: AppColors.textTertiary, backgroundColor: AppColors.textTertiary.withValues(alpha: 0.1));
      default: return StatusChip.info(status.toUpperCase());
    }
  }

  Widget _buildRequestCard(AppointmentRequest req, {bool showActions = false}) {
    return DashboardCard(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: Colors.teal.shade100,
                  foregroundColor: Colors.teal.shade900,
                  child: Text(req.requesterName.isNotEmpty ? req.requesterName[0].toUpperCase() : '?'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(req.requesterName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      Text(req.requesterPhone, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
                    ],
                  ),
                ),
                _statusChipWidget(req.status),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.calendar_today, size: 14, color: Colors.teal),
                const SizedBox(width: 6),
                Text(req.preferredDate, style: const TextStyle(fontSize: 13)),
                const SizedBox(width: 16),
                const Icon(Icons.access_time, size: 14, color: Colors.teal),
                const SizedBox(width: 6),
                Text(req.preferredTimeRange, style: const TextStyle(fontSize: 13)),
              ],
            ),
            if (req.specialty != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(Icons.medical_services, size: 14, color: Colors.teal),
                  const SizedBox(width: 6),
                  Text(req.specialty!, style: const TextStyle(fontSize: 13)),
                ],
              ),
            ],
            if (req.reasonForVisit != null) ...[
              const SizedBox(height: 4),
              Text('Reason: ${req.reasonForVisit}', style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
            ],
            if (req.sourceType == 'simulated') ...[
              const SizedBox(height: 4),
              Text('⚙ Simulated', style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontStyle: FontStyle.italic)),
            ],
            if (req.proposedNewSlot != null) ...[
              const SizedBox(height: 4),
              Text('Proposed: ${req.proposedNewSlot}', style: const TextStyle(fontSize: 13, color: Colors.blue, fontWeight: FontWeight.w500)),
            ],
            if (req.status == 'pending') ...[
              const SizedBox(height: AppSpacing.md),
              if (_aiTriageDrafts.containsKey(req.id!))
                Container(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(color: AppColors.secondary.withValues(alpha: 0.1), borderRadius: AppRadius.mdBorder),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(children: [Icon(Icons.auto_awesome, color: AppColors.secondary, size: 14), SizedBox(width: AppSpacing.xs), Text('AI Triage Hint', style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.secondary, fontSize: 13))]),
                      const SizedBox(height: AppSpacing.xs),
                      Text('Urgency: ${_aiTriageDrafts[req.id!]!.urgencyHint}', style: const TextStyle(fontSize: 12)),
                      Text('Specialty: ${_aiTriageDrafts[req.id!]!.suggestedSpecialty}', style: const TextStyle(fontSize: 12)),
                      Text('Duration: ${_aiTriageDrafts[req.id!]!.suggestedDuration} mins', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                )
              else
                Align(
                  alignment: Alignment.centerLeft,
                  child: GhostButton(
                    onPressed: _loadingTriage.contains(req.id) ? null : () => _generateTriage(req),
                    icon: _loadingTriage.contains(req.id) ? null : Icons.auto_awesome,
                    text: _loadingTriage.contains(req.id) ? 'Analyzing...' : 'Request AI Triage',
                    color: AppColors.secondary,
                  ),
                ),
            ],
            if (showActions) ...[
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.xs,
                alignment: WrapAlignment.end,
                children: [
                  SecondaryButton(
                    onPressed: () => _proposeNewSlot(req),
                    icon: Icons.schedule,
                    text: 'Reschedule',
                    isFullWidth: false,
                    foregroundColor: AppColors.warning,
                    sideColor: AppColors.warningBg,
                  ),
                  SecondaryButton(
                    onPressed: () => _rejectRequest(req),
                    icon: Icons.close,
                    text: 'Reject',
                    isFullWidth: false,
                    foregroundColor: AppColors.error,
                    sideColor: AppColors.errorBg,
                  ),
                  PrimaryButton(
                    onPressed: () => _approveRequest(req),
                    icon: Icons.check,
                    text: 'Approve',
                    isFullWidth: false,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Appointment Requests'),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: 'Pending (${_pendingRequests.length})'),
            Tab(text: 'Processed (${_processedRequests.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _pendingRequests.isEmpty
                    ? const EmptyStateCard(icon: Icons.inbox, title: 'No Requests', message: 'No pending appointment requests')
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: _pendingRequests.length,
                        separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (ctx, i) => _buildRequestCard(_pendingRequests[i], showActions: true),
                      ),
                _processedRequests.isEmpty
                    ? const EmptyStateCard(icon: Icons.check_circle, title: 'No History', message: 'No processed appointment requests')
                    : ListView.separated(
                        padding: const EdgeInsets.all(AppSpacing.md),
                        itemCount: _processedRequests.length,
                        separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (ctx, i) => _buildRequestCard(_processedRequests[i]),
                      ),
              ],
            ),
      floatingActionButton: kDebugMode ? FloatingActionButton.extended(
        onPressed: _simulateRequest,
        icon: const Icon(Icons.science),
        label: const Text('Simulate Request'),
        backgroundColor: Colors.deepPurple,
      ) : null,
    );
  }
}
