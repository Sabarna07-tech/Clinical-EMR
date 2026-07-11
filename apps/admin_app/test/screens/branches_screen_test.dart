import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/clinic_ui_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:admin_app/screens/branches_screen.dart';
import 'package:admin_app/services/branches_service.dart';

/// Fake service returning deterministic in-memory data (no network).
class _FakeBranchesService extends BranchesService {
  _FakeBranchesService({this.branches = const []});

  final List<Branch> branches;
  Map<String, dynamic>? lastCreatePayload;

  @override
  Future<List<Branch>> list() async => branches;

  @override
  Future<void> create({required String name, required String orgId}) async {
    lastCreatePayload = {'name': name, 'org_id': orgId};
  }
}

class _EmptyBranchesService extends BranchesService {
  @override
  Future<List<Branch>> list() async => const [];
}

class _FailingBranchesService extends BranchesService {
  @override
  Future<List<Branch>> list() async => throw Exception('network down');
}

Widget _harness(Widget child) =>
    MaterialApp(theme: AppTheme.lightTheme, home: child);

void main() {
  testWidgets('renders branches from a fake service', (tester) async {
    final service = _FakeBranchesService(
      branches: [
        Branch(id: 'b1', orgId: 'o1', name: 'Salt Lake Branch'),
        Branch(id: 'b2', orgId: 'o1', name: 'Park Street Branch', isActive: false),
      ],
    );

    await tester.pumpWidget(_harness(BranchesScreen(service: service)));
    await tester.pumpAndSettle();

    expect(find.text('Salt Lake Branch'), findsOneWidget);
    expect(find.text('Park Street Branch'), findsOneWidget);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.byIcon(Icons.cancel), findsOneWidget);
  });

  testWidgets('shows the empty state when there are no branches', (
    tester,
  ) async {
    await tester.pumpWidget(_harness(BranchesScreen(service: _EmptyBranchesService())));
    await tester.pumpAndSettle();

    expect(find.text('No branches yet. Tap + to create one.'), findsOneWidget);
  });

  testWidgets('shows a friendly error and Retry on a failed fetch', (
    tester,
  ) async {
    await tester.pumpWidget(_harness(BranchesScreen(service: _FailingBranchesService())));
    await tester.pumpAndSettle();

    expect(
      find.text('Could not load branches. Please try again.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);
  });

  testWidgets('creating a branch calls the service and refreshes the list', (
    tester,
  ) async {
    final service = _FakeBranchesService();

    await tester.pumpWidget(_harness(BranchesScreen(service: service)));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    expect(find.text('Create Branch'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Branch Name'),
      'New Branch',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Create'));
    await tester.pumpAndSettle();

    expect(service.lastCreatePayload?['name'], 'New Branch');
    expect(find.text('Create Branch'), findsNothing);
  });
}
