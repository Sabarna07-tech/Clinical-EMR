import 'package:flutter_test/flutter_test.dart';
import 'package:clinic_domain/clinic_domain.dart';

void main() {
  group('Ambulance', () {
    test('round-trips through toMap/fromMap', () {
      final amb = Ambulance(
        id: 'a1',
        clinicId: 'c1',
        registrationNumber: 'WB01AB1234',
        vehicleType: 'ALS',
        status: 'on_trip',
        driverName: 'Ravi',
        driverPhone: '9800000000',
        currentLat: 22.58,
        currentLng: 88.41,
        capacity: 2,
        equipment: const {'oxygen': true},
        baseFare: 1500,
        perKmRate: 30,
      );
      final copy = Ambulance.fromMap(amb.toMap());
      expect(copy.registrationNumber, 'WB01AB1234');
      expect(copy.vehicleType, 'ALS');
      expect(copy.status, 'on_trip');
      expect(copy.currentLat, 22.58);
      expect(copy.baseFare, 1500);
      expect(copy.equipment['oxygen'], true);
    });

    test('applies sensible defaults', () {
      final amb = Ambulance.fromJson({'registration_number': 'X1'});
      expect(amb.vehicleType, 'BLS');
      expect(amb.status, 'available');
      expect(amb.capacity, 1);
      expect(amb.isActive, true);
    });
  });

  group('AmbulanceRequest', () {
    test('round-trips and derives terminal/active flags', () {
      final req = AmbulanceRequest(
        id: 'r1',
        patientId: 'p1',
        pickupAddress: 'AB Block',
        contactPhone: '9800000000',
        status: 'dispatched',
        vehicleType: 'BLS',
        estimatedFare: 600,
        distanceKm: 6.5,
      );
      final copy = AmbulanceRequest.fromJson(req.toJson());
      expect(copy.pickupAddress, 'AB Block');
      expect(copy.status, 'dispatched');
      expect(copy.estimatedFare, 600);
      expect(copy.isActive, true);
      expect(copy.isTerminal, false);

      final done = AmbulanceRequest(
        pickupAddress: 'X',
        contactPhone: '9',
        status: 'completed',
      );
      expect(done.isTerminal, true);
      expect(done.isActive, false);
    });
  });

  group('AmbulanceVehicleType / fare / tracking', () {
    test('vehicle type parses availability', () {
      final vt = AmbulanceVehicleType.fromJson({
        'type': 'BLS',
        'label': 'Basic Life Support',
        'base_fare': 500,
        'per_km_rate': 15,
        'available_count': 2,
      });
      expect(vt.type, 'BLS');
      expect(vt.isAvailable, true);
      expect(vt.perKmRate, 15);
    });

    test('fare estimate parses', () {
      final f = AmbulanceFareEstimate.fromJson({
        'vehicle_type': 'ALS',
        'base_fare': 1500,
        'per_km_rate': 30,
        'distance_km': 10,
        'estimated_fare': 1800,
      });
      expect(f.estimatedFare, 1800);
    });

    test('tracking parses driver + eta', () {
      final t = AmbulanceTracking.fromJson({
        'request_id': 'r1',
        'status': 'en_route_to_pickup',
        'lat': 22.59,
        'lng': 88.42,
        'eta_minutes': 8.5,
        'driver_name': 'Ravi',
        'driver_phone': '9800000000',
      });
      expect(t.status, 'en_route_to_pickup');
      expect(t.etaMinutes, 8.5);
      expect(t.driverName, 'Ravi');
    });
  });
}
