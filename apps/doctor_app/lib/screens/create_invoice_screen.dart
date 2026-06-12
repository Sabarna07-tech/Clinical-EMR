import 'package:flutter/material.dart';
import 'package:clinic_domain/models/invoice.dart';
import 'package:clinic_domain/models/invoice_item.dart';
import 'package:clinic_domain/models/payment.dart';
import 'package:clinic_local_cache/database_helper.dart';
import '../services/settings_service.dart';
import '../services/receipt_pdf_service.dart';
import '../services/api_billing_repository.dart';
import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/buttons.dart';
import 'package:clinic_ui_widgets/widgets/common/cards.dart';
import 'package:clinic_ui_widgets/widgets/common/chips.dart';
import 'package:clinic_ui_widgets/widgets/common/typography.dart';

class CreateInvoiceScreen extends StatefulWidget {
  final String patientId;
  final String patientName;
  final String? visitId;

  const CreateInvoiceScreen({
    super.key,
    required this.patientId,
    required this.patientName,
    this.visitId,
  });

  @override
  State<CreateInvoiceScreen> createState() => _CreateInvoiceScreenState();
}

class _ItemEntry {
  final TextEditingController descController;
  final TextEditingController amountController;
  String itemType;

  _ItemEntry({
    String desc = '',
    String amount = '',
    this.itemType = 'consultation',
  }) : descController = TextEditingController(text: desc),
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
      _items.add(
        _ItemEntry(
          desc: 'Consultation Fee',
          amount: fee.toStringAsFixed(0),
          itemType: 'consultation',
        ),
      );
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

    final isOffline = await SettingsService.isOfflineMode();

    if (!isOffline) {
      try {
        final billingRepo = ApiBillingRepository();
        final invoicePayload = {
          'patient_id': widget.patientId,
          if (widget.visitId != null) 'visit_id': widget.visitId,
          'discount_amount': _discount,
          if (_discountReasonController.text.isNotEmpty) 'discount_reason': _discountReasonController.text,
          'items': _items.map((item) => {
            'item_type': item.itemType,
            'description': item.descController.text,
            'amount': double.tryParse(item.amountController.text) ?? 0.0,
            'quantity': 1,
          }).toList(),
        };

        final invoiceResp = await billingRepo.createInvoice(invoicePayload);
        final backendInvoiceId = invoiceResp['id'];

        if (_markAsPaid && _grandTotal > 0 && backendInvoiceId != null) {
          await billingRepo.recordPayment(backendInvoiceId, {
            'amount': _grandTotal,
            'payment_mode': _paymentMode,
          });
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('API Error: $e')),
          );
        }
        return;
      }
    }

    final now = DateTime.now();
    final dateStr =
        "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}";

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
        await DatabaseHelper.instance.insertInvoiceItem(
          InvoiceItem(
            invoiceId: invoiceId.toString(),
            description: item.descController.text,
            itemType: item.itemType,
            amount: amt,
          ),
        );
      }
    }

    // Insert payment if marked as paid
    if (_markAsPaid && _grandTotal > 0) {
      await DatabaseHelper.instance.insertPayment(
        Payment(
          invoiceId: invoiceId.toString(),
          amount: _grandTotal,
          paymentMode: _paymentMode,
          paymentDate: dateStr,
        ),
      );
    }

    if (mounted) {
      // Ask to print receipt
      final shouldPrint = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Invoice Saved'),
          content: const Text('Generate receipt PDF?'),
          actions: [
            GhostButton(onPressed: () => Navigator.pop(ctx, false), text: 'No'),
            PrimaryButton(
              onPressed: () => Navigator.pop(ctx, true),
              text: 'Yes',
              isFullWidth: false,
            ),
          ],
        ),
      );

      if (shouldPrint == true) {
        final savedInvoice = await DatabaseHelper.instance.getInvoice(
          invoiceId.toString(),
        );
        final savedItems = await DatabaseHelper.instance.getItemsForInvoice(
          invoiceId.toString(),
        );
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
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Line Items
            const SectionHeader(title: 'Line Items'),
            const SizedBox(height: AppSpacing.sm),
            ..._items.asMap().entries.map((entry) {
              final i = entry.key;
              final item = entry.value;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: DashboardCard(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: DropdownButtonFormField<String>(
                              initialValue: item.itemType,
                              decoration: const InputDecoration(
                                labelText: 'Type',
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'consultation',
                                  child: Text('Consultation'),
                                ),
                                DropdownMenuItem(
                                  value: 'procedure',
                                  child: Text('Procedure'),
                                ),
                                DropdownMenuItem(
                                  value: 'test',
                                  child: Text('Test'),
                                ),
                                DropdownMenuItem(
                                  value: 'other',
                                  child: Text('Other'),
                                ),
                              ],
                              onChanged: (val) =>
                                  setState(() => item.itemType = val!),
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (i > 0)
                            IconButton(
                              icon: const Icon(
                                Icons.remove_circle,
                                color: AppColors.error,
                              ),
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
            SecondaryButton(
              onPressed: _addItem,
              icon: Icons.add,
              text: 'Add Item',
              isFullWidth: false,
            ),
            const Divider(height: AppSpacing.xl),

            // Discount
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _discountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Discount (₹)',
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _discountReasonController,
                    decoration: const InputDecoration(
                      labelText: 'Discount Reason (optional)',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),

            // Totals
            DashboardCard(
              color: AppColors.primary.withValues(alpha: 0.05),
              child: Column(
                children: [
                  _totalRow('Subtotal', _subtotal),
                  if (_discount > 0) _totalRow('Discount', -_discount),
                  const Divider(height: AppSpacing.lg),
                  _totalRow('Total', _grandTotal, bold: true, size: 20),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),

            // Payment Mode
            // Payment Mode
            const SectionHeader(title: 'Payment Mode'),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              children: ['cash', 'card', 'upi', 'other'].map((mode) {
                return PillFilterChip(
                  label: mode.toUpperCase(),
                  isSelected: _paymentMode == mode,
                  onSelected: (sel) {
                    if (sel) setState(() => _paymentMode = mode);
                  },
                );
              }).toList(),
            ),
            const SizedBox(height: AppSpacing.md),

            SwitchListTile(
              title: const Text('Mark as Paid'),
              value: _markAsPaid,
              onChanged: (val) => setState(() => _markAsPaid = val),
              activeTrackColor: AppColors.secondary,
            ),
            const SizedBox(height: AppSpacing.lg),

            // Save Buttons
            PrimaryButton(
              onPressed: _saveInvoice,
              icon: Icons.save,
              text: _markAsPaid ? 'Save & Generate Receipt' : 'Save as Unpaid',
              isFullWidth: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _totalRow(
    String label,
    double amount, {
    bool bold = false,
    double size = 16,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: size,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
          Text(
            '₹${amount.toStringAsFixed(2)}',
            style: TextStyle(
              fontSize: size,
              fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
