// Снимки реального дерева Flutter в тестовом рендерере, не снимки браузера.
// Запуск: flutter test test/support/capture_screens.dart
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calc_web/app.dart';
import 'package:calc_web/practice1_router.dart';
import 'package:calc_web/settings.dart';

void main() {
  testWidgets('сохранение снимков работающих Flutter-экранов', (tester) async {
    final loader = FontLoader('AppRoboto');
    for (final font in ['Regular', 'Medium', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Roboto-$font.ttf'));
    }
    await loader.load();
    final icons = FontLoader('MaterialIcons');
    icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings(await SharedPreferences.getInstance());
    final router = createRouter(initialLocation: '/');
    addTearDown(router.dispose);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.view.devicePixelRatio = 1;
    final boundaryKey = GlobalKey();
    tester.view.physicalSize = const Size(1440, 1000);
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: CalcApp(settings: settings, router: router),
      ),
    );
    final cases = [
      ('04-converter-widget.png', '/converter', false, 1440.0, 1000.0),
      (
        '05-converter-result-widget.png',
        '/converter/result?from=USD&to=RUB&amount=100',
        false,
        1440.0,
        1000.0,
      ),
      (
        '06-division-zero-widget.png',
        '/calculator/result?a=10&op=/&b=0',
        false,
        1440.0,
        1000.0,
      ),
      ('08-not-found-widget.png', '/qwerty', false, 1440.0, 1000.0),
      ('09-light-widget.png', '/', false, 1440.0, 1000.0),
      ('10-dark-widget.png', '/', true, 1440.0, 1000.0),
      ('11-mobile-360-widget.png', '/calculator', false, 360.0, 900.0),
      ('12-desktop-1920-widget.png', '/', false, 1920.0, 1080.0),
    ];
    for (final entry in cases) {
      tester.view.physicalSize = Size(entry.$4, entry.$5);
      if (settings.dark != entry.$3) await settings.toggleTheme();
      router.go(entry.$2);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        await File(
          'docs/screenshots/${entry.$1}',
        ).writeAsBytes(bytes!.buffer.asUint8List());
        image.dispose();
      });
    }
  });
}
