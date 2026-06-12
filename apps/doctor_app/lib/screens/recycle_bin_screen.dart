import 'package:flutter/material.dart';
import 'package:clinic_domain/models/patient.dart';
import 'package:clinic_domain/models/visit.dart';
import 'package:clinic_domain/models/invoice.dart';
import 'package:clinic_domain/models/report.dart';
import 'package:clinic_domain/models/appointment.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/audit_service.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';

class RecycleBinScreen extends StatefulWidget {
  const RecycleBinScreen({super.key});

  @override
  State<RecycleBinScreen> createState() => _RecycleBinScreenState();
}

class _RecycleBinScreenState extends State<RecycleBinScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _isLoading = true;
  bool _hasError = false;

  List<Patient> _patients = [];
  List<Visit> _visits = [];
  List<Invoice> _invoices = [];
  List<Report> _reports = [];
  List<Appointment> _appointments = [];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) _loadAll();
    });
    _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() { _isLoading = true; _hasError = false; });
    try {
      final db = DatabaseHelper.instance;

      final pMaps = await db.getDeletedRecords('patients');
      _patients = pMaps.map((m) => Patient.fromMap(m)).toList();

      final vMaps = await db.getDeletedRecords('visits');
      _visits = vMaps.map((m) => Visit.fromMap(m)).toList();

      final iMaps = await db.getDeletedRecords('invoices');
      _invoices = iMaps.map((m) => Invoice.fromMap(m)).toList();

      final rMaps = await db.getDeletedRecords('reports');
      _reports = rMaps.map((m) => Report.fromMap(m)).toList();

      final aMaps = await db.getDeletedRecords('appointments');
      _appointments = aMaps.map((m) => Appointment.fromMap(m)).toList();

      if (mounted) setState(() => _isLoading = false);
    } catch (_) {
      if (mounted) setState(() { _isLoading = false; _hasError = true; });
    }
  }

  Future<bool> _confirmAction(String title, String message) async {
    return await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          GhostButton(onPressed: () => Navigator.pop(ctx, false), text: 'Cancel'),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error),
            child: const Text('Confirm'),
          ),
        ],
      ),
    ) ?? false;
  }

  Future<void> _restore(String table, String idColumn, String id, String entityType, String name) async {
    await DatabaseHelper.instance.restoreRecord(table, idColumn, id);
    await AuditService.logRestore(entityType, id, 'Restored $name');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$name restored')));
    _loadAll();
  }

  Future<void> _permDelete(String table, String idColumn, String id, String entityType, String name) async {
    final confirmed = await _confirmAction(
      'Permanently Delete?',
      'This will permanently remove "$name". This cannot be undone.',
    );
    if (!confirmed) return;

    await DatabaseHelper.instance.permanentDelete(table, idColumn, id);
    await AuditService.logAction(
      entityType: entityType, entityId: id,
      action: 'permanent_delete', summary: 'Permanently deleted $name',
    );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$name permanently deleted')));
    _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Recycle Bin'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          tabs: [
            Tab(text: 'Patients (${_patients.length})'),
            Tab(text: 'Visits (${_visits.length})'),
            Tab(text: 'Invoices (${_invoices.length})'),
            Tab(text: 'Reports (${_reports.length})'),
            Tab(text: 'Appts (${_appointments.length})'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _hasError
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 48, color: Colors.red),
                        const SizedBox(height: 16),
                        const Text('Could not load recycle bin', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        const Text('Try again after a moment.', textAlign: TextAlign.center),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(onPressed: _loadAll, icon: const Icon(Icons.refresh), label: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : TabBarView(
              controller: _tabController,
              children: [
                _buildPatientsList(),
                _buildVisitsList(),
                _buildInvoicesList(),
                _buildReportsList(),
                _buildAppointmentsList(),
              ],
            ),
    );
  }

  Widget _emptyMessage(String type) => Center(
    child: EmptyStateCard(
      icon: Icons.delete_outline,
      title: 'No Data',
      message: 'No deleted $type',
    ),
  );

  Widget _actionButtons(String table, String idCol, String id, String type, String name) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          icon: const Icon(Icons.restore, color: AppColors.success),
          tooltip: 'Restore',
          onPressed: () => _restore(table, idCol, id, type, name),
        ),
        IconButton(
          icon: const Icon(Icons.delete_forever, color: AppColors.error),
          tooltip: 'Delete Forever',
          onPressed: () => _permDelete(table, idCol, id, type, name),
        ),
      ],
    );
  }

  Widget _buildPatientsList() {
    if (_patients.isEmpty) return _emptyMessage('patients');
    return ListView.builder(
      itemCount: _patients.length,
      itemBuilder: (_, i) {
        final p = _patients[i];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${p.age} yrs • ${p.sex} • ${p.phone}'),
            trailing: _actionButtons('patients', 'patient_id', p.patientId!, 'patient', p.name),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVisitsList() {
    if (_visits.isEmpty) return _emptyMessage('visits');
    return ListView.builder(
      itemCount: _visits.length,
      itemBuilder: (_, i) {
        final v = _visits[i];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.medical_services)),
            title: Text('Visit #${v.visitId}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${v.date.split('T').first} — ${v.diagnosis}'),
            trailing: _actionButtons('visits', 'visit_id', v.visitId!, 'visit', 'Visit #${v.visitId}'),
            ),
          ),
        );
      },
    );
  }

  Widget _buildInvoicesList() {
    if (_invoices.isEmpty) return _emptyMessage('invoices');
    return ListView.builder(
      itemCount: _invoices.length,
      itemBuilder: (_, i) {
        final inv = _invoices[i];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.receipt)),
            title: Text('Invoice #${inv.id}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${inv.invoiceDate} — ₹${inv.totalAmount.toStringAsFixed(0)}'),
            trailing: _actionButtons('invoices', 'id', inv.id!, 'invoice', 'Invoice #${inv.id}'),
            ),
          ),
        );
      },
    );
  }

  Widget _buildReportsList() {
    if (_reports.isEmpty) return _emptyMessage('reports');
    return ListView.builder(
      itemCount: _reports.length,
      itemBuilder: (_, i) {
        final r = _reports[i];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: CircleAvatar(child: Icon(r.isImage ? Icons.image : Icons.picture_as_pdf)),
              title: Text(Report.categoryLabel(r.category), style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(r.date.split('T').first),
              trailing: _actionButtons('reports', 'report_id', r.reportId!, 'report', Report.categoryLabel(r.category)),
            ),
          ),
        );
      },
    );
  }

  Widget _buildAppointmentsList() {
    if (_appointments.isEmpty) return _emptyMessage('appointments');
    return ListView.builder(
      itemCount: _appointments.length,
      itemBuilder: (_, i) {
        final a = _appointments[i];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
          child: DashboardCard(
            padding: EdgeInsets.zero,
            child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.calendar_today)),
            title: Text('${a.appointmentDate} ${a.appointmentTime}', style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text(a.reason ?? 'No reason'),
            trailing: _actionButtons('appointments', 'id', a.id!, 'appointment', 'Appt ${a.appointmentDate}'),
            ),
          ),
        );
      },
    );
  }
}

