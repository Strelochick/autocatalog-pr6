import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/data/seed_data.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/models/manufacturer_query.dart';
import 'package:calc_web/repositories/in_memory_car_repository.dart';
import 'package:calc_web/repositories/in_memory_manufacturer_repository.dart';

void main() {
  late InMemoryCarRepository cars;
  late InMemoryManufacturerRepository makers;
  setUp(() {
    cars = InMemoryCarRepository(delay: Duration.zero);
    makers = InMemoryManufacturerRepository(delay: Duration.zero);
  });
  test('initial pages and findById', () async {
    final p = await cars.find(const CarQuery());
    expect(p.total, 24);
    expect(p.items.length, 10);
    expect(p.totalPages, 3);
    expect((await makers.find(const ManufacturerQuery())).total, 12);
    expect((await cars.findById(1))!.brand, 'BMW');
    expect(await cars.findById(-1), isNull);
    expect(await makers.findById(-1), isNull);
  });
  for (final text in ['bmw', 'X5', (seedCars[1].vin.toLowerCase())]) {
    test('search car $text', () async {
      final p = await cars.find(CarQuery(search: text));
      expect(p.items.any((c) => c.id == 2), true);
    });
  }
  test('manufacturer search by name and country', () async {
    expect(
      (await makers.find(const ManufacturerQuery(search: 'toyota'))).total,
      1,
    );
    expect(
      (await makers.find(const ManufacturerQuery(search: 'япония'))).total,
      3,
    );
  });
  test('individual and combined filters', () async {
    expect(
      (await cars.find(
        const CarQuery(bodyTypeId: 2),
      )).items.every((c) => c.bodyTypeId == 2),
      true,
    );
    expect((await cars.find(const CarQuery(manufacturerId: 1))).total, 3);
    expect(
      (await cars.find(
        const CarQuery(yearFrom: 2023, yearTo: 2023),
      )).items.every((c) => c.year == 2023),
      true,
    );
    final p = await cars.find(
      const CarQuery(
        search: 'BMW',
        bodyTypeId: 2,
        manufacturerId: 1,
        yearFrom: 2018,
        yearTo: 2024,
      ),
    );
    expect(p.total, 1);
    expect(p.items.single.id, 2);
    expect(
      (await cars.find(const CarQuery(yearFrom: 2024, yearTo: 2018))).total,
      0,
    );
  });
  for (final field in ['brand', 'model', 'price', 'year', 'horsepower']) {
    test('stable car sort $field both directions', () async {
      final a = await cars.find(CarQuery(sortField: field, size: 50));
      final b = await cars.find(
        CarQuery(sortField: field, size: 50, sortAscending: false),
      );
      expect(b.items.map((c) => c.id), a.items.reversed.map((c) => c.id));
      if (field == 'price') {
        expect(a.items.first.price, lessThanOrEqualTo(a.items.last.price));
      }
      if (field == 'year') {
        expect(a.items.first.year, lessThanOrEqualTo(a.items.last.year));
      }
    });
  }
  for (final field in ['name', 'country', 'foundationYear']) {
    test('manufacturer sort $field', () async {
      final a = await makers.find(
        ManufacturerQuery(sortField: field, size: 50),
      );
      final b = await makers.find(
        ManufacturerQuery(sortField: field, size: 50, sortAscending: false),
      );
      expect(b.items.map((m) => m.id), a.items.reversed.map((m) => m.id));
    });
  }
  test('pagination sizes and invalid page reset', () async {
    final a = await cars.find(const CarQuery());
    final b = await cars.find(const CarQuery(page: 2));
    expect(
      a.items
          .map((c) => c.id)
          .toSet()
          .intersection(b.items.map((c) => c.id).toSet()),
      isEmpty,
    );
    expect((await cars.find(const CarQuery(page: 3))).items.length, 4);
    for (final size in [25, 50]) {
      expect((await cars.find(CarQuery(size: size))).items.length, 24);
    }
    expect((await cars.find(const CarQuery(page: 100))).page, 1);
    final empty = await cars.find(
      const CarQuery(search: 'NO-SUCH-CAR', page: 3),
    );
    expect(empty.total, 0);
    expect(empty.items, isEmpty);
    expect(empty.page, 1);
  });
  test('car soft delete, includeDeleted, restore, hard delete', () async {
    await cars.softDelete(1);
    expect((await cars.findById(1))!.isDeleted, true);
    expect((await cars.find(const CarQuery())).total, 23);
    expect((await cars.find(const CarQuery(includeDeleted: true))).total, 24);
    await cars.restore(1);
    expect((await cars.findById(1))!.isDeleted, false);
    await cars.hardDelete(1);
    expect(await cars.findById(1), isNull);
  });
  test(
    'deleteMany handles duplicate, missing, deleted and empty ids',
    () async {
      await cars.softDelete(1);
      expect(await cars.deleteMany([1, 2, 2, 3, 999]), 2);
      expect(await cars.deleteMany([1, 2, 3]), 0);
      expect(await cars.deleteMany([]), 0);
      expect((await cars.find(const CarQuery())).total, 21);
    },
  );
  test('manufacturer deletion and restoration', () async {
    expect(await makers.deleteMany([1, 1, 2, 999]), 2);
    expect((await makers.find(const ManufacturerQuery())).total, 10);
    expect(
      (await makers.find(const ManufacturerQuery(includeDeleted: true))).total,
      12,
    );
    await makers.restore(1);
    expect((await makers.findById(1))!.isDeleted, false);
    await makers.softDelete(1);
    expect((await makers.findById(1))!.isDeleted, true);
    await makers.hardDelete(1);
    expect(await makers.findById(1), isNull);
  });
  test('create and update both entity types', () async {
    final c = await cars.create(seedCars.first);
    expect(c.id, 25);
    await cars.update(c.copyWith(model: 'Changed'));
    expect((await cars.findById(25))!.model, 'Changed');
    final m = await makers.create(seedManufacturers.first);
    expect(m.id, 13);
    await makers.update(m.copyWith(name: 'Changed'));
    expect((await makers.findById(13))!.name, 'Changed');
    await expectLater(cars.update(c.copyWith(id: 999)), throwsStateError);
    await expectLater(makers.restore(999), throwsStateError);
  });
}
