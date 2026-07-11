import 'package:clinic_domain/clinic_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:admin_app/screens/queue_display_screen.dart';
import 'package:admin_app/services/queue_service.dart';

/// Fake service returning deterministic in-memory data (no network).
class _FakeQueueService extends QueueService {
  _FakeQueueService({QueueNowServing? nowServing}) : _nowServing = nowServing;

  final QueueNowServing? _nowServing;
  final List<String> calledTokenIds = [];
  final List<Map<String, Object?>> issued = [];

  @override
  Future<QueueNowServing> nowServing({String? doctorId}) async =>
      _nowServing ?? const QueueNowServing(serviceDate: '2026-07-11');

  @override
  Future<QueueToken> callNext(String tokenId) async {
    calledTokenIds.add(tokenId);
    return QueueToken(serviceDate: '2026-07-11', tokenNumber: 1, status: 'called', id: tokenId);
  }

  @override
  Future<QueueToken> issueToken({
    String? doctorId,
    String? patientId,
    String? patientName,
    String? appointmentId,
    String priority = 'normal',
    String? notes,
  }) async {
    issued.add({'patientName': patientName, 'priority': priority});
    return QueueToken(serviceDate: '2026-07-11', tokenNumber: 1, status: 'waiting', id: 'new-tok');
  }
}

void main() {
  testWidgets('QueueDisplayScreen shows current token and next-up list',
      (tester) async {
    final service = _FakeQueueService(
      nowServing: const QueueNowServing(
        serviceDate: '2026-07-11',
        current: QueueToken(
          id: 't1',
          serviceDate: '2026-07-11',
          tokenNumber: 3,
          status: 'called',
          patientName: 'Asha Rao',
        ),
        nextUp: [
          QueueToken(
            id: 't2',
            serviceDate: '2026-07-11',
            tokenNumber: 4,
            status: 'waiting',
            patientName: 'Bimal Sen',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: QueueDisplayScreen(service: service)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Queue Display'), findsOneWidget);
    expect(find.text('Token #3'), findsOneWidget);
    expect(find.text('Asha Rao'), findsOneWidget);
    expect(find.textContaining('Token #4'), findsOneWidget);
    expect(find.textContaining('Bimal Sen'), findsOneWidget);
  });

  testWidgets('QueueDisplayScreen calls the next waiting token', (tester) async {
    final service = _FakeQueueService(
      nowServing: const QueueNowServing(
        serviceDate: '2026-07-11',
        nextUp: [
          QueueToken(
            id: 't2',
            serviceDate: '2026-07-11',
            tokenNumber: 4,
            status: 'waiting',
            patientName: 'Bimal Sen',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: QueueDisplayScreen(service: service)),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.widgetWithText(TextButton, 'Call'));
    await tester.pump();
    await tester.pump();

    expect(service.calledTokenIds, ['t2']);
  });

  testWidgets('QueueDisplayScreen issues a walk-in token via the FAB',
      (tester) async {
    final service = _FakeQueueService();

    await tester.pumpWidget(
      MaterialApp(home: QueueDisplayScreen(service: service)),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'Patient name'),
      'Walk-in Wanda',
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Issue'));
    await tester.pumpAndSettle();

    expect(service.issued, [
      {'patientName': 'Walk-in Wanda', 'priority': 'normal'},
    ]);
  });
}
