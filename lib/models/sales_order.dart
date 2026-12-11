enum OrderStatus {
  draft('Черновик'),
  agreed('Согласован'),
  completed('Завершён'),
  cancelled('Отменён');

  const OrderStatus(this.label);
  final String label;
  Set<OrderStatus> get next => switch (this) {
    draft => {agreed, cancelled},
    agreed => {completed, cancelled},
    completed || cancelled => {},
  };
}

enum PaymentStatus {
  pending('Ожидает подтверждения'),
  confirmed('Подтверждена'),
  cancelled('Отменена');

  const PaymentStatus(this.label);
  final String label;
}

enum PaymentMethod {
  bankTransfer('Банковский перевод'),
  card('Карта'),
  cash('Наличные');

  const PaymentMethod(this.label);
  final String label;
}

/// Future storage records use real string IDs. Legacy catalog IDs stay outside
/// these models: the frontend does not invent PocketBase IDs for old records.
class SalesOrder {
  const SalesOrder({
    required this.id,
    required this.number,
    required this.customerId,
    required this.managerId,
    required this.date,
    this.status = OrderStatus.draft,
    this.comment = '',
    this.customerName = '',
    this.managerName = '',
    this.deletedAt,
  });
  final String id, number, customerId, managerId, comment;
  final String customerName, managerName;
  final DateTime date;
  final OrderStatus status;
  final DateTime? deletedAt;
  bool get isDeleted => deletedAt != null;
  bool get canEdit => !isDeleted && status == OrderStatus.draft;
  Map<String, dynamic> toJson() => {
    'id': id,
    'number': number,
    'customer': customerId,
    'manager': managerId,
    'date': date.toIso8601String(),
    'status': status.name,
    'comment': comment,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory SalesOrder.fromJson(Map<String, dynamic> j) => SalesOrder(
    id: j['id'] as String,
    number: j['number'] as String,
    customerId: j['customer'] as String,
    managerId: j['manager'] as String,
    date: DateTime.parse(j['date'] as String),
    status: OrderStatus.values.byName(j['status'] as String),
    comment: j['comment'] as String? ?? '',
    customerName: j['customerName'] as String? ?? '',
    managerName: j['managerName'] as String? ?? '',
    deletedAt: _date(j['deletedAt']),
  );
}

class OrderItem {
  const OrderItem({
    required this.id,
    required this.orderId,
    required this.carId,
    required this.priceMinor,
    this.discountBasisPoints = 0,
    this.carLabel = '',
    this.vin = '',
    this.deletedAt,
  });
  final String id, orderId, carId, carLabel, vin;
  final int priceMinor, discountBasisPoints;
  final DateTime? deletedAt;
  Map<String, dynamic> toJson() => {
    'id': id,
    'order': orderId,
    'car': carId,
    'priceMinor': priceMinor,
    'discountBasisPoints': discountBasisPoints,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory OrderItem.fromJson(Map<String, dynamic> j) => OrderItem(
    id: j['id'] as String,
    orderId: j['order'] as String,
    carId: j['car'] as String,
    priceMinor: j['priceMinor'] as int,
    discountBasisPoints: j['discountBasisPoints'] as int,
    carLabel: j['carLabel'] as String? ?? '',
    vin: j['vin'] as String? ?? '',
    deletedAt: _date(j['deletedAt']),
  );
}

class OrderPayment {
  const OrderPayment({
    required this.id,
    required this.orderId,
    required this.amountMinor,
    required this.date,
    this.method = PaymentMethod.bankTransfer,
    this.status = PaymentStatus.pending,
    this.comment = '',
    this.deletedAt,
  });
  final String id, orderId, comment;
  final int amountMinor;
  final DateTime date;
  final PaymentMethod method;
  final PaymentStatus status;
  final DateTime? deletedAt;
  Map<String, dynamic> toJson() => {
    'id': id,
    'order': orderId,
    'amountMinor': amountMinor,
    'date': date.toIso8601String(),
    'method': method.name,
    'status': status.name,
    'comment': comment,
    'deletedAt': deletedAt?.toIso8601String(),
  };
  factory OrderPayment.fromJson(Map<String, dynamic> j) => OrderPayment(
    id: j['id'] as String,
    orderId: j['order'] as String,
    amountMinor: j['amountMinor'] as int,
    date: DateTime.parse(j['date'] as String),
    method: PaymentMethod.values.byName(j['method'] as String),
    status: PaymentStatus.values.byName(j['status'] as String),
    comment: j['comment'] as String? ?? '',
    deletedAt: _date(j['deletedAt']),
  );
}

DateTime? _date(Object? value) =>
    value == null || value == '' ? null : DateTime.parse(value as String);

class OrderBundle {
  OrderBundle({
    required this.order,
    required List<OrderItem> items,
    required List<OrderPayment> payments,
  }) : items = List.unmodifiable(items),
       payments = List.unmodifiable(payments);
  final SalesOrder order;

  /// Every related record, not the visible page of a paginated list.
  final List<OrderItem> items;
  final List<OrderPayment> payments;
}

class SalesChoice {
  const SalesChoice(this.id, this.label, {this.detail = '', this.priceMinor});
  final String id, label, detail;
  final int? priceMinor;
}

class SalesOptions {
  const SalesOptions({
    this.customers = const [],
    this.managers = const [],
    this.cars = const [],
  });
  final List<SalesChoice> customers, managers, cars;
}
