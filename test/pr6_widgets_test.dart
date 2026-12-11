import 'package:flutter/services.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/auto_catalog_app.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/models/car.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/models/page_result.dart';
import 'package:calc_web/repositories/in_memory_car_repository.dart';
import 'package:calc_web/repositories/in_memory_manufacturer_repository.dart';
import 'package:calc_web/core/api_exceptions.dart';
import 'package:calc_web/screens/auth_screens.dart';
import 'package:calc_web/widgets/app_sidebar.dart';
import 'package:calc_web/state/auth_notifier.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auth/auth_notifier_test.dart' show FakeAuthApi;
import 'catalog_app_test.dart' show launch;

class ControlledCars extends InMemoryCarRepository {
  final barrier = Completer<PageResult<Car>>();
  bool fail = false;
  int requests = 0;
  @override
  Future<PageResult<Car>> find(CarQuery q) {
    requests++;
    if (fail) return Future.error(const NetworkException());
    return barrier.future;
  }
}

Future<void> controlled(WidgetTester t, ControlledCars cars) async {
  final router = createRouter(initialLocation: '/cars');
  addTearDown(router.dispose);
  await t.pumpWidget(
    AutoCatalogApp(
      router: router,
      cars: cars,
      manufacturers: InMemoryManufacturerRepository(delay: Duration.zero),
    ),
  );
  await t.pump();
}

void main() {
  testWidgets('PR6 More menu exposes sections and Escape closes it', (t) async {
    await launch(t, '/cars', width: 360);
    final more = find.byTooltip('Все разделы и выход');
    await t.tap(more);
    await t.pumpAndSettle();
    expect(find.text('Модели'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Модели'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('PR6 pending repository displays loading', (t) async {
    final cars = ControlledCars();
    await controlled(t, cars);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
    cars.barrier.complete(PageResult.empty());
    await t.pumpAndSettle();
  });
  testWidgets('PR6 empty response is distinct from loading', (t) async {
    final cars = ControlledCars()..barrier.complete(PageResult.empty());
    await controlled(t, cars);
    await t.pumpAndSettle();
    expect(find.text('Автомобили не найдены'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
  testWidgets('PR6 network error retries and recovers without reload', (
    t,
  ) async {
    final cars = ControlledCars()..fail = true;
    await controlled(t, cars);
    await t.pumpAndSettle();
    expect(find.text('Повторить'), findsWidgets);
    expect(find.textContaining('Сервер недоступен'), findsWidgets);
    final before = cars.requests;
    cars.fail = false;
    cars.barrier.complete(PageResult.empty());
    await t.ensureVisible(find.text('Повторить').last);
    await t.tap(find.text('Повторить').last);
    await t.pumpAndSettle();
    expect(cars.requests, greaterThan(before));
    expect(find.text('Автомобили не найдены'), findsOneWidget);
  });
  testWidgets('PR6 login validates empty form', (t) async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthNotifier(
      await SharedPreferences.getInstance(),
      FakeAuthApi(),
    );
    addTearDown(auth.dispose);
    await t.pumpWidget(
      ChangeNotifierProvider.value(
        value: auth,
        child: const MaterialApp(home: LoginScreen()),
      ),
    );
    await t.tap(find.text('Войти'));
    await t.pump();
    expect(find.byType(Form), findsOneWidget);
    expect(find.text('Введите электронную почту'), findsWidgets);
    expect(auth.isAuthenticated, false);
  });
  testWidgets('PR6 customer cannot see mutation action', (t) async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthNotifier(
      await SharedPreferences.getInstance(),
      FakeAuthApi(),
    );
    await auth.login('client@example.test', 'test');
    final router = createRouter(initialLocation: '/cars', auth: auth);
    addTearDown(router.dispose);
    await t.pumpWidget(
      AutoCatalogApp(
        router: router,
        auth: auth,
        cars: InMemoryCarRepository(delay: Duration.zero),
        manufacturers: InMemoryManufacturerRepository(delay: Duration.zero),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Добавить автомобиль'), findsNothing);
  });
  testWidgets('PR6 live resize preserves typed form input', (t) async {
    await launch(t, '/manufacturers/new', width: 1280);
    final field = find.byType(TextFormField).first;
    await t.enterText(field, 'Сохранить при изменении окна');
    t.view.physicalSize = const Size(360, 800);
    await t.pumpAndSettle();
    expect(find.text('Сохранить при изменении окна'), findsOneWidget);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  for (final width in [360.0, 768.0, 1280.0, 1920.0]) {
    for (final route in [
      '/models',
      '/categories',
      '/customers',
      '/models/1',
      '/categories/1',
      '/customers/1',
      '/manufacturers/1/edit',
      '/cars/1/edit',
      '/models/1/edit',
      '/categories/1/edit',
      '/customers/1/edit',
      '/manufacturers/new',
      '/cars/new',
      '/models/new',
      '/categories/new',
      '/customers/new',
      '/missing',
    ]) {
      testWidgets('PR6 layout $width $route', (t) async {
        await launch(t, route, width: width);
        expect(t.takeException(), isNull);
        expect(find.byType(AppSidebar), findsWidgets);
        expect(
          find.byType(NavigationBar),
          width < 600 ? findsOneWidget : findsNothing,
        );
      });
    }
  }
}
