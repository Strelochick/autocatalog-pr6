import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/core/api_client.dart';
import 'package:calc_web/core/api_exceptions.dart';
import 'package:calc_web/models/order_query.dart';
import 'package:calc_web/models/sales_order.dart';
import 'package:calc_web/repositories/api_sales_repository.dart';
import 'api_catalog_repository_test.dart' show RepositoryAdapter, response;

void main() {
  final order = SalesOrder(
    id: '',
    number: 'AC-TEST',
    customerId: '12',
    managerId: '2',
    date: DateTime(2026, 12, 10),
  );
  test(
    'sales queries are forwarded to server rather than filtered locally',
    () async {
      final adapter = RepositoryAdapter(
        (r) async =>
            response({'items': [], 'page': 2, 'size': 25, 'total': 30}),
      );
      final client = ApiClient(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: 'http://example.test/api',
      );
      addTearDown(client.close);
      final result = await ApiSalesRepository(client).findOrders(
        const OrderQuery(
          search: 'AC-',
          customerId: '12',
          managerId: '2',
          status: OrderStatus.draft,
          page: 2,
          pageSize: 25,
        ),
      );
      expect(result.total, 30);
      expect(adapter.requests.single.path, 'sales/orders');
      expect(
        adapter.requests.single.queryParameters,
        containsPair('customer', '12'),
      );
      expect(
        adapter.requests.single.queryParameters,
        containsPair('manager', '2'),
      );
      expect(
        adapter.requests.single.queryParameters,
        containsPair('status', 'draft'),
      );
      expect(
        adapter.requests.single.queryParameters,
        containsPair('search', 'AC-'),
      );
    },
  );
  test('order and its items use exactly one non-retried write', () async {
    final adapter = RepositoryAdapter(
      (r) async =>
          response({...order.toJson(), 'id': 'server-generated-id'}, 201),
    );
    final client = ApiClient(
      dio: Dio()..httpClientAdapter = adapter,
      baseUrl: 'http://example.test/api',
    );
    addTearDown(client.close);
    final saved = await ApiSalesRepository(client)
        .createOrderWithItems(order, const [
          OrderItem(
            id: '',
            orderId: '',
            carId: '1',
            priceMinor: 425000000,
            discountBasisPoints: 1000,
          ),
        ]);
    expect(saved.id, 'server-generated-id');
    expect(adapter.requests.length, 1);
    expect(adapter.requests.single.method, 'POST');
    final data = adapter.requests.single.data as Map;
    expect((data['items'] as List).single['car'], '1');
    expect((data['items'] as List).single['discountBasisPoints'], 1000);
  });
  test('options decode real choice details and catalog price', () async {
    final adapter = RepositoryAdapter(
      (r) async => response({
        'customers': [
          {'id': '12', 'label': 'Клиент', 'detail': 'client@example.test'},
        ],
        'managers': [
          {'id': '2', 'label': 'Менеджер', 'detail': 'manager@example.test'},
        ],
        'cars': [
          {
            'id': '1',
            'label': 'BMW 320i',
            'detail': 'VIN: WBAAA000000000001',
            'priceMinor': 425000000,
          },
        ],
      }),
    );
    final client = ApiClient(
      dio: Dio()..httpClientAdapter = adapter,
      baseUrl: 'http://example.test/api',
    );
    addTearDown(client.close);
    final options = await ApiSalesRepository(client).loadOptions();
    expect(options.cars.single.priceMinor, 425000000);
    expect(options.customers.single.detail, 'client@example.test');
  });
  test(
    'missing or unowned order returns null and is never fabricated',
    () async {
      final adapter = RepositoryAdapter(
        (r) async => response({'message': 'Заказ не найден'}, 404),
      );
      final client = ApiClient(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: 'http://example.test/api',
      );
      addTearDown(client.close);
      expect(
        await ApiSalesRepository(client).loadOrder('hidden', mine: true),
        isNull,
      );
    },
  );
  test(
    'order validation errors reach corresponding form fields without retry',
    () async {
      final adapter = RepositoryAdapter(
        (r) async => response({
          'message': 'Проверьте поля',
          'errors': {'customer': 'Клиент удалён'},
        }, 422),
      );
      final client = ApiClient(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: 'http://example.test/api',
      );
      addTearDown(client.close);
      await expectLater(
        ApiSalesRepository(client).saveOrder(order),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.errors['customer'],
            'customer',
            'Клиент удалён',
          ),
        ),
      );
      expect(adapter.requests.length, 1);
    },
  );
}
