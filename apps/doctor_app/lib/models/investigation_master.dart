class InvestigationMaster {
  final String? id;
  final String name;
  final String category;

  InvestigationMaster({
    this.id,
    required this.name,
    required this.category,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'category': category,
    };
  }

  factory InvestigationMaster.fromMap(Map<String, dynamic> map) {
    return InvestigationMaster(
      id: map['id'],
      name: map['name'] ?? '',
      category: map['category'] ?? '',
    );
  }
}

