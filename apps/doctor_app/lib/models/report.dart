class Report {
  final String? reportId;
  final String patientId;
  final String? visitId;
  final String filePath;
  final String reportType;
  final String date;
  final String category; // lab_report, xray, prescription_copy, discharge_paper, other
  final String notes;

  // Source-Aware Fields
  final String sourceType;
  final String? sourceReferenceId;
  final String syncStatus;
  final String? createdByRole;
  final String? lastReviewedAt;
  final String? reviewStatus;

  Report({
    this.reportId,
    required this.patientId,
    this.visitId,
    required this.filePath,
    required this.reportType,
    required this.date,
    this.category = 'other',
    this.notes = '',
    this.sourceType = 'doctor_app',
    this.sourceReferenceId,
    this.syncStatus = 'local_only',
    this.createdByRole,
    this.lastReviewedAt,
    this.reviewStatus,
  });

  Map<String, dynamic> toMap() {
    return {
      'report_id': reportId,
      'patient_id': patientId,
      'visit_id': visitId,
      'file_path': filePath,
      'report_type': reportType,
      'date': date,
      'category': category,
      'notes': notes,
      'source_type': sourceType,
      'source_reference_id': sourceReferenceId,
      'sync_status': syncStatus,
      'created_by_role': createdByRole,
      'last_reviewed_at': lastReviewedAt,
      'review_status': reviewStatus,
    };
  }

  factory Report.fromMap(Map<String, dynamic> map) {
    return Report(
      reportId: map['report_id'],
      patientId: map['patient_id'] ?? 0,
      visitId: map['visit_id'],
      filePath: map['file_path'],
      reportType: map['report_type'],
      date: map['date'],
      category: map['category'] ?? 'other',
      notes: map['notes'] ?? '',
      sourceType: map['source_type'] ?? 'doctor_app',
      sourceReferenceId: map['source_reference_id'],
      syncStatus: map['sync_status'] ?? 'local_only',
      createdByRole: map['created_by_role'],
      lastReviewedAt: map['last_reviewed_at'],
      reviewStatus: map['review_status'],
    );
  }

  bool get isImage {
    final lower = filePath.toLowerCase();
    return lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png');
  }

  bool get isPdf => filePath.toLowerCase().endsWith('.pdf');

  static const List<String> categories = [
    'lab_report',
    'xray',
    'prescription_copy',
    'discharge_paper',
    'other',
  ];

  static String categoryLabel(String cat) {
    switch (cat) {
      case 'lab_report': return 'Lab Report';
      case 'xray': return 'X-Ray';
      case 'prescription_copy': return 'Prescription Copy';
      case 'discharge_paper': return 'Discharge Paper';
      case 'other': return 'Other';
      default: return cat;
    }
  }
}

