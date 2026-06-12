import 'package:flutter/material.dart';
import 'package:clinic_domain/models/invoice.dart';
import 'package:clinic_domain/models/payment.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/settings_service.dart';
import '../services/api_billing_repository.dart';
import '../services/receipt_pdf_service.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';
import 'package:clinic_ui_widgets/widgets/common/inputs.dart';
import 'daily_summary_screen.dart';

class BillingHistoryScreen extends StatefulWidget {
  const BillingHistoryScreen({super.key});

  @override
  State<BillingHistoryScreen> createState() => _BillingHistoryScreenState();
}

class _BillingHistoryScreenState extends State<BillingHistoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Invoice> _invoices = [];
  bool _isLoading = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) _loadInvoices();
    });
    _loadInvoices();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInvoices() async {
    setState(() => _isLoading = true);
    try {
      final isOffline = await SettingsService.isOfflineMode();
      List<Invoice> results = [];

      if (!isOffline) {
        final repo = ApiBillingRepository();
        final List<dynamic> backendData = await repo.listInvoices();
        results = backendData.map((e) => Invoice.fromMap(e)).toList();
        
        // Filter by tab
        if (_tabController.index == 0) {
          results = results.where((i) => i.status == 'unpaid').toList();
        } else if (_tabController.index == 1) {
          results = results.where((i) => i.status == 'paid').toList();
        }
      } else {
        switch (_tabController.index) {
          case 0:
            results = await DatabaseHelper.instance.getInvoicesByStatus('unpaid');
            break;
          case 1:
            results = await DatabaseHelper.instance.getInvoicesByStatus('paid');
            break;
          default:
            results = await DatabaseHelper.instance.getAllInvoices();
        }
      }
      if (mounted) setState(() { _invoices = results; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<String> _getPatientName(String patientId) async {
    final patients = await DatabaseHelper.instance.getAllPatients();
    final match = patients.where((p) => p.patientId == patientId);
    return match.isNotEmpty ? match.first.name : 'Unknown';
  }

  Future<void> _recordPayment(Invoice inv) async {
    final amtController = TextEditingController(text: inv.totalAmount.toStringAsFixed(0));
    String mode = 'cash';

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Record Payment'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amtController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹)'),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: ['cash', 'card', 'upi', 'other'].map((m) {
                  return PillFilterChip(
                    label: m.toUpperCase(),
                    isSelected: mode == m,
                    onSelected: (sel) {
                      if (sel) setDialogState(() => mode = m);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            GhostButton(onPressed: () => Navigator.pop(ctx, false), text: 'Cancel'),
            PrimaryButton(onPressed: () => Navigator.pop(ctx, true), text: 'Save', isFullWidth: false),
          ],
        ),
      ),
    );

    if (result == true) {
      final amt = double.tryParse(amtController.text) ?? 0;
      if (amt <= 0) return;

      final now = DateTime.now();
      final dateStr = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

      final isOffline = await SettingsService.isOfflineMode();
      if (!isOffline) {
        try {
          final repo = ApiBillingRepository();
          await repo.recordPayment(inv.id!, {
            'amount': amt,
            'payment_mode': mode,
          });
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to record payment on server: $e')),
            );
          }
        }
      }

      await DatabaseHelper.instance.insertPayment(
        Payment(
          invoiceId: inv.id!,
          amount: amt,
          paymentMode: mode,
          paymentDate: dateStr,
        ),
      );

      // Update invoice status
      inv.status = 'paid';
      await DatabaseHelper.instance.updateInvoice(inv);
      _loadInvoices();
    }
    amtController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Material(
          color: AppColors.primary,
          child: TabBar(
            controller: _tabController,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: const [
              Tab(text: 'Unpaid'),
              Tab(text: 'Paid'),
              Tab(text: 'All'),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: SearchBarInput(
                  controller: _searchController,
                  hintText: 'Search invoices...',
                  onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              IconButton(
                icon: const Icon(Icons.bar_chart, color: AppColors.primary),
                tooltip: 'Daily Summary',
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const DailySummaryScreen()),
                  );
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: List.generate(3, (_) => _buildInvoiceList()),
          ),
        ),
      ],
    );
  }

  Widget _buildInvoiceList() {
    if (_isLoading) return const Center(child: CircularProgressIndicator());
    if (_invoices.isEmpty) {
      return const Center(child: Text('No invoices found.', style: TextStyle(fontSize: 16)));
    }

    return ListView.separated(
      itemCount: _invoices.length,
      padding: const EdgeInsets.all(AppSpacing.md),
      separatorBuilder: (context, index) => const SizedBox(height: AppSpacing.sm),
      itemBuilder: (context, index) {
        final inv = _invoices[index];
        return FutureBuilder<String>(
          future: _getPatientName(inv.patientId),
          builder: (context, snap) {
            final name = snap.data ?? '...';
            if (_searchQuery.isNotEmpty && !name.toLowerCase().contains(_searchQuery)) {
              return const SizedBox.shrink();
            }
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
                title: Text(name, style: const TextStyle(fontWeight: FontWeight.bold)),
                subtitle: Text('${inv.invoiceDate}  •  ₹${inv.totalAmount.toStringAsFixed(0)}'),
                trailing: PopupMenuButton<String>(
                  onSelected: (action) async {
                    if (action == 'pay') {
                      _recordPayment(inv);
                    } else if (action == 'receipt') {
                      final items = await DatabaseHelper.instance.getItemsForInvoice(inv.id!);
                      final payments = await DatabaseHelper.instance.getPaymentsForInvoice(inv.id!);
                      await ReceiptPdfService.printReceipt(
                        invoice: inv,
                        items: items,
                        patientName: name,
                        paymentMode: payments.isNotEmpty ? payments.first.paymentMode : 'N/A',
                      );
                    }
                  },
                  itemBuilder: (ctx) => [
                    if (inv.status != 'paid')
                      const PopupMenuItem(value: 'pay', child: Text('Record Payment')),
                    const PopupMenuItem(value: 'receipt', child: Text('Print Receipt')),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

