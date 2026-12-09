import '../models/car.dart';
import '../models/car_query.dart';
import '../models/page_result.dart';

abstract interface class CarRepository {
  Future<PageResult<Car>> find(CarQuery query);
  Future<Car?> findById(int id);
  Future<Car> create(Car item);
  Future<Car> update(Car item);
  Future<void> softDelete(int id);
  Future<void> hardDelete(int id);
  Future<void> restore(int id);
  Future<int> deleteMany(List<int> ids);
}
