class PatientPreferences {
  String? id;
  String patientId;
  String preferredLanguage;
  String
  communicationMode; // phone, sms, whatsapp_future, email_future, app_future
  int allowReminders; // 0 or 1
  int allowFollowUpMessages; // 0 or 1
  int allowReportNotifications; // 0 or 1
  String? consentStatus;
  String? shareRecordsPreference;
  String createdAt;
  String updatedAt;

  PatientPreferences({
    this.id,
    required this.patientId,
    this.preferredLanguage = 'en',
    this.communicationMode = 'phone',
    this.allowReminders = 1,
    this.allowFollowUpMessages = 1,
    this.allowReportNotifications = 1,
    this.consentStatus,
    this.shareRecordsPreference,
    required this.createdAt,
    required this.updatedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'patient_id': patientId,
      'preferred_language': preferredLanguage,
      'communication_mode': communicationMode,
      'allow_reminders': allowReminders,
      'allow_follow_up_messages': allowFollowUpMessages,
      'allow_report_notifications': allowReportNotifications,
      'consent_status': consentStatus,
      'share_records_preference': shareRecordsPreference,
      'created_at': createdAt,
      'updated_at': updatedAt,
    };
  }

  factory PatientPreferences.fromMap(Map<String, dynamic> map) {
    return PatientPreferences(
      id: map['id']?.toString(),
      patientId: map['patient_id']?.toString() ?? '',
      preferredLanguage: map['preferred_language'] ?? 'en',
      communicationMode: map['communication_mode'] ?? 'phone',
      allowReminders: map['allow_reminders'] ?? 1,
      allowFollowUpMessages: map['allow_follow_up_messages'] ?? 1,
      allowReportNotifications: map['allow_report_notifications'] ?? 1,
      consentStatus: map['consent_status'],
      shareRecordsPreference: map['share_records_preference'],
      createdAt: map['created_at'] ?? '',
      updatedAt: map['updated_at'] ?? '',
    );
  }
}
