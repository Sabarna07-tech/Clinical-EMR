import 'package:flutter/material.dart';
import '../models/invoice.dart';
import '../services/database_helper.dart';

class DailySummaryScreen extends StatefulWidget {
  const DailySummaryScreen({Key? key}) : super(key: key);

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
            colorScheme: const ColorScheme.light(primary: Colors.teal),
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
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.calendar_today, color: Colors.teal),
                      title: Text(
                        _formatDate(_selectedDate),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      trailing: ElevatedButton(
                        onPressed: _pickDate,
                        child: const Text('Change'),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Summary Cards
                  _summaryCard('Total Revenue', _summary['totalRevenue'] ?? 0.0, Icons.account_balance_wallet, Colors.teal),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _summaryCard('Cash', _summary['totalCash'] ?? 0.0, Icons.money, Colors.green)),
                      const SizedBox(width: 8),
                      Expanded(child: _summaryCard('Card', _summary['totalCard'] ?? 0.0, Icons.credit_card, Colors.blue)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _summaryCard('UPI', _summary['totalUpi'] ?? 0.0, Icons.phone_android, Colors.purple)),
                      const SizedBox(width: 8),
                      Expanded(child: _summaryCard('Other', _summary['totalOther'] ?? 0.0, Icons.more_horiz, Colors.grey)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Card(
                          color: Colors.orange.shade50,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                const Icon(Icons.pending_actions, color: Colors.orange, size: 28),
                                const SizedBox(height: 8),
                                Text(
                                  '${_summary['unpaidCount'] ?? 0}',
                                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.orange),
                                ),
                                const Text('Unpaid', style: TextStyle(color: Colors.orange)),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Card(
                          color: Colors.teal.shade50,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              children: [
                                const Icon(Icons.receipt_long, color: Colors.teal, size: 28),
                                const SizedBox(height: 8),
                                Text(
                                  '${_summary['invoiceCount'] ?? 0}',
                                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.teal),
                                ),
                                const Text('Invoices', style: TextStyle(color: Colors.teal)),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // Invoice List
                  const Text("Today's Invoices", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  if ((_summary['invoices'] as List<Invoice>?)?.isEmpty ?? true)
                    const Center(child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('No invoices for this date.'),
                    ))
                  else
                    ...(_summary['invoices'] as List<Invoice>).map((inv) {
                      return FutureBuilder<String>(
                        future: _getPatientName(inv.patientId),
                        builder: (context, snap) {
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: inv.status == 'paid' ? Colors.green.shade100 : Colors.orange.shade100,
                                child: Icon(
                                  inv.status == 'paid' ? Icons.check_circle : Icons.pending,
                                  color: inv.status == 'paid' ? Colors.green : Colors.orange,
                                ),
                              ),
                              title: Text(snap.data ?? '...', style: const TextStyle(fontWeight: FontWeight.bold)),
                              subtitle: Text('₹${inv.totalAmount.toStringAsFixed(0)}'),
                              trailing: Chip(
                                label: Text(
                                  inv.status.toUpperCase(),
                                  style: const TextStyle(color: Colors.white, fontSize: 11),
                                ),
                                backgroundColor: inv.status == 'paid' ? Colors.green : Colors.orange,
                              ),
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
      color: color.withOpacity(0.1),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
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

  Future<String> _getPatientName(int patientId) async {
    final patients = await DatabaseHelper.instance.getAllPatients();
    final match = patients.where((p) => p.patientId == patientId);
    return match.isNotEmpty ? match.first.name : 'Unknown';
  }
}
