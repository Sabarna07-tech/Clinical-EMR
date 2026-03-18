import 'package:clinic_domain/models/staff.dart';
import 'package:flutter/foundation.dart';

import '../services/api_staff_repository.dart';

class StaffManagementProvider extends ChangeNotifier {
  StaffManagementProvider({
    required ApiStaffRepository repository,
    required String clinicId,
  }) : _repository = repository,
       _clinicId = clinicId;

  final ApiStaffRepository _repository;
  final String _clinicId;

  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  List<ClinicStaff> _staff = const <ClinicStaff>[];
  ClinicStaff? _selected;

  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get error => _error;
  List<ClinicStaff> get staff => _staff;
  ClinicStaff? get selected => _selected;
  String get clinicId => _clinicId;

  Future<void> loadStaff() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _staff = await _repository.getClinicStaff(_clinicId);
      if (_staff.isEmpty) {
        _selected = null;
      } else if (_selected == null) {
        _selected = _staff.first;
      } else {
        _selected = _findById(_selected!.id) ?? _staff.first;
      }
    } catch (error) {
      _error = _normalizeError(error, fallback: 'Unable to load staff list.');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void selectStaff(ClinicStaff staffMember) {
    _selected = staffMember;
    notifyListeners();
  }

  Future<bool> addStaffMember({
    required String name,
    required String phone,
    required String role,
    required Map<String, dynamic> permissions,
  }) async {
    _isSaving = true;
    _error = null;
    notifyListeners();

    try {
      final created = await _repository.addStaffMember(
        clinicId: _clinicId,
        name: name,
        phone: phone,
        role: role,
        permissions: permissions,
      );
      await _reloadStaffKeepingSelection(created.id);
      return true;
    } catch (error) {
      _error = _normalizeError(error, fallback: 'Unable to add staff member.');
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<bool> addStaff(ClinicStaff staffMember) {
    return addStaffMember(
      name: staffMember.name,
      phone: staffMember.phone,
      role: staffMember.role,
      permissions: {
        'can_add_patient': staffMember.permissions.canAddPatient,
        'can_manage_appointments':
            staffMember.permissions.canManageAppointments,
        'can_view_billing': staffMember.permissions.canManageBilling,
        'can_add_vitals': staffMember.permissions.canRecordVitals,
        'can_manage_lab_tests': staffMember.permissions.canManageLabTests,
        'can_manage_branch_admin': staffMember.permissions.canManageBranchAdmin,
      },
    );
  }

  Future<bool> updateSelected(ClinicStaff updated) async {
    _isSaving = true;
    _error = null;
    notifyListeners();

    try {
      final saved = await _repository.updateStaff(
        updated.copyWith(clinicId: _clinicId),
      );
      if (saved == null) {
        _error = 'Unable to save staff changes.';
        return false;
      }

      await _reloadStaffKeepingSelection(saved.id);
      return true;
    } catch (error) {
      _error = _normalizeError(
        error,
        fallback: 'Unable to save staff changes.',
      );
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<bool> deleteSelected() async {
    final selectedId = _selected?.id;
    if (selectedId == null) return false;

    _isSaving = true;
    _error = null;
    notifyListeners();

    try {
      final deleted = await _repository.deleteStaff(
        selectedId,
        clinicId: _clinicId,
      );
      if (!deleted) {
        _error = 'Unable to delete staff member.';
        return false;
      }

      await _reloadStaffKeepingSelection(null);
      return true;
    } catch (error) {
      _error = _normalizeError(
        error,
        fallback: 'Unable to delete staff member.',
      );
      return false;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<void> _reloadStaffKeepingSelection(String? selectedId) async {
    _staff = await _repository.getClinicStaff(_clinicId);
    if (_staff.isEmpty) {
      _selected = null;
      return;
    }

    if (selectedId == null) {
      _selected = _staff.first;
      return;
    }

    _selected = _findById(selectedId) ?? _staff.first;
  }

  ClinicStaff? _findById(String? staffId) {
    if (staffId == null) {
      return null;
    }

    for (final item in _staff) {
      if (item.id == staffId) {
        return item;
      }
    }
    return null;
  }

  String _normalizeError(Object error, {required String fallback}) {
    final raw = error.toString().trim();
    const prefix = 'Exception: ';
    if (raw.startsWith(prefix)) {
      return raw.substring(prefix.length).trim();
    }
    return raw.isEmpty ? fallback : raw;
  }
}
