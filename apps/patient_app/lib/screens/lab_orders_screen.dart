import 'package:clinic_domain/models/lab_order.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import 'package:flutter/material.dart';
import '../services/api_lab_service.dart';

class LabOrdersScreen extends StatelessWidget {
  const LabOrdersScreen({super.key, this.service});
  final ApiLabService? service;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lab results')),
    body: AsyncStateView<List<LabOrder>>(
      fetch: () => (service ?? ApiLabService()).listMyOrders(),
      errorMessage: 'Could not load lab orders. Please try again.',
      emptyBuilder: (_) => const Center(child: EmptyStateCard(icon: Icons.science_outlined, title: 'No lab orders', message: 'Your ordered tests and results will appear here.')),
      builder: (_, orders) => ListView.builder(padding: const EdgeInsets.all(AppSpacing.md), itemCount: orders.length, itemBuilder: (_, index) => _OrderCard(order: orders[index])),
    ),
  );
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order}); final LabOrder order;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: SectionCard(
      title: 'Status: ${order.status.replaceAll('_', ' ')}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ...order.items.map((item) { final flag = item.result?.flag ?? ''; return ListTile(contentPadding: EdgeInsets.zero, leading: Icon(flag == 'critical' ? Icons.warning_amber_rounded : Icons.science_outlined), title: Text(item.testName), subtitle: Text(item.result == null ? 'Result pending' : '${item.result!.value ?? 'Reported'} ${item.result!.unit ?? item.unit ?? ''}'), trailing: flag.isEmpty ? null : Text(flag.toUpperCase(), style: TextStyle(color: flag == 'normal' ? AppColors.success : AppColors.error, fontWeight: FontWeight.bold))); }),
      ]),
    ),
  );
}
