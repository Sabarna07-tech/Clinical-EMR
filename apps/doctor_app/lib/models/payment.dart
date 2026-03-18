class Payment {
  final String? id;
  final String invoiceId;
  final double amount;
  final String paymentMode; // cash, card, upi, other
  final String paymentDate;
  final String? notes;

  Payment({
    this.id,
    required this.invoiceId,
    required this.amount,
    required this.paymentMode,
    required this.paymentDate,
    this.notes,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'invoice_id': invoiceId,
      'amount': amount,
      'payment_mode': paymentMode,
      'payment_date': paymentDate,
      'notes': notes,
    };
  }

  factory Payment.fromMap(Map<String, dynamic> map) {
    return Payment(
      id: map['id'],
      invoiceId: map['invoice_id'],
      amount: (map['amount'] as num).toDouble(),
      paymentMode: map['payment_mode'],
      paymentDate: map['payment_date'],
      notes: map['notes'],
    );
  }
}


