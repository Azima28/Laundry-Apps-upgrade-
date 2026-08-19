class OrderItem {
  final int? id;
  final int itemId;
  final String itemName;
  final int quantity;
  final double quantityDecimal;
  final double weight;
  final String unit;
  final int unitPrice;
  final int price; // Line subtotal
  final String? note;
  final String? machineType;

  OrderItem({
    this.id,
    required this.itemId,
    required this.itemName,
    required this.quantity,
    double? quantityDecimal,
    double? weight,
    String? unit,
    int? unitPrice,
    required this.price,
    this.note,
    this.machineType,
  })  : quantityDecimal = quantityDecimal ?? quantity.toDouble(),
        weight = weight ?? 0.0,
        unit = unit ?? 'pcs',
        unitPrice = unitPrice ?? (quantity > 0 ? (price / quantity).round() : price);

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'item_id': itemId,
      'item_name': itemName,
      'quantity': quantity,
      'quantity_decimal': quantityDecimal,
      'weight': weight,
      'unit': unit,
      'unit_price': unitPrice,
      'subtotal': price,
      'price': price,
      'note': note,
    };
  }

  factory OrderItem.fromMap(Map<String, dynamic> map) {
    final rawQty = map['quantity'] ?? 1;
    final rawPrice = map['price'] ?? 0;
    final qDecimal = (map['quantity_decimal'] as num?)?.toDouble() ?? (rawQty as num).toDouble();
    final uPrice = map['unit_price'] as int? ?? (rawQty > 0 ? (rawPrice / rawQty).round() : rawPrice);

    return OrderItem(
      id: map['id'],
      itemId: map['item_id'],
      itemName: map['item_name'],
      quantity: rawQty is int ? rawQty : (rawQty as num).toInt(),
      quantityDecimal: qDecimal,
      weight: (map['weight'] as num?)?.toDouble() ?? 0.0,
      unit: map['unit'] ?? 'pcs',
      unitPrice: uPrice,
      price: map['subtotal'] as int? ?? rawPrice,
      note: map['note'],
      machineType: map['machine_type'],
    );
  }
}

class Order {
  final int? id;
  final String customerName;
  final String? customerPhone;
  final DateTime orderDate;
  final int totalAmount;
  final List<OrderItem> items;
  final String status;
  final int userId;
  final bool isPaid;
  final int paidAmount;
  final int cashTendered;
  final int changeAmount;
  final String? orderNotes;
  final String paymentMethod;
  final String? qrisUrl;
  final String? qrisId;
  final DateTime? paymentTimestamp;
  final int? assignedMachineId;
  final DateTime? machineStartedAt;

  Order({
    this.id,
    required this.customerName,
    this.customerPhone,
    required this.orderDate,
    required this.totalAmount,
    required this.items,
    required this.status,
    required this.userId,
    this.isPaid = false,
    this.paidAmount = 0,
    this.cashTendered = 0,
    this.changeAmount = 0,
    this.orderNotes,
    this.paymentMethod = 'cash',
    this.qrisUrl,
    this.qrisId,
    this.paymentTimestamp,
    this.assignedMachineId,
    this.machineStartedAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'customer_name': customerName,
      'customer_phone': customerPhone,
      'order_date': orderDate.toIso8601String(),
      'total_amount': totalAmount,
      'status': status,
      'user_id': userId,
      'is_paid': isPaid ? 1 : 0,
      'paid_amount': paidAmount,
      'cash_tendered': cashTendered,
      'change_amount': changeAmount,
      'order_notes': orderNotes,
      'payment_method': paymentMethod,
      'qris_url': qrisUrl,
      'qris_id': qrisId,
      'payment_timestamp': paymentTimestamp?.toIso8601String(),
      'assigned_machine_id': assignedMachineId,
      'machine_started_at': machineStartedAt?.toIso8601String(),
    };
  }

  factory Order.fromMap(Map<String, dynamic> map, List<OrderItem> orderItems) {
    return Order(
      id: map['id'],
      customerName: map['customer_name'],
      customerPhone: map['customer_phone'],
      orderDate: DateTime.parse(map['order_date']),
      totalAmount: map['total_amount'],
      status: map['status'],
      items: orderItems,
      isPaid: map['is_paid'] == 1,
      paidAmount: map['paid_amount'] ?? 0,
      cashTendered: map['cash_tendered'] ?? 0,
      changeAmount: map['change_amount'] ?? 0,
      orderNotes: map['order_notes'],
      userId: map['user_id'],
      paymentMethod: map['payment_method'] ?? 'cash',
      qrisUrl: map['qris_url'],
      qrisId: map['qris_id'],
      paymentTimestamp: map['payment_timestamp'] != null
          ? DateTime.parse(map['payment_timestamp'])
          : null,
      assignedMachineId: map['assigned_machine_id'],
      machineStartedAt: map['machine_started_at'] != null ? DateTime.parse(map['machine_started_at']) : null,
    );
  }

  Order copyWith({
    int? id,
    String? customerName,
    String? customerPhone,
    DateTime? orderDate,
    int? totalAmount,
    List<OrderItem>? items,
    String? status,
    int? userId,
    bool? isPaid,
    int? paidAmount,
    int? cashTendered,
    int? changeAmount,
    String? orderNotes,
    String? paymentMethod,
    String? qrisUrl,
    String? qrisId,
    DateTime? paymentTimestamp,
    int? assignedMachineId,
    DateTime? machineStartedAt,
  }) {
    return Order(
      id: id ?? this.id,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      orderDate: orderDate ?? this.orderDate,
      totalAmount: totalAmount ?? this.totalAmount,
      items: items ?? this.items,
      status: status ?? this.status,
      userId: userId ?? this.userId,
      isPaid: isPaid ?? this.isPaid,
      paidAmount: paidAmount ?? this.paidAmount,
      cashTendered: cashTendered ?? this.cashTendered,
      changeAmount: changeAmount ?? this.changeAmount,
      orderNotes: orderNotes ?? this.orderNotes,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      qrisUrl: qrisUrl ?? this.qrisUrl,
      qrisId: qrisId ?? this.qrisId,
      paymentTimestamp: paymentTimestamp ?? this.paymentTimestamp,
      assignedMachineId: assignedMachineId ?? this.assignedMachineId,
      machineStartedAt: machineStartedAt ?? this.machineStartedAt,
    );
  }
}
