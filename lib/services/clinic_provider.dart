import 'package:flutter/material.dart';
import '../models/patient.dart';
import '../services/database_helper.dart';

class ClinicProvider with ChangeNotifier {
  List<Patient> _patients = [];
  List<Patient> _searchResults = [];
  bool _isLoading = false;

  List<Patient> get patients => _patients;
  List<Patient> get searchResults => _searchResults;
  bool get isLoading => _isLoading;

  ClinicProvider() {
    loadPatients();
  }

  Future<void> loadPatients() async {
    _isLoading = true;
    notifyListeners();

    _patients = await DatabaseHelper.instance.getAllPatients();
    _searchResults = _patients;

    _isLoading = false;
    notifyListeners();
  }

  Future<void> searchPatients(String query) async {
    if (query.isEmpty) {
      _searchResults = _patients;
    } else {
      _searchResults = await DatabaseHelper.instance.searchPatients(query);
    }
    notifyListeners();
  }

  Future<void> addPatient(Patient patient) async {
    await DatabaseHelper.instance.insertPatient(patient);
    await loadPatients();
  }

  Future<void> updatePatient(Patient patient) async {
    await DatabaseHelper.instance.updatePatient(patient);
    await loadPatients();
  }
}
