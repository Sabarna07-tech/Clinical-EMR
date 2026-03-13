/// Reusable multilingual-ready reminder templates.
/// Templates are code-based — no DB storage needed.
class ReminderTemplate {
  final String id;
  final String type; // matches PatientCommunication.type
  final String titleEn;
  final String bodyEn;

  const ReminderTemplate({
    required this.id,
    required this.type,
    required this.titleEn,
    required this.bodyEn,
  });

  /// Returns the template with placeholders like {patient_name}, {date}, {doctor_name}.
  String renderBody(Map<String, String> vars) {
    var result = bodyEn;
    vars.forEach((key, value) => result = result.replaceAll('{$key}', value));
    return result;
  }

  String renderTitle(Map<String, String> vars) {
    var result = titleEn;
    vars.forEach((key, value) => result = result.replaceAll('{$key}', value));
    return result;
  }
}

class ReminderTemplateLibrary {
  static const List<ReminderTemplate> templates = [
    ReminderTemplate(
      id: 'follow_up_visit',
      type: 'follow_up',
      titleEn: 'Follow-Up Visit Reminder',
      bodyEn: 'Dear {patient_name},\n\nThis is a reminder for your follow-up visit scheduled on {date} with Dr. {doctor_name}.\n\nPlease bring your current prescriptions and any recent test reports.\n\nRegards,\n{clinic_name}',
    ),
    ReminderTemplate(
      id: 'lab_test',
      type: 'lab_test',
      titleEn: 'Lab Test Reminder',
      bodyEn: 'Dear {patient_name},\n\nYour doctor has recommended lab tests. Please visit a lab at your earliest convenience.\n\nTests recommended: {test_names}\n\nPlease share reports with the clinic once available.\n\nRegards,\n{clinic_name}',
    ),
    ReminderTemplate(
      id: 'medication_continuation',
      type: 'medication',
      titleEn: 'Medication Reminder',
      bodyEn: 'Dear {patient_name},\n\nThis is a reminder to continue your prescribed medications as directed by Dr. {doctor_name}.\n\nIf you experience any side effects, please contact the clinic.\n\nRegards,\n{clinic_name}',
    ),
    ReminderTemplate(
      id: 'appointment_reminder',
      type: 'appointment',
      titleEn: 'Appointment Reminder',
      bodyEn: 'Dear {patient_name},\n\nYou have an appointment on {date} at {time} with Dr. {doctor_name} at {clinic_name}.\n\nPlease arrive 10 minutes early.\n\nRegards,\n{clinic_name}',
    ),
    ReminderTemplate(
      id: 'report_upload',
      type: 'lab_test',
      titleEn: 'Report Upload Reminder',
      bodyEn: 'Dear {patient_name},\n\nPlease upload or share your recent test reports with the clinic so Dr. {doctor_name} can review them before your next visit.\n\nRegards,\n{clinic_name}',
    ),
    ReminderTemplate(
      id: 'vaccination_review',
      type: 'general',
      titleEn: 'Periodic Health Review',
      bodyEn: 'Dear {patient_name},\n\nIt has been a while since your last visit. We recommend scheduling a periodic health review or vaccination check-up.\n\nPlease contact {clinic_name} to book an appointment.\n\nRegards,\n{clinic_name}',
    ),
  ];

  static List<ReminderTemplate> getByType(String type) =>
    templates.where((t) => t.type == type).toList();

  static ReminderTemplate? getById(String id) {
    try { return templates.firstWhere((t) => t.id == id); }
    catch (_) { return null; }
  }
}
