class Patient {
  final String? patientId;
  final String name;
  final int age;
  final String sex;
  final String phone;
  final String address;
  final String createdAt;
  final String allergies;
  final String? abhaId;

  // Extended profile fields (Phase 24)
  final String? profilePhotoPath;
  final String? alternateMobile;
  final String? dateOfBirth; // YYYY-MM-DD
  final String? bloodGroup;
  final String preferredLanguage;
  final String? addressLine;
  final String? city;
  final String? state;
  final String? pincode;
  final String? emergencyContact;
  final String? emergencyPhone;
  final String
  profileSource; // entered_by_doctor, entered_by_staff, future_patient_app, imported

  Patient({
    this.patientId,
    required this.name,
    required this.age,
    required this.sex,
    required this.phone,
    required this.address,
    required this.createdAt,
    this.allergies = '',
    this.abhaId,
    this.profilePhotoPath,
    this.alternateMobile,
    this.dateOfBirth,
    this.bloodGroup,
    this.preferredLanguage = 'en',
    this.addressLine,
    this.city,
    this.state,
    this.pincode,
    this.emergencyContact,
    this.emergencyPhone,
    this.profileSource = 'entered_by_doctor',
  });

  Map<String, dynamic> toMap() {
    return {
      'patient_id': patientId,
      'name': name,
      'age': age,
      'sex': sex,
      'phone': phone,
      'address': address,
      'created_at': createdAt,
      'allergies': allergies,
      'abha_id': abhaId,
      'profile_photo_path': profilePhotoPath,
      'alternate_mobile': alternateMobile,
      'date_of_birth': dateOfBirth,
      'blood_group': bloodGroup,
      'preferred_language': preferredLanguage,
      'address_line': addressLine,
      'city': city,
      'state': state,
      'pincode': pincode,
      'emergency_contact': emergencyContact,
      'emergency_phone': emergencyPhone,
      'profile_source': profileSource,
    };
  }

  factory Patient.fromMap(Map<String, dynamic> map) {
    return Patient(
      patientId: map['patient_id']?.toString(),
      name: map['name'],
      age: map['age'],
      sex: map['sex'],
      phone: map['phone'],
      address: map['address'],
      createdAt: map['created_at'],
      allergies: map['allergies'] ?? '',
      abhaId: map['abha_id'],
      profilePhotoPath: map['profile_photo_path'],
      alternateMobile: map['alternate_mobile'],
      dateOfBirth: map['date_of_birth'],
      bloodGroup: map['blood_group'],
      preferredLanguage: map['preferred_language'] ?? 'en',
      addressLine: map['address_line'],
      city: map['city'],
      state: map['state'],
      pincode: map['pincode'],
      emergencyContact: map['emergency_contact'],
      emergencyPhone: map['emergency_phone'],
      profileSource: map['profile_source'] ?? 'entered_by_doctor',
    );
  }

  /// Create a copy with updated fields
  Patient copyWith({
    String? patientId,
    String? name,
    int? age,
    String? sex,
    String? phone,
    String? address,
    String? createdAt,
    String? allergies,
    String? abhaId,
    String? profilePhotoPath,
    String? alternateMobile,
    String? dateOfBirth,
    String? bloodGroup,
    String? preferredLanguage,
    String? addressLine,
    String? city,
    String? state,
    String? pincode,
    String? emergencyContact,
    String? emergencyPhone,
    String? profileSource,
  }) {
    return Patient(
      patientId: patientId ?? this.patientId,
      name: name ?? this.name,
      age: age ?? this.age,
      sex: sex ?? this.sex,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      createdAt: createdAt ?? this.createdAt,
      allergies: allergies ?? this.allergies,
      abhaId: abhaId ?? this.abhaId,
      profilePhotoPath: profilePhotoPath ?? this.profilePhotoPath,
      alternateMobile: alternateMobile ?? this.alternateMobile,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      bloodGroup: bloodGroup ?? this.bloodGroup,
      preferredLanguage: preferredLanguage ?? this.preferredLanguage,
      addressLine: addressLine ?? this.addressLine,
      city: city ?? this.city,
      state: state ?? this.state,
      pincode: pincode ?? this.pincode,
      emergencyContact: emergencyContact ?? this.emergencyContact,
      emergencyPhone: emergencyPhone ?? this.emergencyPhone,
      profileSource: profileSource ?? this.profileSource,
    );
  }
}
