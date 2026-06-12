import 'package:flutter/material.dart';
import 'package:clinic_domain/models/invoice.dart';
import 'package:clinic_local_cache/database_helper.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/theme/app_radius.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';

class DailySummaryScreen extends StatefulWidget {
  const DailySummaryScreen({super.key});

  @override
  State<DailySummaryScreen> createState() => _DailySummaryScreenState();
}

class _DailySummaryScreenState extends State<DailySummaryScreen> {
  DateTime _selectedDate = DateTime.now();
  Map<String, dynamic> _summary = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSummary();
  }

  String _formatDate(DateTime d) =>
      "${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}";

  Future<void> _loadSummary() async {
    setState(() => _isLoading = true);
    final data = await DatabaseHelper.instance.getDailySummary(_formatDate(_selectedDate));
    if (mounted) setState(() { _summary = data; _isLoading = false; });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2101),
      builder: (context, child) {
        return Theme(
          data: ThemeData.light().copyWith(
            colorScheme: const ColorScheme.light(primary: AppColors.primary),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
      _loadSummary();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Daily Cash Summary')),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Date Picker
                  DashboardCard(
                    padding: EdgeInsets.zero,
                    child: ListTile(
                      leading: const Icon(Icons.calendar_today, color: AppColors.primary),
                      title: Text(
                        _formatDate(_selectedDate),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      trailing: TextButton(
                        onPressed: _pickDate,
                        child: const Text('Change'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Summary Cards
                  _summaryCard('Total Revenue', _summary['totalRevenue'] ?? 0.0, Icons.account_balance_wallet, AppColors.primary),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(child: _summaryCard('Cash', _summary['totalCash'] ?? 0.0, Icons.money, AppColors.success)),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: _summaryCard('Card', _summary['totalCard'] ?? 0.0, Icons.credit_card, AppColors.primary)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(child: _summaryCard('UPI', _summary['totalUpi'] ?? 0.0, Icons.phone_android, AppColors.secondary)),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(child: _summaryCard('Other', _summary['totalOther'] ?? 0.0, Icons.more_horiz, AppColors.textTertiary)),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: MetricCard(
                          title: 'Unpaid',
                          value: '${_summary['unpaidCount'] ?? 0}',
                          icon: Icons.pending_actions,
                          iconColor: AppColors.warning,
                          iconBackgroundColor: AppColors.warning.withValues(alpha: 0.1),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: MetricCard(
                          title: 'Invoices',
                          value: '${_summary['invoiceCount'] ?? 0}',
                          icon: Icons.receipt_long,
                          iconColor: AppColors.primary,
                          iconBackgroundColor: AppColors.primary.withValues(alpha: 0.1),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Invoice List
                  const SizedBox(height: AppSpacing.lg),
                  const SectionHeader(title: "Today's Invoices"),
                  const SizedBox(height: AppSpacing.sm),
                  if ((_summary['invoices'] as List<Invoice>?)?.isEmpty ?? true)
                    const EmptyStateCard(
                      icon: Icons.receipt_long,
                      title: 'No Data',
                      message: 'No invoices for this date.',
                    )
                  else
                    ...(_summary['invoices'] as List<Invoice>).map((inv) {
                      return FutureBuilder<String>(
                        future: _getPatientName(inv.patientId),
                        builder: (context, snap) {
                          return DashboardCard(
                            padding: EdgeInsets.zero,
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: inv.status == 'paid' ? AppColors.successBg : AppColors.warningBg,
                                child: Icon(
                                  inv.status == 'paid' ? Icons.check_circle : Icons.pending,
                                  color: inv.status == 'paid' ? AppColors.success : AppColors.warning,
                                ),
                              ),
                              title: Text(snap.data ?? '...', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text('₹${inv.totalAmount.toStringAsFixed(0)}'),
                              trailing: inv.status == 'paid' 
                                  ? StatusChip.success(inv.status.toUpperCase())
                                  : StatusChip.warning(inv.status.toUpperCase()),
                            ),
                          );
                        },
                      );
                    }),
                ],
              ),
            ),
    );
  }

  Widget _summaryCard(String label, double amount, IconData icon, Color color) {
    return Card(
      color: color.withValues(alpha: 0.1),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.mdBorder,
        side: BorderSide(color: color.withValues(alpha: 0.3)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: AppSpacing.xs),
            Text(
              '₹${amount.toStringAsFixed(0)}',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color),
            ),
            Text(label, style: TextStyle(color: color)),
          ],
        ),
      ),
    );
  }

  Future<String> _getPatientName(String patientId) async {
    final patients = await DatabaseHelper.instance.getAllPatients();
    final match = patients.where((p) => p.patientId == patientId);
    return match.isNotEmpty ? match.first.name : 'Unknown';
  }
}

