// Real Flutter render captures. These are not Chrome screenshots.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:calc_web/auto_catalog_app.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/models/car.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/models/page_result.dart';
import 'package:calc_web/repositories/in_memory_car_repository.dart';
import 'package:calc_web/repositories/in_memory_manufacturer_repository.dart';
import 'package:calc_web/state/car_list_notifier.dart';

class FaultRepository extends InMemoryCarRepository {
  bool fail = false;
  FaultRepository() : super(delay: Duration.zero);
  @override
  Future<PageResult<Car>> find(CarQuery q) async {
    if (fail) throw StateError('Контрольный сбой источника данных');
    return super.find(q);
  }
}

void main() {
  testWidgets('capture actual AutoCatalog screens', (tester) async {
    final loader = FontLoader('AppRoboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Roboto-$weight.ttf'));
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1440, 1150);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final router = createRouter(initialLocation: '/');
    addTearDown(router.dispose);
    final repo = FaultRepository();
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: AutoCatalogApp(
          router: router,
          cars: repo,
          manufacturers: InMemoryManufacturerRepository(delay: Duration.zero),
        ),
      ),
    );
    Future<void> save(String name) async {
      await tester.pumpAndSettle();
      // Asset images decode outside the test clock; allow completion before capture.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await Directory('docs/screenshots/autocatalog').create(recursive: true);
        await File(
          'docs/screenshots/autocatalog/$name-widget.png',
        ).writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    for (final item in [
      ('01-home', '/'),
      ('02-cars-table', '/cars'),
      ('04-manufacturers', '/manufacturers'),
      (
        '05-filters',
        '/cars?bodyTypeId=2&manufacturerId=1&yearFrom=2018&yearTo=2024',
      ),
      ('06-search', '/cars?search=Toyota'),
      ('07-sort', '/cars?sort=price,desc'),
      ('08-pagination', '/cars?page=2'),
      ('10-empty', '/cars?search=NOT-FOUND'),
    ]) {
      router.go(item.$2);
      await save(item.$1);
    }
    router.go('/cars');
    await tester.pumpAndSettle();
    final n = tester.element(find.byType(DataTable)).read<CarListNotifier>();
    n.toggleSelection(1);
    n.toggleSelection(2);
    await save('09-selection');
    await tester.runAsync(() => n.deleteSelected());
    router.go('/cars?includeDeleted=true');
    await save('12-deleted');
    await tester.runAsync(() => n.perform(() => n.restore(1)));
    await save('13-restored');
    repo.fail = true;
    await tester.runAsync(n.load);
    await save('11-error');
    expect(find.textContaining('Контрольный сбой'), findsOneWidget);
    repo.fail = false;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(find.byType(DataTable), findsOneWidget);
    tester.view.physicalSize = const Size(390, 1100);
    router.go('/cars');
    await save('03-cars-mobile');
    router.go('/manufacturers');
    await save('18-manufacturers-mobile');
  });
}
