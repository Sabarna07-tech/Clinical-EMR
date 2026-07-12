/// clinic_domain — shared domain models for the Clinical EMR platform.
///
/// Import this package to access all shared model classes:
/// ```dart
/// import 'package:clinic_domain/clinic_domain.dart';
/// ```
library clinic_domain;

// Core entities
export 'models/advice_master.dart';
export 'models/ai_assist_models.dart';
export 'models/ambulance.dart';
export 'models/ambulance_request.dart';
export 'models/ambulance_vehicle_type.dart';
export 'models/appointment.dart';
export 'models/appointment_request.dart';
export 'models/audit_log.dart';
export 'models/blood_glucose_log.dart';
export 'models/bmi_log.dart';
export 'models/clinic.dart';
export 'models/contract_models.dart';
export 'models/diagnosis_template.dart';
export 'models/doctor.dart';
export 'models/doctor_availability.dart';
export 'models/health_reminder.dart';
export 'models/inbound_models.dart' hide InboundRecord;
export 'models/inbound_record.dart';
export 'models/insulin_log.dart';
export 'models/investigation_master.dart';
export 'models/invoice.dart';
export 'models/invoice_item.dart';
export 'models/lab_order.dart';
export 'models/medicine.dart';
export 'models/medicine_master.dart';
export 'models/patient.dart';
export 'models/patient_communication.dart';
export 'models/patient_preferences.dart';
export 'models/patient_vital.dart';
export 'models/payment.dart';
export 'models/prescription_print_payload.dart';
export 'models/prescription_template.dart';
export 'models/queue_token.dart';
export 'models/reminder_template.dart';
export 'models/report.dart';
export 'models/specialization_master.dart';
export 'models/staff.dart';
export 'models/visit.dart';
export 'models/hospital/hospital_admin_models.dart';
export 'utils/dosage_defaults.dart';
