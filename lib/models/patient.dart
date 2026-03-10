class Patient {
  final int? patientId;
  final String name;
  final int age;
  final String sex;
  final String phone;
  final String address;
  final String createdAt;
  final String allergies;

  Patient({
    this.patientId,
    required this.name,
    required this.age,
    required this.sex,
    required this.phone,
    required this.address,
    required this.createdAt,
    this.allergies = '',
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
    };
  }

  factory Patient.fromMap(Map<String, dynamic> map) {
    return Patient(
      patientId: map['patient_id'],
      name: map['name'],
      age: map['age'],
      sex: map['sex'],
      phone: map['phone'],
      address: map['address'],
      createdAt: map['created_at'],
      allergies: map['allergies'] ?? '',
    );
  }
}
