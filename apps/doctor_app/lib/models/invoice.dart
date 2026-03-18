class Invoice {
  final String? id;
  final String patientId;
  final String? visitId;
  final String invoiceDate;
  final double subtotal;
  final double discountAmount;
  final String? discountReason;
  final double totalAmount;
  String status; // unpaid, partial, paid

  Invoice({
    this.id,
    required this.patientId,
    this.visitId,
    required this.invoiceDate,
    required this.subtotal,
    this.discountAmount = 0.0,
    this.discountReason,
    required this.totalAmount,
    this.status = 'unpaid',
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'patient_id': patientId,
      'visit_id': visitId,
      'invoice_date': invoiceDate,
      'subtotal': subtotal,
      'discount_amount': discountAmount,
      'discount_reason': discountReason,
      'total_amount': totalAmount,
      'status': status,
    };
  }

  factory Invoice.fromMap(Map<String, dynamic> map) {
    return Invoice(
      id: map['id'],
      patientId: map['patient_id'],
      visitId: map['visit_id'],
      invoiceDate: map['invoice_date'],
      subtotal: (map['subtotal'] as num).toDouble(),
      discountAmount: (map['discount_amount'] as num?)?.toDouble() ?? 0.0,
      discountReason: map['discount_reason'],
      totalAmount: (map['total_amount'] as num).toDouble(),
      status: map['status'] ?? 'unpaid',
    );
  }
}


