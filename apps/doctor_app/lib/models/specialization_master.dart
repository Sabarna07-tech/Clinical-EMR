class SpecializationMaster {
  static const List<Map<String, String>> specializations = [
    {'code': 'gen_med', 'label': 'General Medicine'},
    {'code': 'pediatrics', 'label': 'Pediatrics'},
    {'code': 'cardiology', 'label': 'Cardiology'},
    {'code': 'dermatology', 'label': 'Dermatology'},
    {'code': 'orthopedics', 'label': 'Orthopedics'},
    {'code': 'gynecology', 'label': 'Gynecology'},
    {'code': 'ent', 'label': 'ENT'},
    {'code': 'psychiatry', 'label': 'Psychiatry'},
    {'code': 'neurology', 'label': 'Neurology'},
    {'code': 'gastroenterology', 'label': 'Gastroenterology'},
    {'code': 'pulmonology', 'label': 'Pulmonology'},
    {'code': 'nephrology', 'label': 'Nephrology'},
    {'code': 'endocrinology', 'label': 'Endocrinology'},
    {'code': 'oncology', 'label': 'Oncology'},
    {'code': 'ophthalmology', 'label': 'Ophthalmology'},
    {'code': 'urology', 'label': 'Urology'},
    {'code': 'dentistry', 'label': 'Dentistry'},
    {'code': 'diabetology', 'label': 'Diabetology'},
    {'code': 'family_med', 'label': 'Family Medicine'},
    {'code': 'other', 'label': 'Other'},
  ];

  static String getLabelByCode(String code) {
    return specializations.firstWhere(
      (s) => s['code'] == code,
      orElse: () => {'code': 'other', 'label': 'Other'},
    )['label']!;
  }
}
