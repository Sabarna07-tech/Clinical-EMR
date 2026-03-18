class InboundRecord {
  String? id;
  String? patientId;
  String externalReference; // external_reference (from original schema)
  String payloadJson; // payload_json (from original schema)
  String sourceType; // source_type (patient_app, etc.)
  String reviewStatus; // review_status (pending, linked, rejected, archived)
  String? reviewedBy; // reviewed_by
  String createdAt;
  String updatedAt;
  int isDeleted; // is_deleted

  // Phase 25: Shared Records Intake Center - new columns
  String category; // lab_test, prescription, scan, discharge_summary, vaccination, consultation_note, invoice, other
  String title;
  String? filePath;
  String? reportDate;
  String? extractedSummary;
  String? tags;

  InboundRecord({
    this.id,
    this.patientId,
    this.externalReference = '',
    this.payloadJson = '{}',
    required this.sourceType,
    this.reviewStatus = 'pending',
    this.reviewedBy,
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = 0,
    this.category = 'other',
    required this.title,
    this.filePath,
    this.reportDate,
    this.extractedSummary,
    this.tags,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'patient_id': patientId,
      'external_reference': externalReference,
      'payload_json': payloadJson,
      'source_type': sourceType,
      'review_status': reviewStatus,
      'reviewed_by': reviewedBy,
      'created_at': createdAt,
      'updated_at': updatedAt,
      'is_deleted': isDeleted,
      'category': category,
      'title': title,
      'file_path': filePath,
      'report_date': reportDate,
      'extracted_summary': extractedSummary,
      'tags': tags,
    };
  }

  factory InboundRecord.fromMap(Map<String, dynamic> map) {
    return InboundRecord(
      id: map['id'],
      patientId: map['patient_id'],
      externalReference: map['external_reference'] ?? '',
      payloadJson: map['payload_json'] ?? '{}',
      sourceType: map['source_type'] ?? 'system',
      reviewStatus: map['review_status'] ?? 'pending',
      reviewedBy: map['reviewed_by'],
      createdAt: map['created_at'] ?? '',
      updatedAt: map['updated_at'] ?? '',
      isDeleted: map['is_deleted'] ?? 0,
      category: map['category'] ?? 'other',
      title: map['title'] ?? 'Untitled Record',
      filePath: map['file_path'],
      reportDate: map['report_date'],
      extractedSummary: map['extracted_summary'],
      tags: map['tags'],
    );
  }

  InboundRecord copyWith({
    String? id,
    String? patientId,
    String? externalReference,
    String? payloadJson,
    String? sourceType,
    String? reviewStatus,
    String? reviewedBy,
    String? createdAt,
    String? updatedAt,
    int? isDeleted,
    String? category,
    String? title,
    String? filePath,
    String? reportDate,
    String? extractedSummary,
    String? tags,
  }) {
    return InboundRecord(
      id: id ?? this.id,
      patientId: patientId ?? this.patientId,
      externalReference: externalReference ?? this.externalReference,
      payloadJson: payloadJson ?? this.payloadJson,
      sourceType: sourceType ?? this.sourceType,
      reviewStatus: reviewStatus ?? this.reviewStatus,
      reviewedBy: reviewedBy ?? this.reviewedBy,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      isDeleted: isDeleted ?? this.isDeleted,
      category: category ?? this.category,
      title: title ?? this.title,
      filePath: filePath ?? this.filePath,
      reportDate: reportDate ?? this.reportDate,
      extractedSummary: extractedSummary ?? this.extractedSummary,
      tags: tags ?? this.tags,
    );
  }
}


