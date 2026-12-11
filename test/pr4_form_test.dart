import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:calc_web/repositories/persistent_catalog_repository.dart';
import 'package:calc_web/state/catalog_store.dart';
import 'package:calc_web/widgets/forms/entity_form.dart';
import 'package:calc_web/auto_catalog_app.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/repositories/catalog_repository.dart';

class ServerValidationCatalog extends PersistentCatalogRepository {
  ServerValidationCatalog() : super.memory();
  @override
  Future<Record> save(String kind, Record data) async {
    throw ValidationException({'name': 'Название занято на сервере'});
  }
}

Future<void> openForm(
  WidgetTester tester,
  Future<String> Function() submit,
) async {
  var errors = <String, String>{};
  final router = GoRouter(
    initialLocation: '/form',
    routes: [
      GoRoute(
        path: '/form',
        builder: (_, _) => StatefulBuilder(
          builder: (_, setState) => EntityForm(
            title: 'Тест формы',
            listPath: '/done',
            editing: false,
            onSubmit: submit,
            onFieldErrors: (value) => setState(() => errors = value),
            child: TextFormField(
              key: const ValueKey('vin'),
              initialValue: 'ABC123',
              decoration: const InputDecoration(labelText: 'VIN'),
              validator: (_) => errors['vin'],
              onChanged: (_) => errors.remove('vin'),
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/done',
        builder: (_, _) => const Scaffold(body: Text('Готово')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => CatalogStore(PersistentCatalogRepository.memory()),
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'actual entity form clears immutable server error after editing',
    (t) async {
      final router = createRouter(initialLocation: '/categories/new');
      addTearDown(router.dispose);
      await t.pumpWidget(
        AutoCatalogApp(router: router, catalog: ServerValidationCatalog()),
      );
      await t.pumpAndSettle();
      await t.enterText(
        find.byKey(const ValueKey('name')),
        'Название для проверки',
      );
      await t.tap(find.text('Создать'));
      await t.pumpAndSettle();
      expect(find.text('Название занято на сервере'), findsOneWidget);
      await t.enterText(
        find.byKey(const ValueKey('name')),
        'Исправленное название',
      );
      await t.pumpAndSettle();
      expect(find.text('Название занято на сервере'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets('server validation error is inline and entered value survives', (
    t,
  ) async {
    await openForm(
      t,
      () async => throw ValidationException({'vin': 'VIN занят на сервере'}),
    );
    await t.enterText(find.byKey(const ValueKey('vin')), 'TESTVIN');
    await t.tap(find.text('Создать'));
    await t.pumpAndSettle();
    expect(find.text('VIN занят на сервере'), findsOneWidget);
    expect(find.text('TESTVIN'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.byWidgetPredicate((w) => w is FilledButton),
          )
          .onPressed,
      isNotNull,
    );
  });

  testWidgets('rapid submit calls save once and disables button', (t) async {
    final response = Completer<String>();
    var calls = 0;
    await openForm(t, () {
      calls++;
      return response.future;
    });
    await t.tap(find.text('Создать'));
    await t.tap(find.text('Создать'));
    await t.pump();
    expect(calls, 1);
    expect(find.text('Сохранение…'), findsOneWidget);
    expect(
      t
          .widget<FilledButton>(
            find.byWidgetPredicate((w) => w is FilledButton),
          )
          .onPressed,
      isNull,
    );
    response.complete('/done');
    await t.pumpAndSettle();
    expect(find.text('Готово'), findsOneWidget);
    expect(find.text('Несохранённые изменения'), findsNothing);
  });

  testWidgets('late validation response after form disposal is safe', (
    t,
  ) async {
    final response = Completer<String>();
    await openForm(t, () => response.future);
    await t.tap(find.text('Создать'));
    await t.pump();
    await t.pumpWidget(const SizedBox());
    response.completeError(ValidationException({'vin': 'VIN занят'}));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
