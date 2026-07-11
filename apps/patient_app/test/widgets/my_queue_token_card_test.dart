import 'package:clinic_domain/clinic_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:patient_app/services/api_queue_service.dart';
import 'package:patient_app/widgets/my_queue_token_card.dart';

/// Fake service returning a deterministic token (no network).
class _FakeQueueService extends ApiQueueService {
  _FakeQueueService({this.token});

  QueueToken? token;

  @override
  Future<QueueToken?> myToken() async => token;
}

void main() {
  testWidgets('MyQueueTokenCard renders nothing when there is no token today',
      (tester) async {
    final service = _FakeQueueService(token: null);

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: MyQueueTokenCard(service: service))),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Your token'), findsNothing);
  });

  testWidgets('MyQueueTokenCard shows token number, position and wait',
      (tester) async {
    final service = _FakeQueueService(
      token: const QueueToken(
        id: 't1',
        serviceDate: '2026-07-11',
        tokenNumber: 7,
        status: 'waiting',
        position: 2,
        estimatedWaitMinutes: 20,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: MyQueueTokenCard(service: service))),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Your token'), findsOneWidget);
    expect(find.text('#7'), findsOneWidget);
    expect(find.text('2 people ahead of you'), findsOneWidget);
    expect(find.text('~20 min wait'), findsOneWidget);
  });

  testWidgets("MyQueueTokenCard says you're next at position 0",
      (tester) async {
    final service = _FakeQueueService(
      token: const QueueToken(
        id: 't1',
        serviceDate: '2026-07-11',
        tokenNumber: 7,
        status: 'called',
        position: 0,
        estimatedWaitMinutes: 0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: MyQueueTokenCard(service: service))),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text("You're next"), findsOneWidget);
  });

  testWidgets('MyQueueTokenCard hides once the token is completed',
      (tester) async {
    final service = _FakeQueueService(
      token: const QueueToken(
        id: 't1',
        serviceDate: '2026-07-11',
        tokenNumber: 7,
        status: 'completed',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: MyQueueTokenCard(service: service))),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Your token'), findsNothing);
  });
}
