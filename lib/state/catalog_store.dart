import 'package:flutter/foundation.dart' hide Category;
import '../models/car_model.dart';
import '../models/category.dart';
import '../models/manufacturer.dart';
import '../repositories/catalog_repository.dart';
import '../repositories/remote_catalog_repository.dart';

class CatalogStore extends ChangeNotifier {
  final CatalogRepository _repository;
  CatalogStore(this._repository);
  RemoteCatalogRepository? get remote =>
      _repository is RemoteCatalogRepository ? _repository : null;
  CatalogReadSession? openList(String kind) => remote?.openList(kind);
  final Map<String, int> _totals = {};
  int count(String kind) => remote == null
      ? all(kind).where((r) => r['deletedAt'] == null).length
      : _totals[kind] ?? 0;
  void setTotals(Map<String, int> totals) {
    _totals
      ..clear()
      ..addAll(totals);
    notifyListeners();
  }

  Future<void> loadReferences() async {
    await remote?.loadReferences();
  }

  Future<void> prepare(String kind, int? id) async {
    final r = remote;
    if (r == null) return;
    await r.loadReferences();
    if (id != null) await r.fetch(kind, id);
  }

  Future<Record?> fetch(String kind, int id) async =>
      remote == null ? byId(kind, id) : remote!.fetch(kind, id);
  Future<void> _refreshReferences() async {
    // The write succeeded; a refresh failure must not invite a second POST.
    try {
      await remote?.loadReferences();
    } catch (_) {}
  }

  String? get notice => _repository.notice;
  bool noticeDismissed = false;
  void dismissNotice() {
    noticeDismissed = true;
    notifyListeners();
  }

  List<Record> all(String kind) => _repository.all(kind);
  Record? byId(String kind, int id) => _repository.byId(kind, id);
  List<Manufacturer> get manufacturers => all(
    'manufacturers',
  ).map(Manufacturer.fromJson).where((m) => !m.isDeleted).toList();
  List<CarModel> get models =>
      all('models').map(CarModel.fromJson).where((m) => !m.isDeleted).toList();
  List<Category> get categories => all(
    'categories',
  ).map(Category.fromJson).where((m) => !m.isDeleted).toList();
  Map<String, String> validate(String kind, Record data) =>
      _repository.validate(kind, data);
  Future<Record> save(String kind, Record data) async {
    final r = await _repository.save(kind, data);
    await _refreshReferences();
    notifyListeners();
    return r;
  }

  Future<void> delete(String kind, int id, {bool permanently = false}) async {
    await _repository.delete(kind, id, permanently: permanently);
    await _refreshReferences();
    notifyListeners();
  }

  Future<void> restore(String kind, int id) async {
    await _repository.restore(kind, id);
    await _refreshReferences();
    notifyListeners();
  }

  Future<int> deleteMany(String kind, Iterable<int> ids) async {
    final n = await _repository.deleteMany(kind, ids);
    await _refreshReferences();
    notifyListeners();
    return n;
  }
}
