import 'package:clinic_domain/models/lab_order.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import 'package:flutter/material.dart';
import '../services/api_lab_service.dart';

class OrderTestsSheet extends StatefulWidget {
  const OrderTestsSheet({super.key, required this.patientId, required this.visitId, this.service});
  final String patientId, visitId; final ApiLabService? service;
  @override State<OrderTestsSheet> createState() => _OrderTestsSheetState();
}
class _OrderTestsSheetState extends State<OrderTestsSheet> {
  final selected = <String>{}; bool saving = false;
  @override Widget build(BuildContext context) => SafeArea(child: Padding(
    padding: const EdgeInsets.all(AppSpacing.md), child: SizedBox(height: 440, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Order tests', style: Theme.of(context).textTheme.titleLarge), const SizedBox(height: AppSpacing.sm),
      Expanded(child: AsyncStateView<List<LabTest>>(fetch: () => (widget.service ?? ApiLabService()).catalog(), errorMessage: 'Could not load the test catalog.', emptyBuilder: (_) => const EmptyStateCard(icon: Icons.science_outlined, title: 'No tests configured', message: 'Ask an administrator to add lab tests.'), builder: (_, tests) => ListView(children: tests.map((test) => CheckboxListTile(value: selected.contains(test.id), onChanged: (on) => setState(() => on == true ? selected.add(test.id) : selected.remove(test.id)), title: Text(test.name), subtitle: Text([test.specimen, test.referenceRange].whereType<String>().join(' · ')))).toList()))),
      const SizedBox(height: AppSpacing.sm), FilledButton.icon(onPressed: selected.isEmpty || saving ? null : () async { setState(() => saving = true); try { await (widget.service ?? ApiLabService()).createOrder(patientId: widget.patientId, visitId: widget.visitId, testIds: selected.toList()); if (context.mounted) Navigator.pop(context, true); } finally { if (mounted) setState(() => saving = false); } }, icon: const Icon(Icons.science), label: Text(saving ? 'Ordering…' : 'Order selected tests')),
    ])),
  ));
}
