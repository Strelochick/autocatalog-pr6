import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calc_web/app.dart';
import 'package:calc_web/practice1_router.dart';
import 'package:calc_web/settings.dart';

void main() {
  Future<AppSettings> settings() async {
    SharedPreferences.setMockInitialValues({});
    return AppSettings(await SharedPreferences.getInstance());
  }

  test('настройки восстанавливаются из хранилища', () async {
    final first = await settings();
    await first.toggleTheme();
    await first.setPair('EUR', 'CNY');
    final restored = AppSettings(await SharedPreferences.getInstance());
    expect(restored.dark, isTrue);
    expect(restored.from, 'EUR');
    expect(restored.to, 'CNY');
  });
  test('устаревшие коды валют заменяются допустимыми', () async {
    SharedPreferences.setMockInitialValues({'from': 'ABC', 'to': 'XYZ'});
    final value = AppSettings(await SharedPreferences.getInstance());
    expect(value.from, 'USD');
    expect(value.to, 'RUB');
  });
  testWidgets('форма блокирует пустой ввод и строит URL с плюсом', (
    tester,
  ) async {
    final router = createRouter(initialLocation: '/calculator');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      CalcApp(settings: await settings(), router: router),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Вычислить'));
    await tester.tap(find.text('Вычислить'));
    await tester.pumpAndSettle();
    expect(find.text('Введите число'), findsNWidgets(2));
    expect(router.routeInformationProvider.value.uri.path, '/calculator');
    await tester.enterText(find.byType(TextFormField).at(0), '10');
    await tester.enterText(find.byType(TextFormField).at(1), '5');
    await tester.ensureVisible(find.text('Вычислить'));
    await tester.tap(find.text('Вычислить'));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.toString(),
      '/calculator/result?a=10&op=%2B&b=5',
    );
    expect(find.text('15'), findsOneWidget);
  });
  testWidgets('история получает новый адрес и закодированный плюс', (
    tester,
  ) async {
    final updates = <Map<dynamic, dynamic>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      (call) async {
        if (call.method == 'routeInformationUpdated') {
          updates.add(call.arguments as Map<dynamic, dynamic>);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.navigation,
        null,
      ),
    );
    final router = createRouter(initialLocation: '/');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      CalcApp(settings: await settings(), router: router),
    );
    await tester.pumpAndSettle();
    router.go('/calculator');
    await tester.pumpAndSettle();
    router.go('/calculator/result?a=10&op=%2B&b=5');
    await tester.pumpAndSettle();
    expect(updates.last['uri'], '/calculator/result?a=10&op=%2B&b=5');
    expect(updates.last['replace'], isFalse);
    // События, которые платформа присылает при Назад/Вперёд.
    for (final path in ['/calculator', '/calculator/result?a=10&op=%2B&b=5']) {
      await router.routeInformationProvider.didPushRouteInformation(
        RouteInformation(uri: Uri.parse(path)),
      );
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.toString(), path);
    }
    expect(find.text('15'), findsOneWidget);
  });
  testWidgets('конвертер блокирует отрицательную сумму и открывает результат', (
    tester,
  ) async {
    final router = createRouter(initialLocation: '/converter');
    addTearDown(router.dispose);
    await tester.pumpWidget(
      CalcApp(settings: await settings(), router: router),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '-1');
    await tester.ensureVisible(find.text('Конвертировать'));
    await tester.tap(find.text('Конвертировать'));
    await tester.pumpAndSettle();
    expect(find.text('Сумма не может быть отрицательной'), findsOneWidget);
    expect(router.routeInformationProvider.value.uri.path, '/converter');
    await tester.enterText(find.byType(TextFormField), '100');
    await tester.tap(find.text('Конвертировать'));
    await tester.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.toString(),
      '/converter/result?from=USD&to=RUB&amount=100',
    );
    expect(find.text('9000.00 RUB'), findsOneWidget);
  });
  for (final example in [
    ('/calculator/result?a=10&op=%2B&b=5', '15'),
    ('/converter/result?from=USD&to=RUB&amount=100', '9000.00 RUB'),
    (
      '/calculator/result?a=10&op=/&b=0',
      'Деление на ноль невозможно. Измените второе число.',
    ),
    (
      '/calculator/result',
      'В адресе отсутствуют обязательные параметры a, op или b.',
    ),
    ('/qwerty', 'Страница не найдена'),
  ]) {
    testWidgets('прямой маршрут ${example.$1}', (tester) async {
      final router = createRouter(initialLocation: example.$1);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        CalcApp(settings: await settings(), router: router),
      );
      await tester.pumpAndSettle();
      expect(find.text(example.$2), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
  for (final width in [360.0, 390.0, 768.0, 1024.0, 1440.0, 1920.0]) {
    testWidgets('все экраны без переполнения при ширине $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final router = createRouter(initialLocation: '/');
      addTearDown(router.dispose);
      final preferences = await settings();
      await tester.pumpWidget(CalcApp(settings: preferences, router: router));
      for (final dark in [false, true]) {
        if (dark) await preferences.toggleTheme();
        for (final path in [
          '/',
          '/calculator',
          '/converter',
          '/calculator/result?a=10&op=%2B&b=5',
          '/converter/result?from=USD&to=RUB&amount=100',
          '/calculator/result',
          '/qwerty',
        ]) {
          router.go(path);
          await tester.pumpAndSettle();
          expect(
            tester.takeException(),
            isNull,
            reason: '$path, dark=$dark, width=$width',
          );
        }
      }
    });
  }
}
