import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/data/seed_data.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/models/manufacturer_query.dart';
import 'package:calc_web/models/page_result.dart';

void main() {
  test('Car copyWith preserves original and all optional fields', () {
    final c = seedCars.first;
    final next = c.copyWith(
      model: 'Test',
      year: 2024,
      engineVolume: 1.5,
      price: 1,
    );
    expect(next.model, 'Test');
    expect(next.id, c.id);
    expect(next.year, 2024);
    expect(c.model, isNot('Test'));
    expect(next.vin, c.vin);
    final deleted = c.copyWith(deletedAt: DateTime(2026));
    expect(deleted.isDeleted, true);
    expect(deleted.copyWith().isDeleted, true);
    expect(deleted.copyWith(clearDeletedAt: true).deletedAt, isNull);
  });
  test('Manufacturer copyWith and restore', () {
    final m = seedManufacturers.first;
    expect(m.copyWith(country: 'Test').country, 'Test');
    expect(m.country, 'Германия');
    final deleted = m.copyWith(deletedAt: DateTime(2026));
    expect(deleted.isDeleted, true);
    expect(deleted.copyWith().isDeleted, true);
    expect(deleted.copyWith(clearDeletedAt: true).isDeleted, false);
  });
  test('seed data: relationships, unique synthetic VIN, body types', () {
    expect(seedCars.length, greaterThanOrEqualTo(20));
    expect(seedManufacturers.length, greaterThanOrEqualTo(8));
    expect(seedCars.map((c) => c.vin).toSet().length, seedCars.length);
    for (final c in seedCars) {
      expect(c.vin.length, 17);
      expect(bodyTypes.containsKey(c.bodyTypeId), true);
      expect(
        seedManufacturers.singleWhere((m) => m.id == c.manufacturerId).name,
        c.brand,
      );
      expect(c.price, greaterThan(0));
    }
  });
  test('CarQuery roundtrip encodes Cyrillic and reserved characters', () {
    const q = CarQuery(
      search: 'БМВ + & / ?',
      bodyTypeId: 2,
      manufacturerId: 1,
      yearFrom: 2018,
      yearTo: 2024,
      sortField: 'year',
      sortAscending: false,
      page: 2,
      size: 25,
      includeDeleted: true,
    );
    final restored = CarQuery.fromUri(Uri.parse(q.toUri().toString()));
    expect(restored.toUri(), q.toUri());
    expect(restored.search, q.search);
    expect(q.copyWith(search: 'BMW').page, 1);
    expect(q.copyWith(bodyTypeId: null).bodyTypeId, isNull);
    expect(q.copyWith().manufacturerId, 1);
  });
  test('ManufacturerQuery roundtrip and reset page', () {
    const q = ManufacturerQuery(
      search: 'Южная Корея',
      sortField: 'country',
      sortAscending: false,
      page: 2,
      size: 50,
      includeDeleted: true,
    );
    expect(ManufacturerQuery.fromUri(q.toUri()).toUri(), q.toUri());
    expect(q.copyWith(search: 'Japan').page, 1);
  });
  test('malformed URL values have safe defaults', () {
    final q = CarQuery.fromUri(
      Uri.parse('/cars?page=-1&size=0&sort=bogus,desc&yearFrom=bad'),
    );
    expect(q.page, 1);
    expect(q.size, 10);
    expect(q.sortField, 'brand');
    expect(q.yearFrom, isNull);
  });
  test('PageResult empty and page boundaries', () {
    final empty = PageResult<int>.empty();
    expect(empty.totalPages, 1);
    expect(empty.hasNext, false);
    expect(empty.hasPrevious, false);
    const p = PageResult(items: [1], page: 2, size: 10, total: 24);
    expect(p.totalPages, 3);
    expect(p.hasNext, true);
    expect(p.hasPrevious, true);
  });
}
