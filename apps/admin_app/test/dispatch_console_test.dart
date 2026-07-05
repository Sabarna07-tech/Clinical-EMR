import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:admin_app/core/api_client.dart';
import 'package:admin_app/screens/dispatch_console_screen.dart';
import 'package:admin_app/screens/fleet_management_screen.dart';

/// Fake client returning deterministic in-memory data (no network / storage).
class _FakeAdminApiClient extends AdminApiClient {
  _FakeAdminApiClient({this.requests = const [], this.fleet = const []});

  final List<Map<String, dynamic>> requests;
  final List<Map<String, dynamic>> fleet;

  @override
  Future<dynamic> get(String endpoint) async {
    if (endpoint == '/ambulance-requests') {
      return {'items': requests, 'total': requests.length, 'page': 1, 'size': 20};
    }
    if (endpoint == '/ambulances') {
      return {'items': fleet, 'total': fleet.length, 'page': 1, 'size': 20};
    }
    return {'items': <dynamic>[], 'total': 0, 'page': 1, 'size': 20};
  }
}

void main() {
  testWidgets('DispatchConsoleScreen lists active requests and fleet count',
      (tester) async {
    final client = _FakeAdminApiClient(
      requests: [
        {
          'id': 'r1',
          'status': 'requested',
          'vehicle_type': 'BLS',
          'request_type': 'emergency',
          'priority': 'high',
          'pickup_address': 'AB Block, Salt Lake',
          'contact_phone': '9800000000',
          'chief_complaint': 'Chest pain',
        },
      ],
      fleet: [
        {
          'id': 'a1',
          'registration_number': 'WB01AB1234',
          'vehicle_type': 'BLS',
          'status': 'available',
        },
      ],
    );

    await tester.pumpWidget(
      MaterialApp(home: DispatchConsoleScreen(apiClient: client)),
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
    final client = _FakeAdminApiClient(fleet: [
      {
        'id': 'a1',
        'registration_number': 'WB01AB1234',
        'vehicle_type': 'ALS',
        'status': 'available',
        'driver_name': 'Ravi',
        'base_fare': 1500,
        'per_km_rate': 30,
      },
    ]);

    await tester.pumpWidget(
      MaterialApp(home: FleetManagementScreen(apiClient: client)),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Fleet Management'), findsOneWidget);
    expect(find.text('WB01AB1234 · ALS'), findsOneWidget);
  });
}
