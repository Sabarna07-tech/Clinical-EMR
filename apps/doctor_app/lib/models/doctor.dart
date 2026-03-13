class Doctor {
  final String id; // UUID
  final String clinicId;
  final String fullName;
  final String qualification;
  final String specializationCode;
  final String specializationLabel;
  final String? customSpecialization;
  final String registrationNumber;
  final String? phone;
  final String? email;
  final String? signaturePath;
  final String preferredPrescriptionLanguage;
  final String role;
  final String createdAt;
  final String updatedAt;
  final int isDeleted;
  final int isSynced;
  final String syncStatus;

  // Phase 22: Discoverability Fields
  final String doctorCode;
  final String displayName;
  final String professionalBio;
  final String? profilePhotoPath;
  final String consultationModes; // 'in_person', 'teleconsult', 'both'
  final int? yearsOfExperience;
  final String languagesSupported; // JSON list of language codes or strings
  final int discoverableFlag; // 0 = false, 1 = true
  final int acceptingNewPatientsFlag; // 0 = false, 1 = true
  final int defaultConsultationDurationMinutes;
  final String specialtyTags; // JSON string list
  final String? subSpecialtyTags; // JSON string list

  Doctor({
    required this.id,
    required this.clinicId,
    required this.fullName,
    required this.qualification,
    required this.specializationCode,
    required this.specializationLabel,
    this.customSpecialization,
    required this.registrationNumber,
    this.phone,
    this.email,
    this.signaturePath,
    this.preferredPrescriptionLanguage = 'en',
    this.role = 'doctor',
    required this.createdAt,
    required this.updatedAt,
    this.isDeleted = 0,
    this.isSynced = 0,
    this.syncStatus = 'pending',
    this.doctorCode = '',
    required this.displayName,
    this.professionalBio = '',
    this.profilePhotoPath,
    this.consultationModes = 'in_person',
    this.yearsOfExperience,
    this.languagesSupported = '["en"]',
    this.discoverableFlag = 0,
    this.acceptingNewPatientsFlag = 1,
    this.defaultConsultationDurationMinutes = 15,
    this.specialtyTags = '[]',
    this.subSpecialtyTags,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'clinic_id': clinicId,
    'full_name': fullName,
    'qualification': qualification,
    'specialization_code': specializationCode,
    'specialization_label': specializationLabel,
    'custom_specialization': customSpecialization,
    'registration_number': registrationNumber,
    'phone': phone,
    'email': email,
    'signature_path': signaturePath,
    'preferred_prescription_language': preferredPrescriptionLanguage,
    'role': role,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'is_deleted': isDeleted,
    'is_synced': isSynced,
    'sync_status': syncStatus,
    'doctor_code': doctorCode,
    'display_name': displayName,
    'professional_bio': professionalBio,
    'profile_photo_path': profilePhotoPath,
    'consultation_modes': consultationModes,
    'years_of_experience': yearsOfExperience,
    'languages_supported': languagesSupported,
    'discoverable_flag': discoverableFlag,
    'accepting_new_patients_flag': acceptingNewPatientsFlag,
    'default_consultation_duration_minutes': defaultConsultationDurationMinutes,
    'specialty_tags': specialtyTags,
    'sub_specialty_tags': subSpecialtyTags,
  };

  factory Doctor.fromMap(Map<String, dynamic> map) => Doctor(
    id: map['id'],
    clinicId: map['clinic_id'] ?? 'default',
    fullName: map['full_name'] ?? map['name'] ?? '', // Fallback to 'name' for backwards compatibility if needed
    qualification: map['qualification'] ?? '',
    specializationCode: map['specialization_code'] ?? '',
    specializationLabel: map['specialization_label'] ?? map['specialization'] ?? '',
    customSpecialization: map['custom_specialization'],
    registrationNumber: map['registration_number'] ?? '',
    phone: map['phone'],
    email: map['email'],
    signaturePath: map['signature_path'],
    preferredPrescriptionLanguage: map['preferred_prescription_language'] ?? 'en',
    role: map['role'] ?? 'doctor',
    createdAt: map['created_at'] ?? DateTime.now().toIso8601String(),
    updatedAt: map['updated_at'] ?? DateTime.now().toIso8601String(),
    isDeleted: map['is_deleted'] ?? 0,
    isSynced: map['is_synced'] ?? 0,
    syncStatus: map['sync_status'] ?? 'pending',
    doctorCode: map['doctor_code'] ?? '',
    displayName: map['display_name'] ?? map['full_name'] ?? map['name'] ?? '',
    professionalBio: map['professional_bio'] ?? '',
    profilePhotoPath: map['profile_photo_path'],
    consultationModes: map['consultation_modes'] ?? 'in_person',
    yearsOfExperience: map['years_of_experience'],
    languagesSupported: map['languages_supported'] ?? '["en"]',
    discoverableFlag: map['discoverable_flag'] ?? 0,
    acceptingNewPatientsFlag: map['accepting_new_patients_flag'] ?? 1,
    defaultConsultationDurationMinutes: map['default_consultation_duration_minutes'] ?? 15,
    specialtyTags: map['specialty_tags'] ?? '[]',
    subSpecialtyTags: map['sub_specialty_tags'],
  );
}
