import 'package:clinic_domain/clinic_domain.dart';
import 'package:clinic_ui_widgets/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:patient_app/providers/ambulance_provider.dart';
import 'package:patient_app/screens/ambulance_tracking_screen.dart';
import 'package:patient_app/screens/request_ambulance_screen.dart';
import 'package:patient_app/services/api_ambulance_service.dart';

/// Deterministic fake that overrides the network methods.
class _FakeAmbulanceService extends ApiAmbulanceService {
  AmbulanceRequest? request;

  @override
  Future<List<AmbulanceVehicleType>> getTypes() async => [
        AmbulanceVehicleType(
          type: 'BLS',
          label: 'Basic Life Support',
          baseFare: 500,
          perKmRate: 15,
          availableCount: 2,
        ),
        AmbulanceVehicleType(
          type: 'ALS',
          label: 'Advanced Life Support',
          baseFare: 1500,
          perKmRate: 30,
          availableCount: 1,
        ),
      ];

  @override
  Future<AmbulanceFareEstimate?> estimateFare({
    required String vehicleType,
    double? distanceKm,
    double? pickupLat,
    double? pickupLng,
    double? destinationLat,
    double? destinationLng,
  }) async {
    final base = vehicleType == 'ALS' ? 1500.0 : 500.0;
    final rate = vehicleType == 'ALS' ? 30.0 : 15.0;
    return AmbulanceFareEstimate(
      vehicleType: vehicleType,
      baseFare: base,
      perKmRate: rate,
      distanceKm: 10,
      estimatedFare: base + rate * 10,
    );
  }

  @override
  Future<AmbulanceRequest?> createRequest({
    required String vehicleType,
    required String requestType,
    required String pickupAddress,
    required String contactPhone,
    double? pickupLat,
    double? pickupLng,
    String? destinationAddress,
    double? destinationLat,
    double? destinationLng,
    String? chiefComplaint,
    String? scheduledAt,
    String priority = 'normal',
  }) async {
    request = AmbulanceRequest(
      id: 'req-new-1',
      pickupAddress: pickupAddress,
      contactPhone: contactPhone,
      vehicleType: vehicleType,
      requestType: requestType,
      status: 'requested',
    );
    return request;
  }

  @override
  Future<AmbulanceRequest?> getRequest(String requestId) async => request;

  @override
  Future<AmbulanceTracking?> track(String requestId) async => AmbulanceTracking(
        requestId: requestId,
        status: request?.status ?? 'completed',
        driverName: 'Ravi',
        driverPhone: '9800000000',
        ambulanceRegistration: 'WB01AB1234',
      );
}

Widget _wrap(Widget child, AmbulanceProvider provider) {
  return ChangeNotifierProvider<AmbulanceProvider>.value(
    value: provider,
    child: MaterialApp(theme: AppTheme.lightTheme, home: child),
  );
}

void main() {
  testWidgets('RequestAmbulanceScreen updates fare when a type is selected',
      (tester) async {
    final provider = AmbulanceProvider(service: _FakeAmbulanceService());
    await tester.pumpWidget(_wrap(const RequestAmbulanceScreen(), provider));
    await tester.pump(); // run loadTypes postframe callback
    await tester.pump();

    expect(find.text('BLS · Basic Life Support'), findsOneWidget);
    expect(find.text('ALS · Advanced Life Support'), findsOneWidget);

    // Selecting ALS should compute the higher fare (1500 + 30*10 = 1800).
    await tester.tap(find.text('ALS · Advanced Life Support'));
    await tester.pump();
    await tester.pump();

    // The fare card sits lower in the scrolling form — reveal it.
    await tester.dragUntilVisible(
      find.text('Estimated fare'),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(find.text('Estimated fare'), findsOneWidget);
    expect(find.text('₹1800.00'), findsOneWidget);
  });

  testWidgets('AmbulanceTrackingScreen renders the status timeline',
      (tester) async {
    final fake = _FakeAmbulanceService()
      ..request = AmbulanceRequest(
        id: 'req-1',
        pickupAddress: 'AB Block',
        contactPhone: '9800000000',
        vehicleType: 'BLS',
        requestType: 'emergency',
        status: 'completed',
        finalFare: 650,
        invoiceId: 'inv-1',
      );
    final provider = AmbulanceProvider(service: fake);

    await tester.pumpWidget(
      _wrap(const AmbulanceTrackingScreen(requestId: 'req-1'), provider),
    );
    await tester.pump(); // postframe _refresh
    await tester.pump();

    expect(find.text('Trip progress'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Ravi'), findsOneWidget);
    // Terminal + invoice → a Pay button appears (scroll to reveal).
    await tester.dragUntilVisible(
      find.textContaining('Pay ₹'),
      find.byType(Scrollable).first,
      const Offset(0, -200),
    );
    expect(find.textContaining('Pay ₹'), findsOneWidget);
  });

  testWidgets(
    'full request flow: pick vehicle type, confirm, and land on the tracking screen',
    (tester) async {
      final fake = _FakeAmbulanceService();
      final provider = AmbulanceProvider(service: fake);

      await tester.pumpWidget(_wrap(const RequestAmbulanceScreen(), provider));
      await tester.pump(); // run loadTypes postframe callback
      await tester.pump();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Pickup address'),
        'AB Block, Salt Lake',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Contact phone'),
        '9800000000',
      );

      await tester.tap(find.text('BLS · Basic Life Support'));
      await tester.pump();
      await tester.pump();

      final requestButton = find.text('Request Ambulance Now');
      await tester.dragUntilVisible(
        requestButton,
        find.byType(Scrollable).first,
        const Offset(0, -200),
      );
      await tester.pumpAndSettle();
      await tester.tap(requestButton);
      await tester.pumpAndSettle();

      // Real navigation (pushReplacement) to the tracking screen for the
      // newly created request.
      expect(find.byType(AmbulanceTrackingScreen), findsOneWidget);
      expect(find.byType(RequestAmbulanceScreen), findsNothing);
      expect(find.text('Trip progress'), findsOneWidget);
      expect(fake.request?.pickupAddress, 'AB Block, Salt Lake');
      expect(fake.request?.vehicleType, 'BLS');
    },
  );
}
