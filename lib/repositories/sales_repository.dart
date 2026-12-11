import '../models/order_query.dart';
import '../models/page_result.dart';
import '../models/sales_order.dart';
import '../models/dealership_profile.dart';
import '../auth/role.dart';

class SalesNotConnected implements Exception {
  const SalesNotConnected();
  @override
  String toString() => 'Хранилище заказов ещё не подключено.';
}

enum SalesRecordKind { order, item, payment, account }

class BatchDeleteResult {
  const BatchDeleteResult(this.processed, this.rejected);
  final List<String> processed;
  final Map<String, String> rejected;
}

/// Frontend port: no endpoint, PB ID or authorization protocol is invented.
/// The later adapter enforces ownership and loads all order items and payments.
abstract class SalesRepository {
  bool get isConnected;
  bool get supportsAccounts => isConnected;
  bool get supportsContacts => isConnected;
  Future<PageResult<SalesOrder>> findOrders(OrderQuery query);
  Future<OrderBundle?> loadOrder(String id, {required bool mine});
  Future<SalesOptions> loadOptions();
  Future<SalesOrder> saveOrder(SalesOrder order);
  Future<SalesOrder> createOrderWithItems(
    SalesOrder order,
    List<OrderItem> items,
  ) async {
    final saved = await saveOrder(order);
    for (final item in items) {
      await saveItem(
        OrderItem(
          id: '',
          orderId: saved.id,
          carId: item.carId,
          priceMinor: item.priceMinor,
          discountBasisPoints: item.discountBasisPoints,
        ),
      );
    }
    return saved;
  }

  Future<OrderItem> saveItem(OrderItem item);
  Future<OrderPayment> savePayment(OrderPayment payment);
  Future<void> changeStatus(String id, OrderStatus status);
  Future<void> delete(
    SalesRecordKind kind,
    String id, {
    bool permanently = false,
  });
  Future<void> restore(SalesRecordKind kind, String id);
  Future<BatchDeleteResult> deleteOrders(List<String> ids);
  Future<ManagedAccount?> loadAccount(String id);
  Future<void> saveAccount(AccountEdit edit);
  Future<CustomerContact?> loadOwnContact();
  Future<void> saveOwnContact(CustomerContact contact);
  Future<PageResult<ManagedAccount>> findAccounts({
    required String search,
    required int page,
    required bool includeDeleted,
    AppRole? role,
    int pageSize = 10,
  });
  Future<BatchDeleteResult> deleteAccounts(List<String> ids);
}

/// Explicit disconnected state, not an in-memory replacement for server CRUD.
class DisconnectedSalesRepository extends SalesRepository {
  @override
  bool get isConnected => false;
  Future<T> _unavailable<T>() => Future.error(const SalesNotConnected());
  @override
  Future<PageResult<SalesOrder>> findOrders(OrderQuery query) => _unavailable();
  @override
  Future<OrderBundle?> loadOrder(String id, {required bool mine}) =>
      _unavailable();
  @override
  Future<SalesOptions> loadOptions() => _unavailable();
  @override
  Future<SalesOrder> saveOrder(SalesOrder order) => _unavailable();
  @override
  Future<OrderItem> saveItem(OrderItem item) => _unavailable();
  @override
  Future<OrderPayment> savePayment(OrderPayment payment) => _unavailable();
  @override
  Future<void> changeStatus(String id, OrderStatus status) => _unavailable();
  @override
  Future<void> delete(
    SalesRecordKind kind,
    String id, {
    bool permanently = false,
  }) => _unavailable();
  @override
  Future<void> restore(SalesRecordKind kind, String id) => _unavailable();
  @override
  Future<BatchDeleteResult> deleteOrders(List<String> ids) => _unavailable();
  @override
  Future<ManagedAccount?> loadAccount(String id) => _unavailable();
  @override
  Future<void> saveAccount(AccountEdit edit) => _unavailable();
  @override
  Future<CustomerContact?> loadOwnContact() => _unavailable();
  @override
  Future<void> saveOwnContact(CustomerContact contact) => _unavailable();
  @override
  Future<PageResult<ManagedAccount>> findAccounts({
    required String search,
    required int page,
    required bool includeDeleted,
    AppRole? role,
    int pageSize = 10,
  }) => _unavailable();
  @override
  Future<BatchDeleteResult> deleteAccounts(List<String> ids) => _unavailable();
}
