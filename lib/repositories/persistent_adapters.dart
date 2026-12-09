import '../models/car.dart';
import '../models/car_query.dart';
import '../models/manufacturer.dart';
import '../models/manufacturer_query.dart';
import '../models/page_result.dart';
import 'car_repository.dart';
import 'manufacturer_repository.dart';
import 'catalog_repository.dart';
import 'in_memory_car_repository.dart';
import 'in_memory_manufacturer_repository.dart';

// Preserve the PR2 query contract; persistence and constraints share one store.
class PersistentCarRepository implements CarRepository {
  final CatalogRepository catalog;
  PersistentCarRepository(this.catalog);
  @override
  Future<PageResult<Car>> find(CarQuery q) => InMemoryCarRepository(
    initial: catalog.all('cars').map(Car.fromJson).toList(),
    delay: Duration.zero,
  ).find(q);
  @override
  Future<Car?> findById(int id) async {
    final d = catalog.byId('cars', id);
    return d == null ? null : Car.fromJson(d);
  }

  @override
  Future<Car> create(Car item) async =>
      Car.fromJson(await catalog.save('cars', item.toJson()..remove('id')));
  @override
  Future<Car> update(Car item) async =>
      Car.fromJson(await catalog.save('cars', item.toJson()));
  @override
  Future<void> softDelete(int id) => catalog.delete('cars', id);
  @override
  Future<void> hardDelete(int id) =>
      catalog.delete('cars', id, permanently: true);
  @override
  Future<void> restore(int id) => catalog.restore('cars', id);
  @override
  Future<int> deleteMany(List<int> ids) => catalog.deleteMany('cars', ids);
}

class PersistentManufacturerRepository implements ManufacturerRepository {
  final CatalogRepository catalog;
  PersistentManufacturerRepository(this.catalog);
  @override
  Future<PageResult<Manufacturer>> find(ManufacturerQuery q) =>
      InMemoryManufacturerRepository(
        initial: catalog
            .all('manufacturers')
            .map(Manufacturer.fromJson)
            .toList(),
        delay: Duration.zero,
        modelCounts: {
          for (final m in catalog.all('manufacturers'))
            m['id'] as int: catalog
                .all('models')
                .where((r) => r['manufacturerId'] == m['id'])
                .length,
        },
      ).find(q);
  @override
  Future<Manufacturer?> findById(int id) async {
    final d = catalog.byId('manufacturers', id);
    return d == null ? null : Manufacturer.fromJson(d);
  }

  @override
  Future<Manufacturer> create(Manufacturer item) async => Manufacturer.fromJson(
    await catalog.save('manufacturers', item.toJson()..remove('id')),
  );
  @override
  Future<Manufacturer> update(Manufacturer item) async =>
      Manufacturer.fromJson(await catalog.save('manufacturers', item.toJson()));
  @override
  Future<void> softDelete(int id) => catalog.delete('manufacturers', id);
  @override
  Future<void> hardDelete(int id) =>
      catalog.delete('manufacturers', id, permanently: true);
  @override
  Future<void> restore(int id) => catalog.restore('manufacturers', id);
  @override
  Future<int> deleteMany(List<int> ids) =>
      catalog.deleteMany('manufacturers', ids);
}
