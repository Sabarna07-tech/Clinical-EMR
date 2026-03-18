import 'package:clinic_domain/models/staff.dart';
import 'package:flutter/foundation.dart';

import 'api_staff_repository.dart';

class StaffManagementProvider extends ChangeNotifier {
  StaffManagementProvider({required ApiStaffRepository repository})
    : _repository = repository;

  final ApiStaffRepository _repository;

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

  Future<void> loadStaff() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _staff = await _repository.listStaff(clinicId: _selected?.clinicId);
      if (_staff.isNotEmpty && _selected == null) {
        _selected = _staff.first;
      }
      if (_selected != null) {
        final selectedId = _selected!.id;
        final matched = _staff.where((s) => s.id == selectedId);
        _selected = matched.isNotEmpty
            ? matched.first
            : (_staff.isNotEmpty ? _staff.first : null);
      }
    } catch (_) {
      _error = 'Unable to load staff list.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  void selectStaff(ClinicStaff staffMember) {
    _selected = staffMember;
    notifyListeners();
  }

  Future<bool> addStaff(ClinicStaff staffMember) async {
    _isSaving = true;
    _error = null;
    notifyListeners();

    try {
      final created = await _repository.createStaff(staffMember);
      if (created == null) {
        _error = 'Unable to add staff member.';
        return false;
      }

      _staff = <ClinicStaff>[..._staff, created];
      _selected = created;
      return true;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  Future<bool> updateSelected(ClinicStaff updated) async {
    _isSaving = true;
    _error = null;
    notifyListeners();

    try {
      final saved = await _repository.updateStaff(updated);
      if (saved == null) {
        _error = 'Unable to save staff changes.';
        return false;
      }

      _staff = _staff
          .map((item) => item.id == saved.id ? saved : item)
          .toList(growable: false);
      _selected = saved;
      return true;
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
        clinicId: _selected?.clinicId,
      );
      if (!deleted) {
        _error = 'Unable to delete staff member.';
        return false;
      }

      final remaining = _staff.where((item) => item.id != selectedId).toList();
      _staff = remaining;
      _selected = remaining.isNotEmpty ? remaining.first : null;
      return true;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }
}
