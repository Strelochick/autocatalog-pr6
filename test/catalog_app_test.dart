import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:calc_web/auto_catalog_app.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/repositories/in_memory_car_repository.dart';
import 'package:calc_web/repositories/in_memory_manufacturer_repository.dart';
import 'package:calc_web/state/car_list_notifier.dart';
import 'package:calc_web/state/list_notifier.dart';
import 'package:calc_web/widgets/entity_table.dart';
import 'package:calc_web/widgets/car_card.dart';
import 'package:calc_web/widgets/manufacturer_card.dart';
import 'package:go_router/go_router.dart';

Future<GoRouter> launch(
  WidgetTester tester,
  String path, {
  double width = 1440,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1100);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = createRouter(initialLocation: path);
  addTearDown(router.dispose);
  await tester.pumpWidget(
    AutoCatalogApp(
      router: router,
      cars: InMemoryCarRepository(delay: Duration.zero),
      manufacturers: InMemoryManufacturerRepository(delay: Duration.zero),
    ),
  );
  await tester.pumpAndSettle();
  return router;
}

void main() {
  for (final width in [
    360.0,
    390.0,
    600.0,
    768.0,
    1024.0,
    1280.0,
    1440.0,
    1920.0,
  ]) {
    for (final route in [
      '/',
      '/cars',
      '/manufacturers',
      '/cars/1',
      '/manufacturers/1',
    ]) {
      testWidgets('adaptive $width $route', (tester) async {
        await launch(tester, route, width: width);
        expect(tester.takeException(), isNull);
        if (route == '/cars') {
          expect(
            find.byType(DataTable),
            width < 600 ? findsNothing : findsOneWidget,
          );
        }
        if (route == '/manufacturers') {
          expect(
            find.byType(ManufacturerCard),
            width < 600 ? findsWidgets : findsNothing,
          );
        }
        if (route == '/cars' && width < 600) {
          expect(find.byType(CarCard), findsWidgets);
        }
      });
    }
  }
  testWidgets('deep link restores all filters in Provider', (tester) async {
    await launch(
      tester,
      '/cars?search=BMW&bodyTypeId=2&manufacturerId=1&yearFrom=2018&yearTo=2024&sort=year,desc&page=1&size=25&includeDeleted=true',
    );
    final n = tester.element(find.byType(DataTable)).read<CarListNotifier>();
    expect(n.result.total, 1);
    expect(n.result.items.single.id, 2);
    expect(n.query.sortAscending, false);
    expect(n.query.size, 25);
    expect(n.query.includeDeleted, true);
    expect(n.query.yearFrom, 2018);
  });
  testWidgets('350 ms debounce updates URL once and resets page', (
    tester,
  ) async {
    final router = await launch(tester, '/cars?page=2');
    await tester.enterText(find.byType(TextField).first, 'BM');
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      router.routeInformationProvider.value.uri.queryParameters['search'],
      isNull,
    );
    await tester.enterText(find.byType(TextField).first, 'BMW');
    await tester.pump(const Duration(milliseconds: 349));
    expect(
      router.routeInformationProvider.value.uri.queryParameters['search'],
      isNull,
    );
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.queryParameters['search'],
      'BMW',
    );
    expect(
      router.routeInformationProvider.value.uri.queryParameters['page'],
      '1',
    );
    final n = tester.element(find.byType(DataTable)).read<CarListNotifier>();
    expect(n.result.total, 3);
  });
  testWidgets('navigation events restore query and visible search text', (
    tester,
  ) async {
    final router = await launch(tester, '/cars?search=BMW');
    router.go('/cars?search=Toyota&sort=price,desc');
    await tester.pumpAndSettle();
    await router.routeInformationProvider.didPushRouteInformation(
      RouteInformation(uri: Uri.parse('/cars?search=BMW')),
    );
    await tester.pumpAndSettle();
    final n = tester.element(find.byType(DataTable)).read<CarListNotifier>();
    expect(n.query.search, 'BMW');
    expect(n.result.total, 3);
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      'BMW',
    );
    await router.routeInformationProvider.didPushRouteInformation(
      RouteInformation(uri: Uri.parse('/cars?search=Toyota&sort=price,desc')),
    );
    await tester.pumpAndSettle();
    expect(n.query.search, 'Toyota');
    expect(n.query.sortField, 'price');
    expect(n.query.sortAscending, false);
  });
  testWidgets('invalid page is replaced in URL, empty and missing states', (
    tester,
  ) async {
    final router = await launch(tester, '/cars?page=999');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['page'],
      '1',
    );
    router.go('/cars?search=NO-SUCH-CAR');
    await tester.pumpAndSettle();
    expect(find.text('Автомобили не найдены'), findsOneWidget);
    router.go('/cars/abc');
    await tester.pumpAndSettle();
    expect(find.text('Запись не найдена'), findsOneWidget);
    router.go('/manufacturers/999');
    await tester.pumpAndSettle();
    expect(find.text('Запись не найдена'), findsOneWidget);
    router.go('/missing');
    await tester.pumpAndSettle();
    expect(find.text('Страница не найдена'), findsOneWidget);
  });
  testWidgets('generic table header toggles sort and clears selection', (
    tester,
  ) async {
    final router = await launch(tester, '/cars');
    final n = tester.element(find.byType(DataTable)).read<CarListNotifier>();
    n.toggleSelection(1);
    await tester.pump();
    await tester.tap(find.text('Год').first);
    await tester.pumpAndSettle();
    expect(n.query.sortField, 'year');
    expect(n.selected, isEmpty);
    await tester.tap(find.text('Год').first);
    await tester.pumpAndSettle();
    expect(n.query.sortAscending, false);
    expect(
      router.routeInformationProvider.value.uri.queryParameters['sort'],
      'year,desc',
    );
    expect(find.byWidgetPredicate((w) => w is EntityTable), findsOneWidget);
  });
  testWidgets('batch delete confirmation, restore, permanent delete', (
    tester,
  ) async {
    final router = await launch(tester, '/cars?search=BMW');
    final n = tester.element(find.byType(DataTable)).read<CarListNotifier>();
    n.toggleSelection(1);
    n.toggleSelection(2);
    await tester.pump();
    await tester.tap(find.text('Удалить выбранные'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(n.result.total, 3);
    await tester.tap(find.text('Удалить выбранные'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Удалить'));
    await tester.pumpAndSettle();
    expect(n.selected, isEmpty);
    expect(n.result.total, 1);
    router.go('/cars?search=BMW&includeDeleted=true');
    await tester.pumpAndSettle();
    // Use notifier for restore/hard delete; browser-facing controls are separately rendered.
    expect(find.byTooltip('Восстановить'), findsNWidgets(2));
    expect(await tester.runAsync(() => n.perform(() => n.restore(1))), true);
    await tester.pumpAndSettle();
    expect((await tester.runAsync(() => n.findById(1)))!.isDeleted, false);
    expect(
      await tester.runAsync(
        () => n.perform(() => n.remove(2, permanently: true)),
      ),
      true,
    );
    await tester.pumpAndSettle();
    expect(await tester.runAsync(() => n.findById(2)), isNull);
    expect(n.status, LoadStatus.success);
  });
  testWidgets('pagination controls and size modify URL', (tester) async {
    final router = await launch(tester, '/cars');
    await tester.ensureVisible(find.byTooltip('Следующая страница'));
    await tester.tap(find.byTooltip('Следующая страница'));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.queryParameters['page'],
      '2',
    );
    router.go(const CarQuery(size: 25).toUri().toString());
    await tester.pumpAndSettle();
    final n = tester.element(find.byType(DataTable)).read<CarListNotifier>();
    expect(n.result.items.length, 24);
  });
}
