import 'package:clinic_domain/clinic_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:clinic_emr/services/api_queue_service.dart';
import 'package:clinic_emr/widgets/queue_call_next_card.dart';

/// Fake service returning deterministic in-memory data (no network / storage).
class _FakeQueueService extends ApiQueueService {
  _FakeQueueService({QueueNowServing? nowServing}) : _nowServing = nowServing;

  final QueueNowServing? _nowServing;
  final List<String> calledTokenIds = [];
  final List<Map<String, String>> statusUpdates = [];

  @override
  Future<QueueNowServing> nowServing() async =>
      _nowServing ?? const QueueNowServing(serviceDate: '2026-07-11');

  @override
  Future<QueueToken> callNext(String tokenId) async {
    calledTokenIds.add(tokenId);
    return QueueToken(serviceDate: '2026-07-11', tokenNumber: 1, status: 'called', id: tokenId);
  }

  @override
  Future<QueueToken> updateStatus(String tokenId, String status, {String? visitId}) async {
    statusUpdates.add({'tokenId': tokenId, 'status': status});
    return QueueToken(serviceDate: '2026-07-11', tokenNumber: 1, status: status, id: tokenId);
  }
}

void main() {
  testWidgets('QueueCallNextCard shows "no one called" with a next-up count',
      (tester) async {
    final service = _FakeQueueService(
      nowServing: const QueueNowServing(
        serviceDate: '2026-07-11',
        nextUp: [
          QueueToken(id: 't1', serviceDate: '2026-07-11', tokenNumber: 5, status: 'waiting'),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: QueueCallNextCard(service: service))),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('No one is currently being called.'), findsOneWidget);
    expect(find.text('1 waiting'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Call next'), findsOneWidget);
  });

  testWidgets('QueueCallNextCard calls the next waiting token', (tester) async {
    final service = _FakeQueueService(
      nowServing: const QueueNowServing(
        serviceDate: '2026-07-11',
        nextUp: [
          QueueToken(id: 't1', serviceDate: '2026-07-11', tokenNumber: 5, status: 'waiting'),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: QueueCallNextCard(service: service))),
    );
    await tester.pump();
    await tester.pump();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Call next'));
    await tester.pump();
    await tester.pump();

    expect(service.calledTokenIds, ['t1']);
  });

  testWidgets('QueueCallNextCard shows the current patient and advances status',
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
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: QueueCallNextCard(service: service))),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Token #3'), findsOneWidget);
    expect(find.text('Asha Rao'), findsOneWidget);
    expect(find.widgetWithText(ElevatedButton, 'Start consult'), findsOneWidget);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Start consult'));
    await tester.pump();
    await tester.pump();

    expect(service.statusUpdates, [
      {'tokenId': 't1', 'status': 'in_service'},
    ]);
  });
}
