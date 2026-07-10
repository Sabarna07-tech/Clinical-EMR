import 'package:clinic_domain/models/appointment.dart';
import 'package:flutter/foundation.dart';

import '../services/api_appointment_repository.dart';

class AppointmentProvider extends ChangeNotifier {
  AppointmentProvider({required ApiAppointmentRepository repository})
    : _repository = repository;

  final ApiAppointmentRepository _repository;

  String? _doctorId;
  String? _clinicId;
  bool _isLoading = false;
  String? _error;
  List<Appointment> _appointments = const <Appointment>[];
  List<Appointment> _pendingRequests = const <Appointment>[];

  String? get doctorId => _doctorId;
  String? get clinicId => _clinicId;
  bool get isLoading => _isLoading;
  String? get error => _error;
  List<Appointment> get appointments => _appointments;
  List<Appointment> get pendingRequests => _pendingRequests;

  int get pendingRequestCount => _pendingRequests.length;

  int get todayAppointmentCount {
    final today = DateTime.now().toIso8601String().split('T').first;
    return _appointments.where((a) => a.appointmentDate == today).length;
  }

  void updateSession({String? doctorId, String? clinicId}) {
    if (_doctorId == doctorId && _clinicId == clinicId) return;
    _doctorId = doctorId;
    _clinicId = clinicId;
    _repository.updateSession(clinicId: clinicId);
  }

  Future<void> loadAppointments({String? status}) async {
    _isLoading = true;
    _error = null;
    // Deferred to a microtask: a caller's very first frame (e.g.
    // AsyncStateView.initState(), which invokes this synchronously before any
    // `await`) can still be mid-build, and notifying listeners synchronously
    // there crashes with "setState() or markNeedsBuild() called during
    // build."
    Future.microtask(notifyListeners);

    try {
      final results = await _repository.getAppointments(
        status: status,
        doctorId: _doctorId,
      );
      _appointments = results;
      _pendingRequests = results
          .where((item) => item.status == 'pending')
          .toList(growable: false);
    } catch (_) {
      _error = 'Unable to load appointments from server.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshDashboardCounts() async {
    try {
      final pending = await _repository.getAppointments(
        status: 'pending',
        doctorId: _doctorId,
      );
      final all = await _repository.getAppointments(doctorId: _doctorId);
      _pendingRequests = pending;
      _appointments = all;
      _error = null;
      notifyListeners();
    } catch (_) {
      _error = 'Unable to refresh appointment data.';
      notifyListeners();
    }
  }

  Future<bool> approveAppointment(String id) async {
    final ok = await _repository.approveAppointment(id);
    if (ok) {
      await loadAppointments();
    }
    return ok;
  }

  Future<bool> rejectAppointment(String id) async {
    final ok = await _repository.rejectAppointment(id);
    if (ok) {
      await loadAppointments();
    }
    return ok;
  }
}
