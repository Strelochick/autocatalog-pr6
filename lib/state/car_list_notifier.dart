import '../models/car.dart';
import '../models/car_query.dart';
import '../models/page_result.dart';
import '../repositories/car_repository.dart';
import '../repositories/remote_catalog_repository.dart';
import 'list_notifier.dart';

class CarListNotifier extends ListNotifier<Car, CarQuery> {
  final CarRepository _repository;
  CarListNotifier(this._repository) : super(const CarQuery());
  @override
  void cancelPendingReads() {
    if (_repository case final CancellableRepository r) r.cancelPendingReads();
  }

  @override
  Future<PageResult<Car>> find(CarQuery q) => _repository.find(q);
  @override
  Future<Car?> findById(int id) => _repository.findById(id);
  @override
  Future<int> removeMany(List<int> ids) => _repository.deleteMany(ids);
  @override
  Future<void> remove(int id, {bool permanently = false}) =>
      permanently ? _repository.hardDelete(id) : _repository.softDelete(id);
  @override
  Future<void> restore(int id) => _repository.restore(id);
  @override
  Future<Car> create(Car item) => _repository.create(item);
  @override
  Future<Car> update(Car item) => _repository.update(item);
}
