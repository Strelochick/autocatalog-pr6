import '../models/car.dart';
import '../models/car_query.dart';
import '../models/manufacturer.dart';
import '../models/manufacturer_query.dart';
import '../models/page_result.dart';
import 'car_repository.dart';
import 'manufacturer_repository.dart';
import 'remote_catalog_repository.dart';

class ApiCarRepository implements CarRepository, CancellableRepository {
  final RemoteCatalogRepository catalog;
  late final _list = catalog.openList('cars');
  ApiCarRepository(this.catalog);
  @override
  Future<PageResult<Car>> find(CarQuery q) async {
    final page = await _list.find(q.toUri().queryParameters);
    return PageResult(
      items: page.items.map(Car.fromJson).toList(),
      page: page.page,
      size: page.size,
      total: page.total,
    );
  }

  @override
  Future<Car?> findById(int id) async {
    final r = await catalog.fetch('cars', id);
    return r == null ? null : Car.fromJson(r);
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
  @override
  void cancelPendingReads() => _list.cancel();
}

class ApiManufacturerRepository
    implements ManufacturerRepository, CancellableRepository {
  final RemoteCatalogRepository catalog;
  late final _list = catalog.openList('manufacturers');
  ApiManufacturerRepository(this.catalog);
  @override
  Future<PageResult<Manufacturer>> find(ManufacturerQuery q) async {
    final page = await _list.find(q.toUri().queryParameters);
    return PageResult(
      items: page.items.map(Manufacturer.fromJson).toList(),
      page: page.page,
      size: page.size,
      total: page.total,
    );
  }

  @override
  Future<Manufacturer?> findById(int id) async {
    final r = await catalog.fetch('manufacturers', id);
    return r == null ? null : Manufacturer.fromJson(r);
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
  @override
  void cancelPendingReads() => _list.cancel();
}
