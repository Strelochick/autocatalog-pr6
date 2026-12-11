import '../core/api_client.dart';
import '../core/api_exceptions.dart';
import '../models/order_query.dart';
import '../models/page_result.dart';
import '../models/sales_order.dart';
import 'sales_repository.dart';

/// Uses the existing AutoCatalog service; no browser-only order persistence.
class ApiSalesRepository extends DisconnectedSalesRepository {
  ApiSalesRepository(this.client);
  final ApiClient client;
  @override
  bool get isConnected => true;
  @override
  bool get supportsAccounts => false;
  @override
  bool get supportsContacts => false;
  @override
  Future<PageResult<SalesOrder>> findOrders(OrderQuery query) async {
    final result =
        await client.read('sales/orders', query: query.toUri().queryParameters)
            as Map;
    return PageResult(
      items: (result['items'] as List)
          .cast<Map<String, dynamic>>()
          .map(SalesOrder.fromJson)
          .toList(),
      page: result['page'] as int,
      size: result['size'] as int,
      total: result['total'] as int,
    );
  }

  @override
  Future<OrderBundle?> loadOrder(String id, {required bool mine}) async {
    Map<String, dynamic> result;
    try {
      result = await client.read('sales/orders/$id') as Map<String, dynamic>;
    } on NotFoundException {
      return null;
    }
    return OrderBundle(
      order: SalesOrder.fromJson(result['order'] as Map<String, dynamic>),
      items: (result['items'] as List)
          .cast<Map<String, dynamic>>()
          .map(OrderItem.fromJson)
          .toList(),
      payments: (result['payments'] as List)
          .cast<Map<String, dynamic>>()
          .map(OrderPayment.fromJson)
          .toList(),
    );
  }

  @override
  Future<SalesOptions> loadOptions() async {
    final result = await client.read('sales/options') as Map;
    List<SalesChoice> choices(String kind) => (result[kind] as List)
        .cast<Map<String, dynamic>>()
        .map(
          (r) => SalesChoice(
            r['id'] as String,
            r['label'] as String,
            detail: r['detail'] as String? ?? '',
            priceMinor: r['priceMinor'] as int?,
          ),
        )
        .toList();
    return SalesOptions(
      customers: choices('customers'),
      managers: choices('managers'),
      cars: choices('cars'),
    );
  }

  @override
  Future<SalesOrder> saveOrder(SalesOrder order) async => SalesOrder.fromJson(
    await client.request(
          order.id.isEmpty ? 'POST' : 'PUT',
          order.id.isEmpty ? 'sales/orders' : 'sales/orders/${order.id}',
          data: order.toJson(),
        )
        as Map<String, dynamic>,
  );
  @override
  Future<SalesOrder> createOrderWithItems(
    SalesOrder order,
    List<OrderItem> items,
  ) async => SalesOrder.fromJson(
    await client.request(
          'POST',
          'sales/orders',
          data: {
            ...order.toJson(),
            'items': items.map((i) => i.toJson()).toList(),
          },
        )
        as Map<String, dynamic>,
  );
  @override
  Future<OrderItem> saveItem(OrderItem item) async => OrderItem.fromJson(
    await client.request(
          item.id.isEmpty ? 'POST' : 'PUT',
          item.id.isEmpty ? 'sales/items' : 'sales/items/${item.id}',
          data: item.toJson(),
        )
        as Map<String, dynamic>,
  );
  @override
  Future<OrderPayment> savePayment(OrderPayment payment) async =>
      OrderPayment.fromJson(
        await client.request(
              payment.id.isEmpty ? 'POST' : 'PUT',
              payment.id.isEmpty
                  ? 'sales/payments'
                  : 'sales/payments/${payment.id}',
              data: payment.toJson(),
            )
            as Map<String, dynamic>,
      );
  @override
  Future<void> changeStatus(String id, OrderStatus status) async {
    await client.request(
      'POST',
      'sales/orders/$id/status',
      data: {'status': status.name},
    );
  }

  String _kind(SalesRecordKind kind) => switch (kind) {
    SalesRecordKind.order => 'orders',
    SalesRecordKind.item => 'items',
    SalesRecordKind.payment => 'payments',
    SalesRecordKind.account => throw UnsupportedError(
      'Управление пользователями пока не подключено.',
    ),
  };
  @override
  Future<void> delete(
    SalesRecordKind kind,
    String id, {
    bool permanently = false,
  }) async {
    await client.request(
      'DELETE',
      'sales/${_kind(kind)}/$id',
      query: permanently ? {'hard': true} : null,
    );
  }

  @override
  Future<void> restore(SalesRecordKind kind, String id) async {
    await client.request('POST', 'sales/${_kind(kind)}/$id/restore');
  }

  @override
  Future<BatchDeleteResult> deleteOrders(List<String> ids) async {
    final result =
        await client.request(
              'POST',
              'sales/orders/bulk-delete',
              data: {'ids': ids},
            )
            as Map;
    return BatchDeleteResult(
      (result['processed'] as List).cast<String>(),
      Map<String, String>.from(result['rejected'] as Map),
    );
  }
}
