import '../models/car.dart';
import '../models/car_query.dart';
import '../models/page_result.dart';
import '../data/seed_data.dart';
import 'car_repository.dart';

class InMemoryCarRepository implements CarRepository {
  final List<Car> _rows;
  final Duration delay;
  InMemoryCarRepository({
    List<Car>? initial,
    this.delay = const Duration(milliseconds: 250),
  }) : _rows = [...(initial ?? seedCars)];
  @override
  Future<PageResult<Car>> find(CarQuery q) async {
    await Future<void>.delayed(delay);
    final needle = q.search.trim().toLowerCase();
    final rows = _rows
        .where(
          (b) =>
              (q.includeDeleted || !b.isDeleted) &&
              (q.modelId == null || b.modelId == q.modelId) &&
              (q.priceFrom == null || b.price >= q.priceFrom!) &&
              (q.priceTo == null || b.price <= q.priceTo!) &&
              (needle.isEmpty ||
                  b.brand.toLowerCase().contains(needle) ||
                  b.model.toLowerCase().contains(needle) ||
                  b.vin.toLowerCase().contains(needle)) &&
              (q.bodyTypeId == null || b.bodyTypeId == q.bodyTypeId!) &&
              (q.manufacturerId == null ||
                  b.manufacturerId == q.manufacturerId!) &&
              (q.yearFrom == null || b.year >= q.yearFrom!) &&
              (q.yearTo == null || b.year <= q.yearTo!),
        )
        .toList();
    rows.sort((a, b) {
      int r;
      switch (q.sortField) {
        case 'year':
          r = a.year.compareTo(b.year);
          break;
        case 'price':
          r = a.price.compareTo(b.price);
          break;
        case 'horsepower':
          r = a.horsepower.compareTo(b.horsepower);
          break;
        case 'model':
          r = a.model.compareTo(b.model);
          break;

        default:
          r = a.brand.toLowerCase().compareTo(b.brand.toLowerCase());
          if (r == 0) r = a.model.compareTo(b.model);
      }
      if (r == 0) r = a.id.compareTo(b.id);
      return q.sortAscending ? r : -r;
    });
    final size = [10, 25, 50].contains(q.size) ? q.size : 10;
    final total = rows.length;
    final pages = total == 0 ? 1 : (total / size).ceil();
    final page = q.page < 1 || q.page > pages ? 1 : q.page;
    final from = (page - 1) * size;
    final to = from + size > total ? total : from + size;
    return PageResult(
      items: List.unmodifiable(rows.sublist(from, to)),
      page: page,
      size: size,
      total: total,
    );
  }

  int _index(int id) {
    final index = _rows.indexWhere((b) => b.id == id);
    if (index < 0) throw StateError('Запись $id не найдена');
    return index;
  }

  @override
  Future<Car?> findById(int id) async {
    await Future<void>.delayed(delay);
    for (final b in _rows) {
      if (b.id == id) return b;
    }
    return null;
  }

  @override
  Future<Car> create(Car item) async {
    final nextId = _rows.fold<int>(0, (m, b) => b.id > m ? b.id : m) + 1;
    final created = item.copyWith(id: nextId);
    _rows.add(created);
    return created;
  }

  @override
  Future<Car> update(Car item) async {
    _rows[_index(item.id)] = item;
    return item;
  }

  @override
  Future<void> softDelete(int id) async {
    final i = _index(id);
    if (!_rows[i].isDeleted) {
      _rows[i] = _rows[i].copyWith(deletedAt: DateTime.now());
    }
  }

  @override
  Future<void> hardDelete(int id) async {
    _rows.removeAt(_index(id));
  }

  @override
  Future<void> restore(int id) async {
    final i = _index(id);
    _rows[i] = _rows[i].copyWith(clearDeletedAt: true);
  }

  @override
  Future<int> deleteMany(List<int> ids) async {
    var count = 0;
    for (final id in ids.toSet()) {
      final i = _rows.indexWhere((b) => b.id == id && !b.isDeleted);
      if (i >= 0) {
        _rows[i] = _rows[i].copyWith(deletedAt: DateTime.now());
        count++;
      }
    }
    return count;
  }
}
