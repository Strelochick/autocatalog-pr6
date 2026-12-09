import '../models/manufacturer.dart';
import '../models/manufacturer_query.dart';
import '../models/page_result.dart';
import '../repositories/manufacturer_repository.dart';
import '../repositories/remote_catalog_repository.dart';
import 'list_notifier.dart';

class ManufacturerListNotifier
    extends ListNotifier<Manufacturer, ManufacturerQuery> {
  final ManufacturerRepository _repository;
  ManufacturerListNotifier(this._repository) : super(const ManufacturerQuery());
  @override
  void cancelPendingReads() {
    if (_repository case final CancellableRepository r) r.cancelPendingReads();
  }

  @override
  Future<PageResult<Manufacturer>> find(ManufacturerQuery q) =>
      _repository.find(q);
  @override
  Future<Manufacturer?> findById(int id) => _repository.findById(id);
  @override
  Future<int> removeMany(List<int> ids) => _repository.deleteMany(ids);
  @override
  Future<void> remove(int id, {bool permanently = false}) =>
      permanently ? _repository.hardDelete(id) : _repository.softDelete(id);
  @override
  Future<void> restore(int id) => _repository.restore(id);
  @override
  Future<Manufacturer> create(Manufacturer item) => _repository.create(item);
  @override
  Future<Manufacturer> update(Manufacturer item) => _repository.update(item);
}
