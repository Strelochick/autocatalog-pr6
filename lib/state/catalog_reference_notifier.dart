import 'package:flutter/foundation.dart';
import '../models/car.dart';
import '../models/manufacturer.dart';
import '../models/car_query.dart';
import '../models/manufacturer_query.dart';
import '../repositories/car_repository.dart';
import '../repositories/manufacturer_repository.dart';
import 'catalog_store.dart';

class CatalogReferenceNotifier extends ChangeNotifier {
  final CarRepository _cars;
  final ManufacturerRepository _manufacturers;
  final CatalogStore? store;
  CatalogReferenceNotifier(
    this._cars,
    this._manufacturers, {
    this.store,
    this.includeOverview = true,
    this.includeDeleted = true,
  });
  final bool includeOverview;
  final bool includeDeleted;
  final Map<int, int> _counts = {};
  int get carTotal => store?.remote == null
      ? cars.where((c) => !c.isDeleted).length
      : store!.count('cars');
  int get manufacturerTotal => store?.remote == null
      ? manufacturers.where((m) => !m.isDeleted).length
      : store!.count('manufacturers');
  List<Car> cars = [];
  List<Manufacturer> manufacturers = [];
  bool loading = true;
  String? error;
  bool _disposed = false;
  Future<void> load() async {
    if (_disposed) return;
    loading = true;
    error = null;
    notifyListeners();
    final remote = store?.remote;
    if (remote != null) {
      try {
        await store!.loadReferences();
        if (_disposed) return;
        manufacturers = store!.manufacturers;
        if (includeOverview) {
          final data = await remote.overview();
          if (_disposed) return;
          cars = (data['cars'] as List)
              .map((r) => Car.fromJson(Map<String, dynamic>.from(r as Map)))
              .toList();
          _counts
            ..clear()
            ..addAll(
              (data['manufacturerCarCounts'] as Map).map(
                (k, v) => MapEntry(int.parse('$k'), v as int),
              ),
            );
          store!.setTotals(Map<String, int>.from(data['totals'] as Map));
        } else {
          cars = await _loadCars();
          if (_disposed) return;
          final totals = <String, int>{
            'cars': cars.length,
            'manufacturers': manufacturers.length,
            'models': store!.models.length,
            'categories': store!.categories.length,
          };
          _counts
            ..clear()
            ..addEntries(
              manufacturers.map(
                (m) => MapEntry(
                  m.id,
                  cars
                      .where(
                        (car) => !car.isDeleted && car.manufacturerId == m.id,
                      )
                      .length,
                ),
              ),
            );
          store!.setTotals(totals);
        }
        error = null;
      } catch (e) {
        if (_disposed) return;
        error = 'Не удалось загрузить справочники: $e';
      }
      if (_disposed) return;
      loading = false;
      notifyListeners();
      return;
    }
    try {
      final allCars = <Car>[];
      final allMakers = <Manufacturer>[];
      for (var page = 1; ; page++) {
        final result = await _cars.find(
          CarQuery(size: 50, includeDeleted: includeDeleted, page: page),
        );
        allCars.addAll(result.items);
        if (!result.hasNext) break;
      }
      for (var page = 1; ; page++) {
        final result = await _manufacturers.find(
          ManufacturerQuery(
            size: 50,
            includeDeleted: includeDeleted,
            page: page,
          ),
        );
        allMakers.addAll(result.items);
        if (!result.hasNext) break;
      }
      if (_disposed) return;
      cars = allCars;
      manufacturers = allMakers;
      error = null;
    } catch (e) {
      if (_disposed) return;
      error = 'Не удалось загрузить справочники: $e';
    }
    loading = false;
    notifyListeners();
  }

  Future<List<Car>> _loadCars() async {
    final all = <Car>[];
    for (var page = 1; ; page++) {
      final result = await _cars.find(
        CarQuery(size: 50, includeDeleted: false, page: page),
      );
      all.addAll(result.items);
      if (!result.hasNext) return all;
    }
  }

  String manufacturerName(int id) {
    for (final m in manufacturers) {
      if (m.id == id) return '${m.name}${m.isDeleted ? ' (удалён)' : ''}';
    }
    return 'Производитель удалён';
  }

  int countFor(int id) => store?.remote != null
      ? _counts[id] ?? 0
      : cars.where((c) => !c.isDeleted && c.manufacturerId == id).length;
  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
