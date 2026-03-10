enum AppRole {
  doctor,
  receptionist,
  admin;

  String get label {
    switch (this) {
      case AppRole.doctor: return 'Doctor';
      case AppRole.receptionist: return 'Receptionist';
      case AppRole.admin: return 'Admin';
    }
  }

  static AppRole fromString(String value) {
    switch (value) {
      case 'doctor': return AppRole.doctor;
      case 'receptionist': return AppRole.receptionist;
      case 'admin': return AppRole.admin;
      default: return AppRole.doctor;
    }
  }
}
