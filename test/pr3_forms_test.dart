import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:calc_web/auto_catalog_app.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/repositories/persistent_catalog_repository.dart';
import 'package:calc_web/widgets/forms/multi_select_field.dart';

Future<(GoRouter, PersistentCatalogRepository)> openForm(
  WidgetTester t,
  String path, {
  double width = 1440,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = Size(width, 1100);
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  final router = createRouter(initialLocation: path),
      repo = PersistentCatalogRepository.memory();
  addTearDown(router.dispose);
  await t.pumpWidget(AutoCatalogApp(router: router, catalog: repo));
  await t.pumpAndSettle();
  return (router, repo);
}

Future<void> fill(WidgetTester t, String key, String text) async {
  final field = find.byKey(ValueKey(key));
  await t.ensureVisible(field);
  await t.enterText(field, text);
  await t.pump();
}

Future<void> choose<T>(WidgetTester t, String key, String label) async {
  final f = find.byWidgetPredicate(
    (w) =>
        w is DropdownButtonFormField<T> && w.key.toString().contains('$key:'),
  );
  FocusManager.instance.primaryFocus?.unfocus();
  await t.pumpAndSettle();
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
  await t.tap(find.text(label).last);
  await t.pumpAndSettle();
}

Future<void> submit(WidgetTester t, {bool edit = false}) async {
  final button = find.text(edit ? 'Сохранить изменения' : 'Создать');
  await t.ensureVisible(button);
  await t.tap(button);
  await t.pumpAndSettle();
}

Future<void> validCar(
  WidgetTester t, {
  String vin = 'WBAAA000000000999',
}) async {
  await fill(t, 'vin', vin);
  await fill(t, 'color', 'Синий');
  await choose<int>(t, 'bodyTypeId', 'Седан');
  await choose<int>(t, 'manufacturerId', 'BMW');
  await choose<int>(t, 'modelId', '3 Series 320i');
  await fill(t, 'engineVolume', '2.0');
  await fill(t, 'horsepower', '184');
  await fill(t, 'price', '5000000');
}

void main() {
  testWidgets('car detail refreshes after edit pushed from existing detail', (
    t,
  ) async {
    final (router, _) = await openForm(t, '/cars/1');
    router.push('/cars/1/edit');
    await t.pumpAndSettle();
    await fill(t, 'mileage', '321');
    await submit(t, edit: true);
    expect(router.routeInformationProvider.value.uri.path, '/cars/1');
    expect(find.text('Пробег: 321 км'), findsOneWidget);
  });
  testWidgets(
    'manufacturer detail refreshes after edit pushed from existing detail',
    (t) async {
      final (router, _) = await openForm(t, '/manufacturers/1');
      router.push('/manufacturers/1/edit');
      await t.pumpAndSettle();
      await fill(t, 'name', 'BMW обновлён');
      await submit(t, edit: true);
      expect(
        router.routeInformationProvider.value.uri.path,
        '/manufacturers/1',
      );
      expect(find.text('BMW обновлён'), findsOneWidget);
    },
  );
  for (final width in [360.0, 1920.0]) {
    for (final kind in [
      'cars',
      'manufacturers',
      'models',
      'categories',
      'customers',
    ]) {
      testWidgets('PR3 form adapts $kind $width', (t) async {
        await openForm(t, '/$kind/new', width: width);
        expect(find.byType(Form), findsOneWidget);
        expect(t.takeException(), isNull);
        await submit(t);
        expect(t.takeException(), isNull);
      });
    }
  }
  testWidgets(
    'car shows all required errors and numeric VIN errors under fields',
    (t) async {
      await openForm(t, '/cars/new');
      await fill(t, 'vin', 'IOQ');
      await fill(t, 'price', '-10');
      await submit(t);
      expect(find.text('VIN: 17 символов, без I, O, Q'), findsOneWidget);
      expect(find.text('Введите положительное число'), findsOneWidget);
      expect(
        find.text('Выберите существующую активную запись'),
        findsNWidgets(2),
      );
      expect(find.text('Обязательное поле'), findsWidgets);
    },
  );
  testWidgets('cascade model menu changes and resets incompatible selection', (
    t,
  ) async {
    await openForm(t, '/cars/new');
    await choose<int>(t, 'manufacturerId', 'BMW');
    await choose<int>(t, 'modelId', '3 Series 320i');
    await choose<int>(t, 'manufacturerId', 'Toyota');
    final model = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<int> &&
          w.key.toString().contains('modelId:'),
    );
    await t.ensureVisible(model);
    await t.tap(model);
    await t.pumpAndSettle();
    expect(find.text('Camry 2.5'), findsOneWidget);
    expect(find.text('3 Series 320i'), findsNothing);
    await t.tap(find.text('Camry 2.5'));
    await t.pumpAndSettle();
    expect(find.textContaining('Категории: Семейные'), findsOneWidget);
  });
  testWidgets('create a car through form then view details', (t) async {
    final (router, repo) = await openForm(t, '/cars/new');
    await validCar(t);
    await submit(t);
    expect(router.routeInformationProvider.value.uri.path, '/cars/31');
    expect(repo.byId('cars', 31)?['vin'], 'WBAAA000000000999');
    expect(find.textContaining('VIN: WBAAA000000000999'), findsOneWidget);
    expect(find.text('Несохранённые изменения'), findsNothing);
  });
  testWidgets('VIN duplicate shown in its field and input preserved', (
    t,
  ) async {
    final (_, repo) = await openForm(t, '/cars/new');
    await validCar(t, vin: repo.all('cars').first['vin'] as String);
    await submit(t);
    expect(
      find.text('Значение уже используется (включая удалённые записи)'),
      findsOneWidget,
    );
    expect(repo.all('cars').length, 30);
    expect(
      t
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const ValueKey('color')),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'Синий',
    );
  });
  testWidgets('unchanged VIN can be edited and no dirty prompt after saving', (
    t,
  ) async {
    final (router, repo) = await openForm(t, '/cars/1/edit');
    await fill(t, 'price', '4321000');
    await submit(t, edit: true);
    expect(repo.byId('cars', 1)?['price'], 4321000);
    expect(router.routeInformationProvider.value.uri.path, '/cars/1');
    router.go('/models');
    await t.pumpAndSettle();
    expect(find.text('Несохранённые изменения'), findsNothing);
  });
  testWidgets('multiple category chips participate in Form validation', (
    t,
  ) async {
    await openForm(t, '/models/new');
    await fill(t, 'name', 'Тестовая модель');
    await fill(t, 'productionStartYear', '2020');
    await choose<int>(t, 'manufacturerId', 'BMW');
    await submit(t);
    expect(find.text('Выберите хотя бы одну категорию'), findsOneWidget);
    final first = find.widgetWithText(FilterChip, 'Спортивные');
    await t.ensureVisible(first);
    await t.tap(first);
    await t.pump();
    await t.tap(find.widgetWithText(FilterChip, 'Семейные'));
    await t.pump();
    expect(t.widget<FilterChip>(first).selected, true);
    expect(find.byType(MultiSelectField<int>), findsOneWidget);
    await submit(t);
    expect(find.text('Выберите хотя бы одну категорию'), findsNothing);
  });
  testWidgets('customer nested license saved then removed with same form', (
    t,
  ) async {
    final (router, repo) = await openForm(t, '/customers/new');
    for (final e in {
      'firstName': 'Антон',
      'lastName': 'Примеров',
      'birthDate': '1990-01-01',
      'email': 'widget@example.test',
      'phone': '+7 900 111-22-33',
    }.entries) {
      await fill(t, e.key, e.value);
    }
    final toggle = find.byType(SwitchListTile);
    await t.ensureVisible(toggle);
    await t.tap(toggle);
    await t.pumpAndSettle();
    for (final e in {
      'license.number': 'DEMO-987654',
      'license.issueDate': '2015-01-01',
      'license.expiryDate': '2020-01-01',
    }.entries) {
      await fill(t, e.key, e.value);
    }
    final chip = find.widgetWithText(FilterChip, 'B');
    await t.ensureVisible(chip);
    await t.tap(chip);
    await t.pump();
    await submit(t);
    expect(router.routeInformationProvider.value.uri.path, '/customers/13');
    expect(find.text('Удостоверение: Истекло'), findsOneWidget);
    expect(repo.byId('customers', 13)?['driverLicense'], isNotNull);
    router.go('/customers/13/edit');
    await t.pumpAndSettle();
    await t.ensureVisible(find.byType(SwitchListTile));
    await t.tap(find.byType(SwitchListTile));
    await t.pumpAndSettle();
    await submit(t, edit: true);
    expect(repo.byId('customers', 13)?['driverLicense'], isNull);
  });
  testWidgets('duplicate customer email is inline', (t) async {
    await openForm(t, '/customers/new');
    for (final e in {
      'firstName': 'Антон',
      'lastName': 'Примеров',
      'birthDate': '1990-01-01',
      'email': ' DEMO@example.test ',
      'phone': '+7 900 111-22-33',
    }.entries) {
      await fill(t, e.key, e.value);
    }
    await submit(t);
    expect(
      find.text('Значение уже используется (включая удалённые записи)'),
      findsOneWidget,
    );
  });
  testWidgets('dirty menu navigation keeps input when continue selected', (
    t,
  ) async {
    final (router, _) = await openForm(t, '/categories/new');
    await fill(t, 'name', 'Несохранённая категория');
    await t.tap(find.text('Производители').first);
    await t.pumpAndSettle();
    expect(find.text('Несохранённые изменения'), findsOneWidget);
    await t.tap(find.text('Продолжить редактирование'));
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/categories/new');
    expect(
      t
          .widget<EditableText>(
            find.descendant(
              of: find.byKey(const ValueKey('name')),
              matching: find.byType(EditableText),
            ),
          )
          .controller
          .text,
      'Несохранённая категория',
    );
    router.go('/models');
    await t.pumpAndSettle();
    await t.tap(find.text('Покинуть страницу'));
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/models');
  });
  testWidgets('browser route event is guarded by onExit', (t) async {
    final (router, _) = await openForm(t, '/categories/new');
    await fill(t, 'name', 'Черновик');
    final routeEvent = router.routeInformationProvider.didPushRouteInformation(
      RouteInformation(uri: Uri.parse('/cars')),
    );
    await t.pumpAndSettle();
    expect(find.text('Несохранённые изменения'), findsOneWidget);
    await t.tap(find.text('Продолжить редактирование'));
    await t.pumpAndSettle();
    await routeEvent;
    expect(find.byKey(const ValueKey('name')), findsOneWidget);
  });
  testWidgets('clean form can leave without dialog and missing edit is safe', (
    t,
  ) async {
    final (router, _) = await openForm(t, '/categories/new');
    router.go('/models/999/edit');
    await t.pumpAndSettle();
    expect(find.text('Несохранённые изменения'), findsNothing);
    expect(find.text('Запись не найдена'), findsOneWidget);
  });
  for (final kind in ['models', 'categories', 'customers']) {
    testWidgets('new catalog cards on mobile and table on desktop $kind', (
      t,
    ) async {
      final (router, _) = await openForm(t, '/$kind', width: 360);
      expect(find.byType(DataTable), findsNothing);
      expect(t.takeException(), isNull);
      t.view.physicalSize = const Size(1920, 1100);
      await t.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
      expect(t.takeException(), isNull);
      router.go('/$kind/1');
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
