import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';
import 'package:calc_web/auto_catalog_app.dart';
import 'package:calc_web/auth/role.dart';
import 'package:calc_web/core/api_exceptions.dart';
import 'package:calc_web/models/page_result.dart';
import 'package:calc_web/models/car.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/data/seed_data.dart';
import 'package:calc_web/repositories/car_repository.dart';
import 'package:calc_web/models/sales_order.dart';
import 'package:calc_web/models/dealership_profile.dart';
import 'package:calc_web/repositories/in_memory_car_repository.dart';
import 'package:calc_web/repositories/in_memory_manufacturer_repository.dart';
import 'package:calc_web/repositories/sales_repository.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/state/auth_notifier.dart';
import 'package:calc_web/widgets/forms/form_exit_guard.dart';
import 'package:calc_web/services/quote_pdf_exporter.dart';
import 'package:calc_web/widgets/forms/sales_choice_field.dart';
import '../auth/auth_redirect_test.dart' show RedirectAuthApi;
import 'support.dart';

Future<GoRouter> launchFinal(
  WidgetTester t,
  String path, {
  AppRole role = AppRole.manager,
  SalesRepository? sales,
  double width = 1280,
  bool settle = true,
  CarRepository? cars,
  QuotePdfExporter? pdfExporter,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 1100);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final api = RedirectAuthApi()..role = role;
  final auth = AuthNotifier(await SharedPreferences.getInstance(), api);
  await auth.login('fixture@example.test', 'TestPassword123!');
  final router = createRouter(initialLocation: path, auth: auth);
  addTearDown(router.dispose);
  await t.pumpWidget(
    AutoCatalogApp(
      router: router,
      auth: auth,
      sales: sales,
      pdfExporter: pdfExporter,
      cars: cars ?? InMemoryCarRepository(delay: Duration.zero),
      manufacturers: InMemoryManufacturerRepository(delay: Duration.zero),
    ),
  );
  if (settle) {
    await t.pumpAndSettle();
  } else {
    await t.pump();
  }
  return router;
}

Future<void> choose(WidgetTester t, String label, String option) async {
  final choice = find.ancestor(
    of: find.text(label),
    matching: find.byType(SalesChoiceField),
  );
  final field = choice.evaluate().isEmpty
      ? find.text(label)
      : find.descendant(of: choice, matching: find.byType(InkWell)).first;
  await t.ensureVisible(field);
  await t.tap(field);
  await t.pumpAndSettle();
  await t.tap(find.text(option).last);
  await t.pumpAndSettle();
}

class RejectingSales extends TestSalesRepository {
  final barrier = Completer<SalesOrder>();
  bool hold = false;
  @override
  Future<SalesOrder> saveOrder(SalesOrder value) {
    saves++;
    return hold
        ? barrier.future
        : Future.error(ValidationException({'number': 'Номер уже занят'}));
  }
}

class PendingOverviewCars extends InMemoryCarRepository {
  final barrier = Completer<PageResult<Car>>();
  @override
  Future<PageResult<Car>> find(CarQuery query) => barrier.future;
}

class AccountAndContactSales extends TestSalesRepository {
  List<String> deleted = [];
  CustomerContact? contact;
  @override
  Future<BatchDeleteResult> deleteAccounts(List<String> ids) async {
    deleted = ids;
    return BatchDeleteResult(ids, {});
  }

  @override
  Future<CustomerContact?> loadOwnContact() async => contact;
  @override
  Future<void> saveOwnContact(CustomerContact value) async {
    contact = value;
  }
}

