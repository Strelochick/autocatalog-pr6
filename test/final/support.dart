import 'package:calc_web/auth/role.dart';
import 'package:calc_web/models/dealership_profile.dart';
import 'package:calc_web/models/order_query.dart';
import 'package:calc_web/models/page_result.dart';
import 'package:calc_web/models/sales_order.dart';
import 'package:calc_web/repositories/sales_repository.dart';

/// Only used by unit/widget tests; no runtime import or local server imitation.
class TestSalesRepository extends DisconnectedSalesRepository {
  @override
  bool get isConnected => true;
  final queries = <OrderQuery>[];
  bool empty = false, fail = false, rejectSave = false;
  int saves = 0;
  Future<PageResult<SalesOrder>> Function(OrderQuery)? findOverride;
  SalesOrder order = SalesOrder(
    id: 'order_fixture_1',
    number: 'АС-2026-001',
    customerId: 'customer_fixture',
    managerId: 'manager_fixture',
    customerName: 'Иван Тестов',
    managerName: 'Анна Менеджер',
    date: DateTime(2026, 12, 1),
  );
  @override
  Future<PageResult<SalesOrder>> findOrders(OrderQuery query) async {
    queries.add(query);
    if (findOverride != null) return findOverride!(query);
    if (fail) throw Exception('Проверочная ошибка сети');
    return PageResult(
      items: empty ? [] : [order],
      page: query.page,
      size: query.pageSize,
      total: empty ? 0 : 30,
    );
  }

  @override
  Future<OrderBundle?> loadOrder(String id, {required bool mine}) async =>
      OrderBundle(
        order: order,
        items: [
          OrderItem(
            id: 'item_fixture',
            orderId: order.id,
            carId: 'car_fixture',
            carLabel: 'BMW 320i',
            vin: 'WBAAA000000000001',
            priceMinor: 425000000,
            discountBasisPoints: 1000,
          ),
        ],
        payments: [
          OrderPayment(
            id: 'payment_fixture',
            orderId: order.id,
            amountMinor: 100000000,
            date: DateTime(2026, 12, 2),
            status: PaymentStatus.confirmed,
          ),
        ],
      );
  @override
  Future<SalesOptions> loadOptions() async => const SalesOptions(
    customers: [SalesChoice('customer_fixture', 'Иван Тестов')],
    managers: [SalesChoice('manager_fixture', 'Анна Менеджер')],
    cars: [
      SalesChoice(
        'car_fixture',
        'BMW 320i · WBAAA000000000001',
        priceMinor: 425000000,
      ),
    ],
  );
  @override
  Future<SalesOrder> saveOrder(SalesOrder value) async {
    saves++;
    return value;
  }

  @override
  Future<PageResult<ManagedAccount>> findAccounts({
    required String search,
    required int page,
    required bool includeDeleted,
    AppRole? role,
    int pageSize = 10,
  }) async => PageResult(
    items: const [
      ManagedAccount(
        id: 'account_fixture',
        name: 'Тестовый клиент',
        email: 'fixture@example.test',
        role: AppRole.customer,
      ),
    ],
    page: page,
    size: pageSize,
    total: 1,
  );
  @override
  Future<ManagedAccount?> loadAccount(String id) async => ManagedAccount(
    id: id,
    name: 'Тестовый клиент',
    email: 'fixture@example.test',
    role: AppRole.customer,
  );
  @override
  Future<CustomerContact?> loadOwnContact() async => const CustomerContact(
    id: 'contact_fixture',
    firstName: 'Иван',
    lastName: 'Тестов',
    email: 'fixture@example.test',
    phone: '+79991234567',
  );
}
