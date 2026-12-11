import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/auth/role.dart';
import 'package:calc_web/models/sales_order.dart';
import 'package:calc_web/widgets/forms/form_exit_guard.dart';
import 'support.dart';
import 'widgets_test.dart' show launchFinal, choose;

class CapturingOrderSales extends TestSalesRepository {
  SalesOrder? created;
  List<OrderItem>? initialItems;
  @override
  Future<SalesOrder> createOrderWithItems(
    SalesOrder order,
    List<OrderItem> items,
  ) async {
    saves++;
    created = order;
    initialItems = items;
    return SalesOrder(
      id: 'order_fixture_1',
      number: order.number,
      customerId: order.customerId,
      managerId: order.managerId,
      date: order.date,
    );
  }
}

Future<void> addOrderCar(WidgetTester t) async {
  await t.ensureVisible(find.byKey(const ValueKey('order-add-car')));
  await t.tap(find.byKey(const ValueKey('order-add-car')));
  await t.pumpAndSettle();
  await t.tap(find.text('BMW 320i · WBAAA000000000001').last);
  await t.pumpAndSettle();
}

void main() {
  tearDown(() => FormExitGuard.active = null);
  testWidgets(
    'new order selects real client and manager, contains car and discounted total',
    (t) async {
      final repo = CapturingOrderSales();
      final router = await launchFinal(t, '/orders/new', sales: repo);
      expect(find.text('1. Клиент и ответственный менеджер'), findsOneWidget);
      expect(find.text('Анна Менеджер'), findsOneWidget);
      await choose(t, 'Клиент *', 'Иван Тестов');
      await addOrderCar(t);
      await t.enterText(
        find.byKey(const ValueKey('order-draft-discount-car_fixture')),
        '10',
      );
      await t.pumpAndSettle();
      expect(find.text('Итого: 3 825 000,00 ₽'), findsOneWidget);
      await t.ensureVisible(find.text('Сохранить'));
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(repo.saves, 1);
      expect(repo.created!.number, startsWith('AC-'));
      expect(repo.initialItems!.single.discountBasisPoints, 1000);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/orders/order_fixture_1',
      );
    },
  );
  testWidgets(
    'order cannot save without a car and search has a clear empty result',
    (t) async {
      final repo = CapturingOrderSales();
      await launchFinal(t, '/orders/new', sales: repo);
      await choose(t, 'Клиент *', 'Иван Тестов');
      await t.ensureVisible(find.text('Сохранить'));
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(find.text('Добавьте хотя бы один автомобиль'), findsOneWidget);
      expect(repo.saves, 0);
      await t.ensureVisible(find.text('Клиент *'));
      await t.tap(find.text('Клиент *'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'НикогоНет');
      await t.pumpAndSettle();
      expect(find.text('Ничего не найдено'), findsOneWidget);
    },
  );
  testWidgets(
    'car detail exposes credit calculator to customer with selected car',
    (t) async {
      final router = await launchFinal(t, '/cars/1', role: AppRole.customer);
      await t.tap(find.text('Рассчитать кредит'));
      await t.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/car-loan');
      expect(find.textContaining('BMW 3 Series 320i · VIN:'), findsOneWidget);
      final price = t.widget<TextFormField>(
        find.byKey(const ValueKey('loan-price')),
      );
      expect(price.controller!.text, '4250000.00');
    },
  );
  testWidgets(
    'loan calculates payments and clears obsolete results after editing',
    (t) async {
      await launchFinal(t, '/car-loan', role: AppRole.customer);
      await t.enterText(find.byKey(const ValueKey('loan-price')), '100000');
      await t.enterText(find.byKey(const ValueKey('loan-down')), '20000');
      await t.enterText(find.byKey(const ValueKey('loan-rate')), '12');
      await t.enterText(find.byKey(const ValueKey('loan-months')), '1');
      await t.ensureVisible(find.text('Рассчитать кредит'));
      await t.tap(find.text('Рассчитать кредит'));
      await t.pumpAndSettle();
      expect(find.text('80 800,00 ₽'), findsWidgets);
      expect(find.text('800,00 ₽'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('loan-rate')), '0');
      await t.pumpAndSettle();
      expect(find.text('Результат расчёта'), findsNothing);
    },
  );
  testWidgets(
    'loan validation rejects overpayment, invalid rate and fractional term',
    (t) async {
      await launchFinal(t, '/car-loan');
      for (final pair in [
        ('price', '100'),
        ('down', '101'),
        ('rate', '101'),
        ('months', '1.5'),
      ]) {
        await t.enterText(find.byKey(ValueKey('loan-${pair.$1}')), pair.$2);
      }
      await t.tap(find.text('Рассчитать кредит'));
      await t.pumpAndSettle();
      expect(
        find.text('Взнос должен быть от 0 до стоимости автомобиля'),
        findsOneWidget,
      );
      expect(find.text('Укажите ставку от 0 до 100%'), findsOneWidget);
      expect(find.text('Целое число от 1 до 120 месяцев'), findsOneWidget);
    },
  );
  for (final width in [360.0, 768.0, 1280.0, 1920.0]) {
    testWidgets('order with car fits width $width', (t) async {
      await launchFinal(
        t,
        '/orders/new',
        sales: CapturingOrderSales(),
        width: width,
      );
      await addOrderCar(t);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.text('3. Проверьте заказ'));
      expect(t.takeException(), isNull);
    });
    testWidgets('car loan with result fits width $width', (t) async {
      await launchFinal(
        t,
        '/car-loan?car=1',
        role: AppRole.customer,
        width: width,
      );
      await t.ensureVisible(find.text('Рассчитать кредит'));
      await t.tap(find.text('Рассчитать кредит'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('График платежей'));
      expect(t.takeException(), isNull);
    });
  }
}
