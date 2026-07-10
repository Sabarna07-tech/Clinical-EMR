import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import 'package:clinic_ui_widgets/widgets/common/app_card.dart';
import 'package:clinic_ui_widgets/widgets/common/shimmer_loading.dart';
import 'package:flutter/material.dart';
import 'package:flutter_stripe/flutter_stripe.dart' hide Card;

import '../services/api_billing_service.dart';

class PaymentsScreen extends StatefulWidget {
  const PaymentsScreen({super.key});

  @override
  State<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends State<PaymentsScreen> {
  final ApiBillingService _billingService = ApiBillingService();
  List<PatientInvoice> _invoices = const [];
  bool _isLoading = true;
  String? _payingInvoiceId;

  @override
  void initState() {
    super.initState();
    _loadInvoices();
  }

  Future<void> _loadInvoices() async {
    setState(() => _isLoading = true);
    final invoices = await _billingService.getMyInvoices();
    if (!mounted) return;
    setState(() {
      _invoices = invoices;
      _isLoading = false;
    });
  }

  Future<void> _payInvoice(PatientInvoice invoice) async {
    setState(() => _payingInvoiceId = invoice.id);
    try {
      final intent = await _billingService.createPayIntent(invoice.id);
      if (intent == null) {
        throw Exception('Could not start payment. Try again later.');
      }

      if (intent.publishableKey != null && intent.publishableKey!.isNotEmpty) {
        Stripe.publishableKey = intent.publishableKey!;
        await Stripe.instance.applySettings();
      }

      await Stripe.instance.initPaymentSheet(
        paymentSheetParameters: SetupPaymentSheetParameters(
          paymentIntentClientSecret: intent.clientSecret,
          merchantDisplayName: 'PulseDesk Clinic',
        ),
      );
      await Stripe.instance.presentPaymentSheet();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Payment successful! Updating invoice…')),
      );
      await _loadInvoices();
    } on StripeException catch (e) {
      if (!mounted) return;
      final message = e.error.localizedMessage ?? 'Payment cancelled.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) {
        setState(() => _payingInvoiceId = null);
      }
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'paid':
        return Colors.green;
      case 'partially_paid':
        return Colors.orange;
      case 'cancelled':
        return AppColors.textTertiary;
      default:
        return AppColors.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Payments & Invoices')),
      body: RefreshIndicator(
        onRefresh: _loadInvoices,
        child: _isLoading
            ? ListView(
                padding: const EdgeInsets.all(AppSpacing.md),
                children: List.generate(
                  4,
                  (_) => const Padding(
                    padding: EdgeInsets.only(bottom: AppSpacing.sm),
                    child: ShimmerLoading(height: 120),
                  ),
                ),
              )
            : _invoices.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 120),
                      Icon(
                        Icons.receipt_long,
                        size: 64,
                        color: AppColors.textTertiary,
                      ),
                      SizedBox(height: AppSpacing.md),
                      Center(
                        child: Text(
                          'No invoices available',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      SizedBox(height: AppSpacing.sm),
                      Center(
                        child: Text(
                          'Your past invoices and payment history will appear here.',
                        ),
                      ),
                    ],
                  )
                : ListView.builder(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(AppSpacing.md),
                    itemCount: _invoices.length,
                    itemBuilder: (context, index) {
                      final invoice = _invoices[index];
                      final isPaying = _payingInvoiceId == invoice.id;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: AppCard(
                          header: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Invoice • ${invoice.createdAt.split('T').first}',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                              Chip(
                                label: Text(
                                  invoice.status.replaceAll('_', ' '),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: _statusColor(invoice.status),
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                backgroundColor: _statusColor(
                                  invoice.status,
                                ).withValues(alpha: 0.12),
                              ),
                            ],
                          ),
                          footer: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Total ₹${invoice.totalAmount.toStringAsFixed(2)}'
                                  '${invoice.paidAmount > 0 ? ' • Paid ₹${invoice.paidAmount.toStringAsFixed(2)}' : ''}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (invoice.isPayable)
                                FilledButton.icon(
                                  onPressed: isPaying
                                      ? null
                                      : () => _payInvoice(invoice),
                                  icon: isPaying
                                      ? const SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.payment, size: 18),
                                  label: Text(
                                    'Pay ₹${invoice.outstanding.toStringAsFixed(2)}',
                                  ),
                                ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              ...invoice.lineItems.map(
                                (item) => Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '${item['description'] ?? 'Item'} × ${item['quantity'] ?? 1}',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                      ),
                                      Text(
                                        '₹${item['unit_price'] ?? 0}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Divider(),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
