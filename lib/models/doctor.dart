class Doctor {
  final String id; // UUID
  final String clinicId;
  final String name;
  final String specialization;
  final String phone;
  final String role; // doctor, receptionist, admin
  final String createdAt;

  Doctor({
    required this.id,
    required this.clinicId,
    required this.name,
    this.specialization = '',
    this.phone = '',
    this.role = 'doctor',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'clinic_id': clinicId,
    'name': name,
    'specialization': specialization,
    'phone': phone,
    'role': role,
    'created_at': createdAt,
  };

  factory Doctor.fromMap(Map<String, dynamic> map) => Doctor(
    id: map['id'],
    clinicId: map['clinic_id'],
    name: map['name'],
    specialization: map['specialization'] ?? '',
    phone: map['phone'] ?? '',
    role: map['role'] ?? 'doctor',
    createdAt: map['created_at'],
  );
}
