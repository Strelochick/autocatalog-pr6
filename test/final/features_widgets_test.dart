import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/auth/role.dart';
import 'package:calc_web/core/api_exceptions.dart';
import 'package:calc_web/models/car.dart';
import 'package:calc_web/models/quote_document.dart';
import 'package:calc_web/repositories/in_memory_car_repository.dart';
import 'package:calc_web/services/quote_pdf_exporter.dart';
import 'package:calc_web/widgets/forms/form_exit_guard.dart';
import 'widgets_test.dart' show launchFinal;

class RecordingPdf extends QuotePdfExporter {
  final barrier = Completer<void>();
  QuoteDocument? document;
  int calls = 0;
  bool fail = false, hold = false;
  @override
  Future<void> save(QuoteDocument value) async {
    document = value;
    calls++;
    if (fail) throw const FormatException('Проверочная ошибка PDF');
    if (hold) await barrier.future;
  }
}

class FailingComparisonCars extends InMemoryCarRepository {
  FailingComparisonCars() : super(delay: Duration.zero);
  bool fail = true;
  @override
  Future<Car?> findById(int id) {
    if (fail) return Future.error(const NetworkException());
    return super.findById(id);
  }
}

void main() {
  tearDown(() => FormExitGuard.active = null);
  testWidgets(
    'comparison is available to customers with real catalog records',
    (t) async {
      final router = await launchFinal(
        t,
        '/compare?ids=1,2',
        role: AppRole.customer,
      );
      expect(find.text('BMW 3 Series 320i'), findsWidgets);
      expect(find.text('BMW X5 xDrive40i'), findsWidgets);
      expect(find.text('4 250 000,00 ₽'), findsWidgets);
      expect(
        router.routeInformationProvider.value.uri.queryParameters['ids'],
        '1,2',
      );
      expect(find.text('Скопировать ссылку'), findsOneWidget);
      await t.tap(find.text('Только различия'));
      await t.pumpAndSettle();
      expect(find.text('Цвет'), findsNothing);
      expect(find.text('Мощность'), findsOneWidget);
    },
  );
  testWidgets('catalog comparison selection persists across navigation', (
    t,
  ) async {
    final router = await launchFinal(t, '/cars', role: AppRole.customer);
    for (final id in [1, 2]) {
      final button = find.byKey(ValueKey('compare-car-$id'));
      expect(button, findsOneWidget);
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pumpAndSettle();
    }
    final link = find.text('Сравнение (2/3)');
    await t.ensureVisible(link);
    await t.tap(link);
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/compare');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['ids'],
      '1,2',
    );
    expect(find.text('Характеристика'), findsOneWidget);
  });
  testWidgets('missing comparison record is visible and can be removed', (
    t,
  ) async {
    final router = await launchFinal(t, '/compare?ids=1,999999');
    expect(find.text('Автомобиль недоступен или удалён'), findsOneWidget);
    final remove = find.text('Убрать из сравнения').last;
    await t.ensureVisible(remove);
    await t.tap(remove);
    await t.pumpAndSettle();
    expect(
      router.routeInformationProvider.value.uri.queryParameters['ids'],
      '1',
    );
    expect(find.text('Автомобиль недоступен или удалён'), findsNothing);
  });
  testWidgets('comparison network error retries without fake data', (t) async {
    final cars = FailingComparisonCars();
    await launchFinal(t, '/compare?ids=1,2', cars: cars);
    expect(find.text('Повторить загрузку'), findsOneWidget);
    cars.fail = false;
    await t.ensureVisible(find.text('Повторить загрузку'));
    await t.tap(find.text('Повторить загрузку'));
    await t.pumpAndSettle();
    expect(find.text('BMW 3 Series 320i'), findsWidgets);
    expect(find.text('Повторить загрузку'), findsNothing);
  });
  testWidgets(
    'invalid comparison URL and empty selection have distinct states',
    (t) async {
      final router = await launchFinal(t, '/compare?ids=1,2,3,4');
      expect(find.text('Не удалось открыть сравнение'), findsOneWidget);
      router.go('/compare');
      await t.pumpAndSettle();
      expect(find.text('Добавьте автомобили для сравнения'), findsOneWidget);
    },
  );
  testWidgets(
    'three selected cars disable adding another until one is removed',
    (t) async {
      await launchFinal(t, '/compare?ids=1,2,3');
      expect(find.text('Добавить автомобиль'), findsNothing);
      expect(find.text('Убрать из сравнения'), findsNWidgets(3));
      await t.ensureVisible(find.text('Убрать из сравнения').first);
      await t.tap(find.text('Убрать из сравнения').first);
      await t.pumpAndSettle();
      expect(find.text('Добавить автомобиль'), findsOneWidget);
    },
  );
  testWidgets('card quick action preselects the same car in manager quote', (
    t,
  ) async {
    final router = await launchFinal(t, '/cars/1', role: AppRole.manager);
    await t.ensureVisible(find.text('Рассчитать стоимость'));
    await t.tap(find.text('Рассчитать стоимость'));
    await t.pumpAndSettle();
    expect(router.routeInformationProvider.value.uri.path, '/manager/quote');
    expect(
      router.routeInformationProvider.value.uri.queryParameters['car'],
      '1',
    );
    expect(find.byKey(const ValueKey('quote-price-1')), findsOneWidget);
    expect(find.text('4 250 000,00 ₽'), findsWidgets);
  });
  testWidgets('customer never receives manager calculation action', (t) async {
    await launchFinal(t, '/cars/1', role: AppRole.customer);
    expect(find.text('Рассчитать стоимость'), findsNothing);
    expect(find.byKey(const ValueKey('compare-car-1')), findsOneWidget);
  });
  testWidgets(
    'PDF receives exact snapshot and blocks repeat export while busy',
    (t) async {
      final exporter = RecordingPdf()..hold = true;
      await launchFinal(t, '/manager/quote?car=1', pdfExporter: exporter);
      await t.enterText(find.byKey(const ValueKey('quote-discount-1')), '10');
      await t.enterText(find.byKey(const ValueKey('quote-payment')), '1000000');
      await t.pumpAndSettle();
      final button = find.byKey(const ValueKey('download-quote-pdf'));
      await t.ensureVisible(button);
      await t.tap(button);
      await t.pump();
      expect(find.text('Подготовка PDF…'), findsOneWidget);
      expect(t.widget<FilledButton>(button).onPressed, isNull);
      expect(exporter.calls, 1);
      expect(exporter.document!.totals.balanceMinor, 282500000);
      expect(exporter.document!.lines.single.vin, 'WBAAA000000000001');
      exporter.barrier.complete();
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(button).onPressed, isNotNull);
    },
  );
  testWidgets('PDF failure preserves the current quote and allows retry', (
    t,
  ) async {
    final exporter = RecordingPdf()..fail = true;
    await launchFinal(t, '/manager/quote?car=1', pdfExporter: exporter);
    final button = find.byKey(const ValueKey('download-quote-pdf'));
    await t.ensureVisible(button);
    await t.tap(button);
    await t.pumpAndSettle();
    expect(find.textContaining('Не удалось подготовить PDF'), findsOneWidget);
    expect(find.byKey(const ValueKey('quote-price-1')), findsOneWidget);
    exporter.fail = false;
    await t.tap(button);
    await t.pumpAndSettle();
    expect(exporter.calls, 2);
  });
  testWidgets(
    'invalid quick-link parameter shows error rather than an invented car',
    (t) async {
      await launchFinal(t, '/manager/quote?car=bad');
      expect(
        find.text('Не удалось добавить выбранный автомобиль'),
        findsOneWidget,
      );
      expect(
        t
            .widget<FilledButton>(
              find.byKey(const ValueKey('download-quote-pdf')),
            )
            .onPressed,
        isNull,
      );
    },
  );
  for (final width in [360.0, 768.0, 1280.0, 1920.0]) {
    testWidgets('three-car comparison fits at $width', (t) async {
      await launchFinal(
        t,
        '/compare?ids=1,2,3',
        width: width,
        role: AppRole.customer,
      );
      expect(t.takeException(), isNull);
    });
    testWidgets('prefilled quote and PDF action fit at $width', (t) async {
      await launchFinal(t, '/manager/quote?car=1', width: width);
      expect(t.takeException(), isNull);
    });
  }
}
