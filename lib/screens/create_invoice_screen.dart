import 'package:flutter/material.dart';
import '../models/invoice.dart';
import '../models/invoice_item.dart';
import '../models/payment.dart';
import '../services/database_helper.dart';
import '../services/settings_service.dart';
import '../services/receipt_pdf_service.dart';

class CreateInvoiceScreen extends StatefulWidget {
  final int patientId;
  final String patientName;
  final int? visitId;

  const CreateInvoiceScreen({
    Key? key,
    required this.patientId,
    required this.patientName,
    this.visitId,
  }) : super(key: key);

  @override
  State<CreateInvoiceScreen> createState() => _CreateInvoiceScreenState();
}

class _ItemEntry {
  final TextEditingController descController;
  final TextEditingController amountController;
  String itemType;

  _ItemEntry({String desc = '', String amount = '', this.itemType = 'consultation'})
      : descController = TextEditingController(text: desc),
        amountController = TextEditingController(text: amount);

  void dispose() {
    descController.dispose();
    amountController.dispose();
  }
}

class _CreateInvoiceScreenState extends State<CreateInvoiceScreen> {
  final List<_ItemEntry> _items = [];
  final _discountController = TextEditingController(text: '0');
  final _discountReasonController = TextEditingController();
  String _paymentMode = 'cash';
  bool _markAsPaid = true;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDefaults();
  }

  Future<void> _loadDefaults() async {
    final fee = await SettingsService.getDefaultConsultationFee();
    setState(() {
      _items.add(_ItemEntry(
        desc: 'Consultation Fee',
        amount: fee.toStringAsFixed(0),
        itemType: 'consultation',
      ));
      _isLoading = false;
    });
  }

  @override
  void dispose() {
    for (var item in _items) {
      item.dispose();
    }
    _discountController.dispose();
    _discountReasonController.dispose();
    super.dispose();
  }

  double get _subtotal {
    double total = 0;
    for (var item in _items) {
      total += double.tryParse(item.amountController.text) ?? 0;
    }
    return total;
  }

  double get _discount => double.tryParse(_discountController.text) ?? 0;
  double get _grandTotal => (_subtotal - _discount).clamp(0, double.infinity);

  void _addItem() {
    setState(() {
      _items.add(_ItemEntry(itemType: 'procedure'));
    });
  }

  void _removeItem(int index) {
    setState(() {
      _items[index].dispose();
      _items.removeAt(index);
    });
  }

  Future<void> _saveInvoice() async {
    if (_items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one line item')),
      );
      return;
    }

    final now = DateTime.now();
    final dateStr = "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

    final invoice = Invoice(
      patientId: widget.patientId,
      visitId: widget.visitId,
      invoiceDate: dateStr,
      subtotal: _subtotal,
      discountAmount: _discount,
      discountReason: _discountReasonController.text.isNotEmpty
          ? _discountReasonController.text
          : null,
      totalAmount: _grandTotal,
      status: _markAsPaid ? 'paid' : 'unpaid',
    );

    final invoiceId = await DatabaseHelper.instance.insertInvoice(invoice);

    // Insert line items
    for (var item in _items) {
      final amt = double.tryParse(item.amountController.text) ?? 0;
      if (item.descController.text.isNotEmpty && amt > 0) {
        await DatabaseHelper.instance.insertInvoiceItem(InvoiceItem(
          invoiceId: invoiceId,
          description: item.descController.text,
          itemType: item.itemType,
          amount: amt,
        ));
      }
    }

    // Insert payment if marked as paid
    if (_markAsPaid && _grandTotal > 0) {
      await DatabaseHelper.instance.insertPayment(Payment(
        invoiceId: invoiceId,
        amount: _grandTotal,
        paymentMode: _paymentMode,
        paymentDate: dateStr,
      ));
    }

    if (mounted) {
      // Ask to print receipt
      final shouldPrint = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Invoice Saved'),
          content: const Text('Generate receipt PDF?'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
            ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Yes')),
          ],
        ),
      );

      if (shouldPrint == true) {
        final savedInvoice = await DatabaseHelper.instance.getInvoice(invoiceId);
        final savedItems = await DatabaseHelper.instance.getItemsForInvoice(invoiceId);
        if (savedInvoice != null) {
          await ReceiptPdfService.printReceipt(
            invoice: savedInvoice,
            items: savedItems,
            patientName: widget.patientName,
            paymentMode: _paymentMode,
          );
        }
      }

      if (mounted) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: Text('Invoice — ${widget.patientName}')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Line Items
            const Text('Line Items', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ..._items.asMap().entries.map((entry) {
              final i = entry.key;
              final item = entry.value;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              value: item.itemType,
                              decoration: const InputDecoration(
                                labelText: 'Type',
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                              ),
                              items: const [
                                DropdownMenuItem(value: 'consultation', child: Text('Consultation')),
                                DropdownMenuItem(value: 'procedure', child: Text('Procedure')),
                                DropdownMenuItem(value: 'test', child: Text('Test')),
                                DropdownMenuItem(value: 'other', child: Text('Other')),
                              ],
                              onChanged: (val) => setState(() => item.itemType = val!),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (i > 0)
                            IconButton(
                              icon: const Icon(Icons.remove_circle, color: Colors.red),
                              onPressed: () => _removeItem(i),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: TextField(
                              controller: item.descController,
                              decoration: const InputDecoration(
                                labelText: 'Description',
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 1,
                            child: TextField(
                              controller: item.amountController,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: '₹',
                                isDense: true,
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            TextButton.icon(
              onPressed: _addItem,
              icon: const Icon(Icons.add),
              label: const Text('Add Item'),
            ),
            const Divider(height: 32),

            // Discount
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _discountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Discount (₹)'),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _discountReasonController,
                    decoration: const InputDecoration(labelText: 'Discount Reason (optional)'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Totals
            Card(
              color: Colors.teal.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _totalRow('Subtotal', _subtotal),
                    if (_discount > 0) _totalRow('Discount', -_discount),
                    const Divider(),
                    _totalRow('Total', _grandTotal, bold: true, size: 20),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Payment Mode
            const Text('Payment Mode', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: ['cash', 'card', 'upi', 'other'].map((mode) {
                return ChoiceChip(
                  label: Text(mode.toUpperCase()),
                  selected: _paymentMode == mode,
                  onSelected: (sel) {
                    if (sel) setState(() => _paymentMode = mode);
                  },
                  selectedColor: Colors.teal.shade200,
                );
              }).toList(),
            ),
            const SizedBox(height: 12),

            SwitchListTile(
              title: const Text('Mark as Paid'),
              value: _markAsPaid,
              onChanged: (val) => setState(() => _markAsPaid = val),
              activeColor: Colors.teal,
            ),
            const SizedBox(height: 16),

            // Save Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _saveInvoice,
                    icon: const Icon(Icons.save),
                    label: Text(_markAsPaid ? 'Save & Generate Receipt' : 'Save as Unpaid'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(String label, double amount, {bool bold = false, double size = 16}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal)),
          Text(
            '₹${amount.toStringAsFixed(2)}',
            style: TextStyle(fontSize: size, fontWeight: bold ? FontWeight.bold : FontWeight.normal),
          ),
        ],
      ),
    );
  }
}
