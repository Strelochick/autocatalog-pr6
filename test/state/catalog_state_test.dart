import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/models/car.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/models/manufacturer_query.dart';
import 'package:calc_web/models/page_result.dart';
import 'package:calc_web/repositories/in_memory_car_repository.dart';
import 'package:calc_web/repositories/in_memory_manufacturer_repository.dart';
import 'package:calc_web/state/car_list_notifier.dart';
import 'package:calc_web/state/manufacturer_list_notifier.dart';
import 'package:calc_web/state/list_notifier.dart';

class ControlledRepository extends InMemoryCarRepository {
  final requests = <Completer<PageResult<Car>>>[];
  @override
  Future<PageResult<Car>> find(CarQuery q) {
    final c = Completer<PageResult<Car>>();
    requests.add(c);
    return c.future;
  }
}

void main() {
  test(
    'idle, loading, success notify; selection reset and batch delete',
    () async {
      final n = CarListNotifier(InMemoryCarRepository(delay: Duration.zero));
      addTearDown(n.dispose);
      final states = <LoadStatus>[];
      n.addListener(() => states.add(n.status));
      expect(n.status, LoadStatus.idle);
      final loading = n.load();
      expect(n.status, LoadStatus.loading);
      await loading;
      expect(n.result.total, 24);
      n.toggleSelection(1);
      n.toggleSelection(2);
      expect(await n.deleteSelected(), 2);
      expect(n.selected, isEmpty);
      expect(n.result.total, 22);
      n.toggleSelection(3);
      await n.applyQuery(n.query.copyWith(search: 'BMW'));
      expect(n.selected, isEmpty);
      expect(n.query.page, 1);
      expect(states, containsAll([LoadStatus.loading, LoadStatus.success]));
    },
  );
  test('manufacturer provider operations', () async {
    final n = ManufacturerListNotifier(
      InMemoryManufacturerRepository(delay: Duration.zero),
    );
    addTearDown(n.dispose);
    await n.load();
    n.toggleSelection(1);
    expect(await n.deleteSelected(), 1);
    expect(await n.perform(() => n.restore(1)), true);
    await n.applyQuery(const ManufacturerQuery(search: 'BMW'));
    expect(n.result.total, 1);
  });
  test('load failure and retry are distinct from empty result', () async {
    final repo = ControlledRepository();
    final n = CarListNotifier(repo);
    addTearDown(n.dispose);
    final failed = n.load();
    repo.requests[0].completeError(StateError('Тестовый сбой'));
    await failed;
    expect(n.status, LoadStatus.error);
    expect(n.error, contains('Тестовый сбой'));
    final retry = n.load();
    repo.requests[1].complete(PageResult.empty());
    await retry;
    expect(n.status, LoadStatus.success);
    expect(n.error, isNull);
    expect(n.result.total, 0);
  });
  test('out of order results cannot overwrite latest query', () async {
    final repo = ControlledRepository();
    final n = CarListNotifier(repo);
    addTearDown(n.dispose);
    final first = n.applyQuery(const CarQuery(search: 'BMW'));
    final second = n.applyQuery(const CarQuery(search: 'Toyota'));
    repo.requests[1].complete(
      const PageResult(items: [], page: 1, size: 10, total: 7),
    );
    await second;
    repo.requests[0].complete(
      const PageResult(items: [], page: 1, size: 10, total: 3),
    );
    await first;
    expect(n.result.total, 7);
    expect(n.query.search, 'Toyota');
  });
  test('completion after dispose does not notify', () async {
    final repo = ControlledRepository();
    final n = CarListNotifier(repo);
    final load = n.load();
    n.dispose();
    repo.requests.single.complete(PageResult.empty());
    await load;
  });
  test('mutation failure is caught', () async {
    final n = CarListNotifier(InMemoryCarRepository(delay: Duration.zero));
    addTearDown(n.dispose);
    expect(await n.perform(() => n.restore(999)), false);
    expect(n.status, LoadStatus.error);
  });
  test(
    'parallel mutations execute only once and allow a later retry',
    () async {
      final n = CarListNotifier(InMemoryCarRepository(delay: Duration.zero));
      addTearDown(n.dispose);
      final pending = Completer<void>();
      var calls = 0;
      final first = n.perform(() {
        calls++;
        return pending.future;
      });
      expect(n.isMutating, isTrue);
      expect(
        await n.perform(() async {
          calls++;
        }),
        isFalse,
      );
      expect(calls, 1);
      pending.complete();
      expect(await first, isTrue);
      expect(n.isMutating, isFalse);
      expect(
        await n.perform(() async {
          calls++;
        }),
        isTrue,
      );
      expect(calls, 2);
    },
  );
  test('mutation finishing after disposal does not reload or notify', () async {
    final repo = ControlledRepository();
    final n = CarListNotifier(repo);
    final pending = Completer<void>();
    final mutation = n.perform(() => pending.future);
    n.dispose();
    pending.complete();
    expect(await mutation, isFalse);
    expect(repo.requests, isEmpty);
    await n.load();
    expect(repo.requests, isEmpty);
  });
  test('failed mutation unlocks a manual retry', () async {
    final n = CarListNotifier(InMemoryCarRepository(delay: Duration.zero));
    addTearDown(n.dispose);
    expect(
      await n.perform(() async {
        throw StateError('Ошибка');
      }),
      isFalse,
    );
    expect(n.isMutating, isFalse);
    expect(await n.perform(() async {}), isTrue);
  });
}