void main() {
  tearDown(() {
    FormExitGuard.active = null;
  });
  testWidgets(
    'administrator can select accounts and confirm recoverable bulk deletion',
    (t) async {
      final repo = AccountAndContactSales();
      await launchFinal(
        t,
        '/admin/users',
        role: AppRole.administrator,
        sales: repo,
      );
      await t.tap(find.byType(CheckboxListTile));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Удалить выбранных (1)'));
      await t.tap(find.text('Удалить выбранных (1)'));
      await t.pumpAndSettle();
      await t.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Удалить'),
        ),
      );
      await t.pumpAndSettle();
      expect(repo.deleted, ['account_fixture']);
    },
  );
  testWidgets('new customer can fill and save their own contact profile', (
    t,
  ) async {
    final repo = AccountAndContactSales();
    await launchFinal(
      t,
      '/cabinet/contacts',
      role: AppRole.customer,
      sales: repo,
    );
    expect(find.text('Контактные данные недоступны'), findsNothing);
    for (final entry in {
      'Фамилия *': 'Тестов',
      'Имя *': 'Иван',
      'Телефон *': '+79991234567',
    }.entries) {
      final field = find.widgetWithText(TextFormField, entry.key);
      await t.ensureVisible(field);
      await t.enterText(field, entry.value);
    }
    await t.ensureVisible(find.text('Сохранить'));
    await t.pumpAndSettle();
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    expect(repo.contact?.lastName, 'Тестов');
    expect(repo.contact?.id, '');
  });
  testWidgets('disconnected orders show a truthful connection state', (
    t,
  ) async {
    await launchFinal(t, '/orders');
    expect(find.text('Заказы готовятся к подключению'), findsOneWidget);
    expect(find.text('Заказы не найдены'), findsNothing);
    await t.tap(find.text('Новый заказ'));
    await t.pumpAndSettle();
    expect(find.text('Форма подготовлена'), findsOneWidget);
    expect(find.text('Сохранить'), findsNothing);
    await t.ensureVisible(find.text('Проверить поля'));
    await t.tap(find.text('Проверить поля'));
    await t.pumpAndSettle();
    expect(find.text('Выберите существующую запись'), findsNWidgets(2));
  });
  testWidgets('orders show loading until the repository completes', (t) async {
    final repo = TestSalesRepository(),
        barrier = Completer<PageResult<SalesOrder>>();
    repo.findOverride = (_) => barrier.future;
    await launchFinal(t, '/orders', sales: repo, settle: false);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    barrier.complete(PageResult(items: [], page: 1, size: 10, total: 0));
    await t.pumpAndSettle();
    expect(find.text('Заказы не найдены'), findsOneWidget);
  });
  testWidgets('orders show error and recover through retry', (t) async {
    final repo = TestSalesRepository()..fail = true;
    await launchFinal(t, '/orders', sales: repo);
    expect(find.text('Не удалось загрузить заказы'), findsOneWidget);
    repo.fail = false;
    await t.ensureVisible(find.text('Повторить'));
    await t.tap(find.text('Повторить'));
    await t.pumpAndSettle();
    expect(find.text(repo.order.number), findsOneWidget);
    expect(find.text('Не удалось загрузить заказы'), findsNothing);
  });
  testWidgets('shared order URL is forwarded intact to the repository', (
    t,
  ) async {
    final repo = TestSalesRepository();
    final router = await launchFinal(
      t,
      '/orders?search=АС&status=agreed&customer=customer_fixture&manager=manager_fixture&'
      'dateFrom=2026-01-01&dateTo=2026-12-31&sort=number&page=2&pageSize=25',
      sales: repo,
    );
    final query = repo.queries.single;
    expect(query.search, 'АС');
    expect(query.customerId, 'customer_fixture');
    expect(query.status, OrderStatus.agreed);
    expect(query.managerId, 'manager_fixture');
    expect(query.pageSize, 25);
    expect(query.page, 2);
    expect(
      router.routeInformationProvider.value.uri.queryParameters['dateTo'],
      '2026-12-31',
    );
  });
  testWidgets('customer sees totals but no financial mutation actions', (
    t,
  ) async {
    await launchFinal(
      t,
      '/my-orders/order_fixture_1',
      sales: TestSalesRepository(),
      role: AppRole.customer,
    );
    expect(find.text('2 825 000,00 ₽'), findsOneWidget);
    expect(find.text('Добавить автомобиль'), findsNothing);
    expect(find.text('Добавить оплату'), findsNothing);
    expect(find.text('Изменить статус'), findsNothing);
    expect(find.text('Удалить навсегда'), findsNothing);
  });
  testWidgets('manager item form validates discount and money beside fields', (
    t,
  ) async {
    await launchFinal(
      t,
      '/orders/order_fixture_1/items/new',
      sales: TestSalesRepository(),
    );
    await choose(t, 'Автомобиль и VIN *', 'BMW 320i · WBAAA000000000001');
    await t.enterText(find.byKey(const ValueKey('order-field-discount')), '11');
    await t.ensureVisible(find.text('Сохранить'));
    await t.tap(find.text('Сохранить'));
    await t.pumpAndSettle();
    expect(find.text('Допустимо от 0 до 10%'), findsOneWidget);
  });
  testWidgets(
    'server field error preserves input and duplicate submit is blocked',
    (t) async {
      final repo = RejectingSales();
      await launchFinal(t, '/orders/new', sales: repo);
      await t.enterText(
        find.byKey(const ValueKey('order-field-number')),
        'АС-2026-777',
      );
      await choose(t, 'Клиент *', 'Иван Тестов');
      await choose(t, 'Ответственный менеджер *', 'Анна Менеджер');
      await t.ensureVisible(find.byKey(const ValueKey('order-add-car')));
      await t.tap(find.byKey(const ValueKey('order-add-car')));
      await t.pumpAndSettle();
      await t.tap(find.text('BMW 320i · WBAAA000000000001').last);
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Сохранить'));
      await t.tap(find.text('Сохранить'));
      await t.pumpAndSettle();
      expect(find.text('Номер уже занят'), findsOneWidget);
      final field = find.descendant(
        of: find.byKey(const ValueKey('order-field-number')),
        matching: find.byType(EditableText),
      );
      expect(t.widget<EditableText>(field).controller.text, 'АС-2026-777');
      await t.ensureVisible(find.byKey(const ValueKey('order-field-number')));
      await t.enterText(
        find.byKey(const ValueKey('order-field-number')),
        'АС-2026-778',
      );
      repo.hold = true;
      await t.ensureVisible(find.text('Сохранить'));
      await t.tap(find.text('Сохранить'));
      await t.pump();
      await t
          .pump(); // Focus and semantics settle before the form becomes read-only.
      expect(find.text('Сохранение…'), findsOneWidget);
      expect(repo.saves, 2);
      repo.barrier.completeError(
        ValidationException({'number': 'Проверочная ошибка'}),
      );
      await t.pumpAndSettle();
    },
  );
  testWidgets(
    'quote calculates a real catalog selection and survives resizing',
    (t) async {
      await launchFinal(t, '/manager/quote');
      await t.tap(find.text('Выбрать автомобиль'));
      await t.pumpAndSettle();
      await t.tap(find.text('BMW 3 Series 320i').last);
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('quote-discount-1')), '10');
      await t.pumpAndSettle();
      expect(find.text('3 825 000,00 ₽'), findsWidgets);
      t.view.physicalSize = const Size(360, 1100);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final discount = find.descendant(
        of: find.byKey(const ValueKey('quote-discount-1')),
        matching: find.byType(EditableText),
      );
      expect(t.widget<EditableText>(discount).controller.text, '10');
    },
  );
  testWidgets('leaving an unsaved order requires a choice', (t) async {
    final router = await launchFinal(
      t,
      '/orders/new',
      sales: TestSalesRepository(),
    );
    await t.enterText(
      find.byKey(const ValueKey('order-field-number')),
      'АС-NEW',
    );
    router.go('/orders');
    await t.pumpAndSettle();
    expect(find.text('Несохранённые изменения'), findsOneWidget);
    await t.tap(find.text('Остаться'));
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/orders/new');
  });
  testWidgets('customer cannot edit reference records', (t) async {
    await launchFinal(t, '/categories', role: AppRole.customer);
    expect(find.byTooltip('Редактировать'), findsNothing);
    expect(find.text('Добавить запись'), findsNothing);
    expect(find.byTooltip('Просмотр'), findsWidgets);
  });
  testWidgets(
    'admin overview loads metrics instead of showing unknown zeroes',
    (t) async {
      final cars = PendingOverviewCars();
      await launchFinal(
        t,
        '/admin',
        role: AppRole.administrator,
        cars: cars,
        settle: false,
      );
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.text('Автомобилей: 0'), findsNothing);
      expect(find.text('Автомобилей: 30'), findsNothing);
      cars.barrier.complete(
        PageResult(items: [seedCars.first], page: 1, size: 50, total: 1),
      );
      await t.pumpAndSettle();
      expect(find.text('Автомобилей: 1'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
    },
  );
  for (final width in [360.0, 768.0, 1280.0, 1920.0]) {
    for (final route in [
      ('/orders', AppRole.manager),
      ('/orders/order_fixture_1', AppRole.manager),
      ('/orders/new', AppRole.manager),
      ('/orders/order_fixture_1/items/new', AppRole.manager),
      ('/orders/order_fixture_1/payments/new', AppRole.manager),
      ('/manager/quote', AppRole.manager),
      ('/admin', AppRole.administrator),
      ('/admin/users/new', AppRole.administrator),
      ('/admin/users', AppRole.administrator),
      ('/admin/users/account_fixture/edit', AppRole.administrator),
      ('/cabinet/contacts', AppRole.customer),
      ('/my-orders/order_fixture_1', AppRole.customer),
    ]) {
      testWidgets('final responsive ${route.$1} at $width', (t) async {
        final repo = TestSalesRepository();
        if (route.$1.contains('/payments/')) {
          final o = repo.order;
          repo.order = SalesOrder(
            id: o.id,
            number: o.number,
            customerId: o.customerId,
            managerId: o.managerId,
            date: o.date,
            customerName: o.customerName,
            managerName: o.managerName,
            status: OrderStatus.agreed,
          );
        }
        await launchFinal(
          t,
          route.$1,
          role: route.$2,
          sales: repo,
          width: width,
        );
        expect(t.takeException(), isNull);
      });
    }
  }
}
