class InvoiceItem {
  final String? id;
  final String invoiceId;
  final String description;
  final String itemType; // consultation, procedure, test, other
  final double amount;

  InvoiceItem({
    this.id,
    required this.invoiceId,
    required this.description,
    required this.itemType,
    required this.amount,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'invoice_id': invoiceId,
      'description': description,
      'item_type': itemType,
      'amount': amount,
    };
  }

  factory InvoiceItem.fromMap(Map<String, dynamic> map) {
    return InvoiceItem(
      id: map['id'],
      invoiceId: map['invoice_id'],
      description: map['description'],
      itemType: map['item_type'],
      amount: (map['amount'] as num).toDouble(),
    );
  }
}


