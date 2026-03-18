class MedicineMaster {
  final String? id;
  final String brandName;
  final String genericName;
  final String strength;
  final String form;
  final String commonFrequency;
  final String commonDuration;
  final String notes;
  final String searchKeywords;

  MedicineMaster({
    this.id,
    required this.brandName,
    required this.genericName,
    required this.strength,
    required this.form,
    required this.commonFrequency,
    required this.commonDuration,
    required this.notes,
    required this.searchKeywords,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'brand_name': brandName,
      'generic_name': genericName,
      'strength': strength,
      'form': form,
      'common_frequency': commonFrequency,
      'common_duration': commonDuration,
      'notes': notes,
      'search_keywords': searchKeywords,
    };
  }

  factory MedicineMaster.fromMap(Map<String, dynamic> map) {
    return MedicineMaster(
      id: map['id'],
      brandName: map['brand_name'] ?? '',
      genericName: map['generic_name'] ?? '',
      strength: map['strength'] ?? '',
      form: map['form'] ?? '',
      commonFrequency: map['common_frequency'] ?? '',
      commonDuration: map['common_duration'] ?? '',
      notes: map['notes'] ?? '',
      searchKeywords: map['search_keywords'] ?? '',
    );
  }
}

