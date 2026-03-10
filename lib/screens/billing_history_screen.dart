import 'package:flutter/material.dart';
import '../models/invoice.dart';
import '../models/payment.dart';
import '../services/database_helper.dart';
import '../services/receipt_pdf_service.dart';
import 'daily_summary_screen.dart';

class BillingHistoryScreen extends StatefulWidget {
  const BillingHistoryScreen({Key? key}) : super(key: key);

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
      List<Invoice> results;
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
      if (mounted) setState(() { _invoices = results; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<String> _getPatientName(int patientId) async {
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
                  return ChoiceChip(
                    label: Text(m.toUpperCase()),
                    selected: mode == m,
                    onSelected: (sel) {
                      if (sel) setDialogState(() => mode = m);
                    },
                  );
                }).toList(),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );

    if (result == true) {
      final amt = double.tryParse(amtController.text) ?? 0;
      if (amt <= 0) return;

      final now = DateTime.now();
      final dateStr = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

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
          color: Colors.teal,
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
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search invoices...',
                    prefixIcon: const Icon(Icons.search),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(30)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val.toLowerCase()),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.bar_chart, color: Colors.teal),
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

    return ListView.builder(
      itemCount: _invoices.length,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      itemBuilder: (context, index) {
        final inv = _invoices[index];
        return FutureBuilder<String>(
          future: _getPatientName(inv.patientId),
          builder: (context, snap) {
            final name = snap.data ?? '...';
            if (_searchQuery.isNotEmpty && !name.toLowerCase().contains(_searchQuery)) {
              return const SizedBox.shrink();
            }
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: inv.status == 'paid' ? Colors.green.shade100 : Colors.orange.shade100,
                  child: Icon(
                    inv.status == 'paid' ? Icons.check_circle : Icons.pending,
                    color: inv.status == 'paid' ? Colors.green : Colors.orange,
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
