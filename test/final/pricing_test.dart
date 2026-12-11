import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/services/order_pricing.dart';
import 'package:calc_web/models/sales_order.dart';
import 'package:calc_web/models/order_query.dart';
import 'package:calc_web/state/quote_notifier.dart';
import 'package:calc_web/data/seed_data.dart';
import 'package:calc_web/utils/validators.dart';

void main() {
  group('Exact decimal input', () {
    for (final pair in {
      '0': 0,
      '0,01': 1,
      '1.2': 120,
      '4 250 000,99': 425000099,
      '9999999999.99': 999999999999,
    }.entries) {
      test(pair.key, () => expect(MoneyInput.tryParse(pair.key), pair.value));
    }
    for (final value in [
      '-1',
      '1.001',
      'NaN',
      '1e7',
      '',
      '1,',
      '10000000000',
    ]) {
      test('rejects $value', () => expect(MoneyInput.tryParse(value), isNull));
    }
    test('formats kopeks without using floating point', () {
      expect(MoneyInput.format(425000099), '4 250 000,99 ₽');
      expect(MoneyInput.editable(5), '0.05');
    });
    test('fractional percent is represented as basis points', () {
      expect(MoneyInput.discount('1,25'), 125);
      expect(MoneyInput.discount('10.01'), isNull);
    });
  });
  group('Order totals', () {
    test('empty order has zero amounts', () {
      final t = OrderPricing.calculate([]);
      expect(
        [t.originalMinor, t.discountMinor, t.totalMinor, t.balanceMinor],
        [0, 0, 0, 0],
      );
    });
    test('discount and partial payment are exact', () {
      final t = OrderPricing.calculate(
        [const PricingLine(425000000, 1000)],
        [const PricingPayment(100000000)],
      );
      expect(t.discountMinor, 42500000);
      expect(t.totalMinor, 382500000);
      expect(t.balanceMinor, 282500000);
    });
    test('rounds half a kopek up separately per line', () {
      final t = OrderPricing.calculate([
        const PricingLine(5, 1000),
        const PricingLine(5, 1000),
      ]);
      expect(t.discountMinor, 2);
      expect(t.totalMinor, 8);
    });
    test('discount boundary zero and ten percent', () {
      expect(OrderPricing.line(const PricingLine(100, 0)).totalMinor, 100);
      expect(OrderPricing.line(const PricingLine(100, 1000)).totalMinor, 90);
    });
    test('invalid discount and price fail closed', () {
      for (final line in [
        const PricingLine(100, -1),
        const PricingLine(100, 1001),
        const PricingLine(0, 0),
        const PricingLine(MoneyInput.maxMinor + 1, 0),
      ]) {
        expect(() => OrderPricing.line(line), throwsArgumentError);
      }
    });
    test(
      'deleted positions and cancelled/pending payments do not participate',
      () {
        final t = OrderPricing.calculate(
          [
            const PricingLine(10000, 0),
            const PricingLine(90000, 0, deleted: true),
          ],
          [
            const PricingPayment(1000),
            const PricingPayment(2000, confirmed: false),
            const PricingPayment(3000, deleted: true),
          ],
        );
        expect(t.originalMinor, 10000);
        expect(t.paidMinor, 1000);
        expect(t.balanceMinor, 9000);
        expect(t.activeItems, 1);
      },
    );
    test('overpayment is explicit and balance is never negative', () {
      final t = OrderPricing.calculate(
        [const PricingLine(100, 0)],
        [const PricingPayment(200)],
      );
      expect(t.balanceMinor, 0);
      expect(t.overpaidMinor, 100);
    });
    test('maximum supported input remains exact', () {
      final t = OrderPricing.calculate([
        const PricingLine(MoneyInput.maxMinor, 1000),
      ]);
      expect(t.discountMinor, 100000000000);
      expect(t.totalMinor, 899999999999);
    });
    test('cannot agree without a car or complete an unpaid order', () {
      expect(
        OrderPricing.transitionError(
          OrderStatus.draft,
          OrderStatus.agreed,
          OrderPricing.calculate([]),
        ),
        isNotNull,
      );
      final unpaid = OrderPricing.calculate([const PricingLine(100, 0)]);
      expect(
        OrderPricing.transitionError(
          OrderStatus.agreed,
          OrderStatus.completed,
          unpaid,
        ),
        isNotNull,
      );
      final paid = OrderPricing.calculate(
        [const PricingLine(100, 0)],
        [const PricingPayment(100)],
      );
      expect(
        OrderPricing.transitionError(
          OrderStatus.agreed,
          OrderStatus.completed,
          paid,
        ),
        isNull,
      );
      expect(
        OrderPricing.transitionError(
          OrderStatus.completed,
          OrderStatus.draft,
          paid,
        ),
        isNotNull,
      );
    });
  });
  test(
    'order and related records retain string IDs and money in roundtrip',
    () {
      final o = SalesOrder(
        id: 'order_1',
        number: 'АС-2026-001',
        customerId: 'customer_1',
        managerId: 'manager_1',
        date: DateTime(2026, 12, 1),
      );
      final decoded = SalesOrder.fromJson(o.toJson());
      expect(decoded.id, 'order_1');
      expect(decoded.customerId, 'customer_1');
      final item = OrderItem.fromJson(
        const OrderItem(
          id: 'item_1',
          orderId: 'order_1',
          carId: 'car_1',
          priceMinor: 10101,
          discountBasisPoints: 125,
        ).toJson(),
      );
      expect(item.carId, 'car_1');
      expect(item.priceMinor, 10101);
      final payment = OrderPayment.fromJson(
        OrderPayment(
          id: 'payment_1',
          orderId: o.id,
          amountMinor: 999,
          date: DateTime(2026, 12, 2),
          status: PaymentStatus.confirmed,
        ).toJson(),
      );
      expect(payment.amountMinor, 999);
      expect(payment.status, PaymentStatus.confirmed);
      expect(
        () => SalesOrder.fromJson({...o.toJson(), 'id': 1}),
        throwsA(isA<TypeError>()),
      );
    },
  );
  test(
    'bundle calculation uses every active position and confirmed payment',
    () {
      final bundle = OrderBundle(
        order: SalesOrder(
          id: 'o',
          number: 'N-1',
          customerId: 'c',
          managerId: 'm',
          date: DateTime(2026),
        ),
        items: [
          const OrderItem(
            id: 'a',
            orderId: 'o',
            carId: 'car1',
            priceMinor: 100,
          ),
          const OrderItem(
            id: 'b',
            orderId: 'o',
            carId: 'car2',
            priceMinor: 200,
          ),
        ],
        payments: [
          OrderPayment(
            id: 'p',
            orderId: 'o',
            amountMinor: 50,
            date: DateTime(2026),
            status: PaymentStatus.cancelled,
          ),
        ],
      );
      expect(OrderPricing.bundle(bundle).totalMinor, 300);
      expect(OrderPricing.bundle(bundle).paidMinor, 0);
    },
  );
  test('order query restores every filter, sorting and pagination', () {
    final q = OrderQuery.fromUri(
      Uri.parse(
        '/orders?search=A%26B&status=agreed&'
        'customer=c1&manager=m1&dateFrom=2026-01-01&dateTo=2026-12-31&'
        'sort=number&page=2&pageSize=25&includeDeleted=true',
      ),
    );
    final restored = OrderQuery.fromUri(q.toUri());
    expect(restored.search, 'A&B');
    expect(restored.status, OrderStatus.agreed);
    expect(restored.customerId, 'c1');
    expect(restored.managerId, 'm1');
    expect(restored.dateFrom, '2026-01-01');
    expect(restored.dateTo, '2026-12-31');
    expect(restored.page, 2);
    expect(restored.pageSize, 25);
    expect(restored.sort, 'number');
    expect(restored.includeDeleted, true);
  });
  test(
    'query clamps invalid input and never trusts a customer owner in a shared URL',
    () {
      final q = OrderQuery.fromUri(
        Uri.parse(
          '/my-orders?customer=someone&status=bad&sort=bad&page=-1&pageSize=999&dateFrom=2026-02-31',
        ),
        mine: true,
      );
      expect(q.customerId, '');
      expect(q.status, isNull);
      expect(q.sort, '-date');
      expect(q.page, 1);
      expect(q.pageSize, 10);
      expect(q.dateFrom, '');
    },
  );
  test(
    'quote snapshots prices, prevents duplicate VIN instances and retains field errors',
    () {
      final quote = QuoteNotifier();
      addTearDown(quote.dispose);
      final car = seedCars.first;
      quote.add(car);
      final snapshot = quote.lines.single.snapshotMinor;
      expect(() => quote.add(car), throwsArgumentError);
      expect(quote.lines.single.snapshotMinor, snapshot);
      quote.edit(0, discount: '11');
      expect(quote.totals, isNull);
      expect(quote.canExport, false);
      quote.edit(0, discount: '10');
      expect(quote.canExport, true);
      expect(quote.exportText(), contains(car.vin));
      expect(quote.exportText(), contains('Не является сохранённым заказом'));
      quote.payment('9999999999.99');
      expect(quote.paymentError, isNotNull);
      expect(quote.canExport, false);
    },
  );
  test('phone validator enforces at most fifteen digits', () {
    expect(Validators.phone('+7 (999) 123-45-67'), isNull);
    expect(Validators.phone('1234567890123456'), isNotNull);
  });
}
