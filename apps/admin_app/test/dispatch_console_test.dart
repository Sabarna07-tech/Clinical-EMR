import 'package:clinic_domain/clinic_domain.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:admin_app/screens/dispatch_console_screen.dart';
import 'package:admin_app/screens/fleet_management_screen.dart';
import 'package:admin_app/services/dispatch_service.dart';
import 'package:admin_app/services/fleet_service.dart';

/// Fake service returning deterministic in-memory data (no network / storage).
class _FakeDispatchService extends DispatchService {
  _FakeDispatchService({this.requests = const [], this.fleet = const []});

  final List<AmbulanceRequest> requests;
  final List<Ambulance> fleet;

  @override
  Future<List<AmbulanceRequest>> listRequests() async => requests;

  @override
  Future<List<Ambulance>> listFleet() async => fleet;
}

class _FakeFleetService extends FleetService {
  _FakeFleetService({this.fleet = const []});

  final List<Ambulance> fleet;

  @override
  Future<List<Ambulance>> list() async => fleet;
}

void main() {
  testWidgets('DispatchConsoleScreen lists active requests and fleet count',
      (tester) async {
    final service = _FakeDispatchService(
      requests: [
        AmbulanceRequest.fromMap({
          'id': 'r1',
          'status': 'requested',
          'vehicle_type': 'BLS',
          'request_type': 'emergency',
          'priority': 'high',
          'pickup_address': 'AB Block, Salt Lake',
          'contact_phone': '9800000000',
          'chief_complaint': 'Chest pain',
        }),
      ],
      fleet: [
        Ambulance.fromMap({
          'id': 'a1',
          'registration_number': 'WB01AB1234',
          'vehicle_type': 'BLS',
          'status': 'available',
        }),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: DispatchConsoleScreen(service: service)),
    );
    await tester.pump(); // resolve _loadAll futures
    await tester.pump();

    expect(find.text('Dispatch Console'), findsOneWidget);
    expect(find.text('Fleet: 1 total · 1 available'), findsOneWidget);
    expect(find.text('Pickup: AB Block, Salt Lake'), findsOneWidget);
    // A 'requested' request offers an Assign action.
    expect(find.widgetWithText(ElevatedButton, 'Assign'), findsOneWidget);
  });

  testWidgets('FleetManagementScreen lists registered ambulances',
      (tester) async {
    final service = _FakeFleetService(fleet: [
      Ambulance.fromMap({
        'id': 'a1',
        'registration_number': 'WB01AB1234',
        'vehicle_type': 'ALS',
        'status': 'available',
        'driver_name': 'Ravi',
        'base_fare': 1500,
        'per_km_rate': 30,
      }),
    ]);

    await tester.pumpWidget(
      MaterialApp(home: FleetManagementScreen(service: service)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Fleet Management'), findsOneWidget);
    expect(find.text('WB01AB1234 · ALS'), findsOneWidget);
  });
}
