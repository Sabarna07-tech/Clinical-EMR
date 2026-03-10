class Clinic {
  final String id; // UUID
  final String name;
  final String address;
  final String phone;
  final String email;
  final String? logoPath;
  final String createdAt;

  Clinic({
    required this.id,
    required this.name,
    this.address = '',
    this.phone = '',
    this.email = '',
    this.logoPath,
    required this.createdAt,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'address': address,
    'phone': phone,
    'email': email,
    'logo_path': logoPath,
    'created_at': createdAt,
  };

  factory Clinic.fromMap(Map<String, dynamic> map) => Clinic(
    id: map['id'],
    name: map['name'],
    address: map['address'] ?? '',
    phone: map['phone'] ?? '',
    email: map['email'] ?? '',
    logoPath: map['logo_path'],
    createdAt: map['created_at'],
  );
}
