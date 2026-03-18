class PatientCommunication {
  String? id;
  String patientId;
  String type; // appointment, follow_up, medication, lab_test, education, general
  String title;
  String body;
  String language; // en, hi, bn, etc.
  String status; // draft, queued, sent_future, dismissed
  String channel; // local_print, sms_future, whatsapp_future, app_future, email_future
  String createdAt;
  String sourceType; // doctor_app, system
  int isDeleted;

  PatientCommunication({
    this.id,
    required this.patientId,
    required this.type,
    required this.title,
    required this.body,
    this.language = 'en',
    this.status = 'draft',
    this.channel = 'local_print',
    required this.createdAt,
    this.sourceType = 'doctor_app',
    this.isDeleted = 0,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'patient_id': patientId,
    'type': type,
    'title': title,
    'body': body,
    'language': language,
    'status': status,
    'channel': channel,
    'created_at': createdAt,
    'source_type': sourceType,
    'is_deleted': isDeleted,
  };

  factory PatientCommunication.fromMap(Map<String, dynamic> map) => PatientCommunication(
    id: map['id'],
    patientId: map['patient_id'] ?? 0,
    type: map['type'] ?? 'general',
    title: map['title'] ?? '',
    body: map['body'] ?? '',
    language: map['language'] ?? 'en',
    status: map['status'] ?? 'draft',
    channel: map['channel'] ?? 'local_print',
    createdAt: map['created_at'] ?? '',
    sourceType: map['source_type'] ?? 'doctor_app',
    isDeleted: map['is_deleted'] ?? 0,
  );

  PatientCommunication copyWith({
    String? id,
    String? patientId,
    String? type,
    String? title,
    String? body,
    String? language,
    String? status,
    String? channel,
    String? createdAt,
    String? sourceType,
    int? isDeleted,
  }) => PatientCommunication(
    id: id ?? this.id,
    patientId: patientId ?? this.patientId,
    type: type ?? this.type,
    title: title ?? this.title,
    body: body ?? this.body,
    language: language ?? this.language,
    status: status ?? this.status,
    channel: channel ?? this.channel,
    createdAt: createdAt ?? this.createdAt,
    sourceType: sourceType ?? this.sourceType,
    isDeleted: isDeleted ?? this.isDeleted,
  );
}


