import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/models/order_query.dart';
import 'package:calc_web/models/page_result.dart';
import 'package:calc_web/models/sales_order.dart';
import 'package:calc_web/state/orders_notifier.dart';
import 'package:calc_web/state/list_notifier.dart';
import 'package:calc_web/repositories/sales_repository.dart';
import 'support.dart';

void main() {
  test(
    'orders distinguish loading, empty, error and a successful retry',
    () async {
      final repo = TestSalesRepository()..empty = true;
      final n = OrdersNotifier(repo);
      addTearDown(n.dispose);
      final statuses = <LoadStatus>[];
      n.addListener(() => statuses.add(n.status));
      await n.load(const OrderQuery());
      expect(statuses.first, LoadStatus.loading);
      expect(n.status, LoadStatus.success);
      expect(n.result.items, isEmpty);
      repo.fail = true;
      await n.load(const OrderQuery());
      expect(n.status, LoadStatus.error);
      repo.fail = false;
      repo.empty = false;
      await n.load(const OrderQuery());
      expect(n.status, LoadStatus.success);
      expect(n.result.items, hasLength(1));
    },
  );
  test('late result never overwrites the current query', () async {
    final repo = TestSalesRepository();
    final old = Completer<PageResult<SalesOrder>>();
    repo.findOverride = (q) async => q.search == 'old'
        ? old.future
        : PageResult(items: [], page: 1, size: 10, total: 0);
    final n = OrdersNotifier(repo);
    addTearDown(n.dispose);
    final pending = n.load(const OrderQuery(search: 'old'));
    await n.load(const OrderQuery(search: 'new'));
    old.complete(PageResult(items: [repo.order], page: 1, size: 10, total: 1));
    await pending;
    expect(n.result.items, isEmpty);
  });
  test('invalid date range never reaches the repository', () async {
    final repo = TestSalesRepository();
    final n = OrdersNotifier(repo);
    addTearDown(n.dispose);
    await n.load(
      const OrderQuery(dateFrom: '2026-12-31', dateTo: '2026-01-01'),
    );
    expect(n.status, LoadStatus.error);
    expect(repo.queries, isEmpty);
  });
  test('disconnected port never pretends to save a record', () async {
    final repo = DisconnectedSalesRepository();
    expect(repo.isConnected, false);
    await expectLater(
      repo.findOrders(const OrderQuery()),
      throwsA(isA<SalesNotConnected>()),
    );
    await expectLater(
      repo.saveOrder(TestSalesRepository().order),
      throwsA(isA<SalesNotConnected>()),
    );
  });
}
