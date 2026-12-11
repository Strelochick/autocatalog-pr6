// Actual Flutter raster output from widget interaction tests, not Chrome screenshots.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/auto_catalog_app.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/repositories/persistent_catalog_repository.dart';
import '../pr3_forms_test.dart' as interaction;
import '../pr3_repository_test.dart' as fixtures;

void main() {
  testWidgets('capture PR3 actual Flutter states and repository reopen', (
    t,
  ) async {
    final font = FontLoader('AppRoboto');
    for (final weight in ['Regular', 'Medium', 'Bold']) {
      font.addFont(rootBundle.load('assets/fonts/Roboto-$weight.ttf'));
    }
    await font.load();
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 1150);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    final storage = fixtures.MemoryStorage();
    var repo = await PersistentCatalogRepository.open(storage);
    var router = createRouter(initialLocation: '/');
    addTearDown(() => router.dispose());
    final boundaryKey = GlobalKey();
    Future<void> mount() async {
      await t.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: AutoCatalogApp(
            key: UniqueKey(),
            router: router,
            catalog: repo,
          ),
        ),
      );
      await t.pumpAndSettle();
    }

    await mount();
    Future<void> capture(String name) async {
      await t.pumpAndSettle();
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      await t.runAsync(() async {
        final img = await boundary.toImage();
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        await Directory('docs/pr3/screenshots').create(recursive: true);
        await File(
          'docs/pr3/screenshots/$name-widget.png',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        img.dispose();
      });
    }

    Future<void> route(String path) async {
      router.go(path);
      await t.pumpAndSettle();
    }

    for (final item in [
      ('01-home', '/'),
      ('02-cars', '/cars'),
      ('03-manufacturers', '/manufacturers'),
      ('04-models', '/models'),
      ('05-categories', '/categories'),
      ('06-customers', '/customers'),
      ('07-car-create', '/cars/new'),
    ]) {
      await route(item.$2);
      await capture(item.$1);
    }
    final maker = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<int> &&
          w.key.toString().contains('manufacturerId:'),
    );
    await t.ensureVisible(maker);
    await t.tap(maker);
    await t.pumpAndSettle();
    await capture('09-manufacturer-dropdown');
    await t.tap(find.text('BMW').last);
    await t.pumpAndSettle();
    final model = find.byWidgetPredicate(
      (w) =>
          w is DropdownButtonFormField<int> &&
          w.key.toString().contains('modelId:'),
    );
    await t.tap(model);
    await t.pumpAndSettle();
    await capture('10-cascade-models');
    await t.tap(find.text('3 Series 320i').last);
    await t.pumpAndSettle();
    await interaction.fill(t, 'vin', 'IOQ');
    await interaction.fill(t, 'price', '-10');
    await interaction.submit(t);
    await t.ensureVisible(find.byKey(const ValueKey('vin')));
    await t.pumpAndSettle();
    await capture('12-multiple-validation');
    router.go('/models/1/edit');
    await t.pumpAndSettle();
    await t.tap(find.text('Покинуть страницу'));
    await t.pumpAndSettle();
    await capture('11-model-multiselect');
    await route('/cars/1/edit');
    await capture('08-car-edit');
    await interaction.fill(t, 'vin', repo.all('cars')[1]['vin'] as String);
    await interaction.submit(t, edit: true);
    await t.ensureVisible(find.byKey(const ValueKey('vin')));
    await t.pumpAndSettle();
    await capture('13-duplicate-vin');
    router.go('/customers/2/edit');
    await t.pumpAndSettle();
    await t.tap(find.text('Покинуть страницу'));
    await t.pumpAndSettle();
    await interaction.fill(t, 'email', 'demo@example.test');
    await interaction.submit(t, edit: true);
    await t.ensureVisible(find.byKey(const ValueKey('email')));
    await t.pumpAndSettle();
    await capture('14-duplicate-email');
    router.go('/customers/2/edit');
    await t.pumpAndSettle();
    // Same route keeps edits; navigating away then returning resets from persisted data.
    router.go('/customers');
    await t.pumpAndSettle();
    await t.tap(find.text('Покинуть страницу'));
    await t.pumpAndSettle();
    await route('/customers/2/edit');
    await t.ensureVisible(find.byKey(const ValueKey('license.number')));
    await t.pumpAndSettle();
    await capture('16-customer-license');
    await interaction.fill(t, 'license.number', 'DRAFT-123456');
    router.go('/cars');
    await t.pumpAndSettle();
    await capture('17-unsaved-dialog');
    await t.tap(find.text('Продолжить редактирование'));
    await t.pumpAndSettle();
    router.go('/manufacturers?search=BMW');
    await t.pumpAndSettle();
    await t.tap(find.text('Покинуть страницу'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byTooltip('Удалить').first);
    await t.tap(find.byTooltip('Удалить').first);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Удалить'));
    await t.pumpAndSettle();
    await capture('15-related-deletion-blocked');
    await t.tap(find.text('Понятно'));
    await t.pumpAndSettle();
    await route('/cars/new');
    await interaction.validCar(t);
    await interaction.submit(t);
    expect(router.routeInformationProvider.value.uri.path, '/cars/31');
    await capture('18-before-repository-reopen');
    await t.pumpWidget(const SizedBox());
    await t.pumpAndSettle();
    router.dispose();
    repo = await PersistentCatalogRepository.open(storage);
    router = createRouter(initialLocation: '/cars/31');
    await mount();
    await capture('19-after-repository-reopen');
    t.view.physicalSize = const Size(360, 1100);
    await route('/cars/31/edit');
    await capture('20-mobile-form');
  });
}
