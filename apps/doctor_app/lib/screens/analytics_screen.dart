import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/analytics_service.dart';
import '../services/analytics_export_service.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';
import 'follow_up_due_screen.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  String _rangeLabel = 'This Month';
  late String _fromDate;
  late String _toDate;
  bool _isLoading = true;
  bool _hasError = false;

  // Data
  int _visitCount = 0;
  double _totalRevenue = 0;
  Map<String, int> _newVsReturning = {};
  List<Map<String, dynamic>> _dailyCounts = [];
  List<Map<String, dynamic>> _topDiagnoses = [];
  List<Map<String, dynamic>> _topMedicines = [];
  List<Map<String, dynamic>> _revenueByDay = [];
  Map<String, int> _apptSummary = {};

  @override
  void initState() {
    super.initState();
    _setRange('This Month');
  }

  void _setRange(String label) {
    final now = DateTime.now();
    final fmt = DateFormat('yyyy-MM-dd');
    switch (label) {
      case 'Today':
        _fromDate = fmt.format(now);
        _toDate = _fromDate;
        break;
      case 'This Week':
        final weekStart = now.subtract(Duration(days: now.weekday - 1));
        _fromDate = fmt.format(weekStart);
        _toDate = fmt.format(now);
        break;
      case 'This Month':
        _fromDate = fmt.format(DateTime(now.year, now.month, 1));
        _toDate = fmt.format(now);
        break;
      default:
        return;
    }
    _rangeLabel = label;
    _loadData();
  }

  Future<void> _pickCustomRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
      initialDateRange: DateTimeRange(
        start: DateTime.parse(_fromDate),
        end: DateTime.parse(_toDate),
      ),
    );
    if (picked != null) {
      final fmt = DateFormat('yyyy-MM-dd');
      _fromDate = fmt.format(picked.start);
      _toDate = fmt.format(picked.end);
      _rangeLabel = '$_fromDate — $_toDate';
      _loadData();
    }
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() { _isLoading = true; _hasError = false; });
    try {
      _visitCount = await AnalyticsService.visitCount(_fromDate, _toDate);
      _totalRevenue = await AnalyticsService.totalRevenue(_fromDate, _toDate);
      _newVsReturning = await AnalyticsService.newVsReturning(_fromDate, _toDate);
      _dailyCounts = await AnalyticsService.dailyPatientCount(_fromDate, _toDate);
      _topDiagnoses = await AnalyticsService.topDiagnoses(_fromDate, _toDate, limit: 10);
      _topMedicines = await AnalyticsService.topMedicines(_fromDate, _toDate, limit: 10);
      _revenueByDay = await AnalyticsService.revenueByDay(_fromDate, _toDate);
      _apptSummary = await AnalyticsService.appointmentSummary(_fromDate, _toDate);
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) setState(() { _isLoading = false; _hasError = true; });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Date range selector
        Padding(
          padding: const EdgeInsets.all(12),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _rangeChip('Today'),
                _rangeChip('This Week'),
                _rangeChip('This Month'),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: ActionChip(
                    label: const Text('Custom'),
                    avatar: const Icon(Icons.date_range, size: 18),
                    onPressed: _pickCustomRange,
                  ),
                ),
              ],
            ),
          ),
        ),
        // Body
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _hasError
                  ? _buildErrorState()
                  : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      // Summary cards
                      _buildSummaryCards(),
                      const SizedBox(height: 16),

                      // Visit trend
                      const SectionHeader(title: 'Daily Visits'),
                      if (_dailyCounts.isEmpty)
                        _emptyData()
                      else
                        _buildVisitBars(),
                      const SizedBox(height: AppSpacing.lg),

                      // New vs Returning
                      const SectionHeader(title: 'Patient Breakdown'),
                      _buildNewVsReturning(),
                      const SizedBox(height: AppSpacing.lg),

                      // Top Diagnoses
                      const SectionHeader(title: 'Top Diagnoses'),
                      if (_topDiagnoses.isEmpty)
                        _emptyData()
                      else
                        _buildRankedList(_topDiagnoses, 'diagnosis', 'cnt'),
                      const SizedBox(height: AppSpacing.lg),

                      // Top Medicines
                      const SectionHeader(title: 'Top Medicines'),
                      if (_topMedicines.isEmpty)
                        _emptyData()
                      else
                        _buildRankedList(_topMedicines, 'medicine_name', 'cnt'),
                      const SizedBox(height: AppSpacing.lg),

                      // Revenue
                      const SectionHeader(title: 'Revenue'),
                      _buildRevenueSection(),
                      const SizedBox(height: AppSpacing.lg),

                      // Appointment Summary
                      const SectionHeader(title: 'Appointments'),
                      _buildApptSummary(),
                      const SizedBox(height: AppSpacing.md),

                      // Follow-up due link
                      DashboardCard(
                        padding: EdgeInsets.zero,
                        child: ListTile(
                          leading: const Icon(Icons.event_repeat, color: AppColors.warning),
                          title: const Text('Follow-Up Due List', style: TextStyle(fontWeight: FontWeight.bold)),
                          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const FollowUpDueScreen()),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Export buttons
                      Row(
                        children: [
                          Expanded(
                            child: SecondaryButton(
                              onPressed: _exportCsv,
                              icon: Icons.table_chart,
                              text: 'Export CSV',
                              isFullWidth: true,
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: SecondaryButton(
                              onPressed: _exportPdf,
                              icon: Icons.picture_as_pdf,
                              text: 'Export PDF',
                              isFullWidth: true,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _rangeChip(String label) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: PillFilterChip(
        label: label,
        isSelected: _rangeLabel == label,
        onSelected: (s) { if (s) _setRange(label); },
      ),
    );
  }


  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppSpacing.lg),
              decoration: BoxDecoration(
                color: AppColors.errorBg,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.error_outline, size: 48, color: AppColors.error),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Text('Unable to Load Insights', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'The data could not be loaded. This may be a one-time schema issue that will self-heal.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.lg),
            ElevatedButton.icon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyData() => const Padding(
    padding: EdgeInsets.all(12),
    child: Text('No data for this period', style: TextStyle(color: Colors.grey)),
  );

  Widget _buildSummaryCards() {
    return Row(
      children: [
        _summaryCard('Visits', '$_visitCount', Colors.blue),
        const SizedBox(width: 8),
        _summaryCard('Patients', '${_newVsReturning['total'] ?? 0}', Colors.teal),
        const SizedBox(width: 8),
        _summaryCard('Revenue', '₹${_totalRevenue.toStringAsFixed(0)}', Colors.green),
      ],
    );
  }

  Widget _summaryCard(String label, String value, Color color) {
    return Expanded(
      child: DashboardCard(
        color: color.withValues(alpha: 0.1),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            const SizedBox(height: AppSpacing.xs),
            Text(label, style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }

  Widget _buildVisitBars() {
    final maxCount = _dailyCounts.fold<int>(0, (m, r) {
      final c = r['patient_count'] as int? ?? 0;
      return c > m ? c : m;
    });
    return DashboardCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: _dailyCounts.map((row) {
          final date = (row['visit_date'] as String?) ?? '';
          final count = row['patient_count'] as int? ?? 0;
          final fraction = maxCount > 0 ? count / maxCount : 0.0;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(width: 70, child: Text(date.length >= 10 ? date.substring(5) : date, style: const TextStyle(fontSize: 11))),
                Expanded(
                  child: LinearProgressIndicator(
                    value: fraction,
                    backgroundColor: Colors.grey.shade200,
                    color: AppColors.secondary,
                    minHeight: 14,
                  ),
                ),
                  const SizedBox(width: 8),
                  Text('$count', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildNewVsReturning() {
    final newC = _newVsReturning['new'] ?? 0;
    final retC = _newVsReturning['returning'] ?? 0;
    final total = newC + retC;
    return DashboardCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          _statChip('New', '$newC', AppColors.success),
          const SizedBox(width: AppSpacing.md),
          _statChip('Returning', '$retC', AppColors.primary),
          const Spacer(),
          if (total > 0)
            SizedBox(
              width: 60, height: 60,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CircularProgressIndicator(
                    value: newC / total,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.2),
                    color: AppColors.success,
                    strokeWidth: 8,
                  ),
                  Center(child: Text('${(newC / total * 100).round()}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold))),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _statChip(String label, String value, Color color) {
    return Column(
      children: [
        Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
        Text(label, style: TextStyle(fontSize: 12, color: color)),
      ],
    );
  }

  Widget _buildRankedList(List<Map<String, dynamic>> data, String nameKey, String countKey) {
    return DashboardCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        children: List.generate(data.length, (i) {
          final name = data[i][nameKey] as String? ?? '';
          final count = data[i][countKey] as int? ?? 0;
          return ListTile(
            dense: true,
            leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
            title: Text(name, style: const TextStyle(fontSize: 14)),
            trailing: Chip(label: Text('$count'), visualDensity: VisualDensity.compact),
          );
        }),
      ),
    );
  }

  Widget _buildRevenueSection() {
    if (_revenueByDay.isEmpty) return _emptyData();
    return DashboardCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        children: _revenueByDay.map((row) {
          final date = row['invoice_date'] as String? ?? '';
          final rev = (row['revenue'] as num?)?.toDouble() ?? 0;
          final cnt = row['invoice_count'] as int? ?? 0;
          return ListTile(
            dense: true,
            title: Text(date),
            trailing: Text('₹${rev.toStringAsFixed(0)} ($cnt inv)', style: const TextStyle(fontWeight: FontWeight.bold)),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildApptSummary() {
    final total = _apptSummary['total'] ?? 0;
    if (total == 0) return _emptyData();
    return DashboardCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm, runSpacing: AppSpacing.sm,
        children: [
          _apptChip('Completed', _apptSummary['completed'] ?? 0, AppColors.success),
          _apptChip('No-Show', _apptSummary['no_show'] ?? 0, AppColors.error),
          _apptChip('Cancelled', _apptSummary['cancelled'] ?? 0, AppColors.warning),
          _apptChip('Booked', _apptSummary['booked'] ?? 0, AppColors.primary),
        ],
      ),
    );
  }

  Widget _apptChip(String label, int count, Color color) {
    return Chip(
      avatar: CircleAvatar(backgroundColor: color, radius: 8),
      label: Text('$label: $count'),
    );
  }

  Future<void> _exportCsv() async {
    // Combine key metrics into a summary CSV
    final headers = ['Metric', 'Value'];
    final rows = <List<String>>[
      ['Date Range', '$_fromDate to $_toDate'],
      ['Total Visits', '$_visitCount'],
      ['Total Patients', '${_newVsReturning['total'] ?? 0}'],
      ['New Patients', '${_newVsReturning['new'] ?? 0}'],
      ['Returning Patients', '${_newVsReturning['returning'] ?? 0}'],
      ['Total Revenue', '₹${_totalRevenue.toStringAsFixed(2)}'],
      ['Appointments Completed', '${_apptSummary['completed'] ?? 0}'],
      ['No-Shows', '${_apptSummary['no_show'] ?? 0}'],
    ];
    for (var d in _topDiagnoses) {
      rows.add(['Top Diagnosis: ${d['diagnosis']}', '${d['cnt']}']);
    }
    for (var m in _topMedicines) {
      rows.add(['Top Medicine: ${m['medicine_name']}', '${m['cnt']}']);
    }
    await AnalyticsExportService.exportCsv(
      reportName: 'Clinic Analytics $_fromDate to $_toDate',
      headers: headers, rows: rows,
    );
  }

  Future<void> _exportPdf() async {
    final headers = ['Metric', 'Value'];
    final rows = <List<String>>[
      ['Date Range', '$_fromDate to $_toDate'],
      ['Total Visits', '$_visitCount'],
      ['Total Patients', '${_newVsReturning['total'] ?? 0}'],
      ['New Patients', '${_newVsReturning['new'] ?? 0}'],
      ['Returning Patients', '${_newVsReturning['returning'] ?? 0}'],
      ['Total Revenue', '₹${_totalRevenue.toStringAsFixed(2)}'],
      ['Appointments Completed', '${_apptSummary['completed'] ?? 0}'],
      ['No-Shows', '${_apptSummary['no_show'] ?? 0}'],
    ];
    for (var d in _topDiagnoses) {
      rows.add(['Top Diagnosis: ${d['diagnosis']}', '${d['cnt']}']);
    }
    for (var m in _topMedicines) {
      rows.add(['Top Medicine: ${m['medicine_name']}', '${m['cnt']}']);
    }
    await AnalyticsExportService.exportPdf(
      reportName: 'Clinic Analytics Report',
      subtitle: '$_fromDate to $_toDate',
      headers: headers, rows: rows,
    );
  }
}
