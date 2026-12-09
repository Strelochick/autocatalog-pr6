import 'catalog_app_test.dart' show launch;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/widgets/car_filters.dart';
import 'package:calc_web/widgets/forms/multi_select_field.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/data/seed_data.dart';

void main() {
  testWidgets('PR6 More opens with Enter and Escape restores focus', (t) async {
    await launch(t, '/cars', width: 360);
    final icon = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == 'Все разделы и выход',
    );
    final focusFinder = find
        .descendant(of: icon, matching: find.byType(Focus))
        .first;
    final node = Focus.of(
      t.element(
        find
            .descendant(of: focusFinder, matching: find.byType(Semantics))
            .first,
      ),
    );
    node.requestFocus();
    await t.pump();
    expect(FocusManager.instance.primaryFocus, same(node));
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
    expect(find.text('Модели'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(find.text('Модели'), findsNothing);
    expect(FocusManager.instance.primaryFocus, same(node));
  });

  testWidgets(
    'PR6 catalog dropdown opens and selects using Tab Space arrows Enter',
    (t) async {
      var query = const CarQuery();
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CarFilters(
              query: query,
              manufacturers: seedManufacturers,
              onChanged: (next) => query = next,
            ),
          ),
        ),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pumpAndSettle();
      expect(find.text('Седан'), findsWidgets);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(query.bodyTypeId, isNotNull);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'PR6 actual multiselect accepts keyboard Space and keeps independent choices',
    (t) async {
      var selection = <int>[];
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MultiSelectField<int>(
              label: 'Категории',
              value: selection,
              options: const {1: 'Седан', 2: 'Кроссовер'},
              onChanged: (v) => selection = v,
            ),
          ),
        ),
      );
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pumpAndSettle();
      expect(selection, [1]);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pumpAndSettle();
      expect(selection, [1, 2]);
      await t.sendKeyDownEvent(LogicalKeyboardKey.shift);
      await t.sendKeyEvent(LogicalKeyboardKey.tab);
      await t.sendKeyUpEvent(LogicalKeyboardKey.shift);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pumpAndSettle();
      expect(selection, [2]);
      expect(t.takeException(), isNull);
    },
  );
}
