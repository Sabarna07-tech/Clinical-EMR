class DiagnosisTemplate {
  final String? id;
  final String diagnosisName;
  final String defaultAdvice;
  final String defaultInvestigation;

  DiagnosisTemplate({
    this.id,
    required this.diagnosisName,
    required this.defaultAdvice,
    required this.defaultInvestigation,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'diagnosis_name': diagnosisName,
      'default_advice': defaultAdvice,
      'default_investigation': defaultInvestigation,
    };
  }

  factory DiagnosisTemplate.fromMap(Map<String, dynamic> map) {
    return DiagnosisTemplate(
      id: map['id'],
      diagnosisName: map['diagnosis_name'] ?? '',
      defaultAdvice: map['default_advice'] ?? '',
      defaultInvestigation: map['default_investigation'] ?? '',
    );
  }
}

