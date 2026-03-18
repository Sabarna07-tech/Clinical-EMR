class AdviceMaster {
  final String? id;
  final String adviceText;
  final String category;

  AdviceMaster({
    this.id,
    required this.adviceText,
    required this.category,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'advice_text': adviceText,
      'category': category,
    };
  }

  factory AdviceMaster.fromMap(Map<String, dynamic> map) {
    return AdviceMaster(
      id: map['id'],
      adviceText: map['advice_text'] ?? '',
      category: map['category'] ?? '',
    );
  }
}

