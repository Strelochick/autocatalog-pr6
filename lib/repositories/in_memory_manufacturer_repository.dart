import '../models/manufacturer.dart';
import '../models/manufacturer_query.dart';
import '../models/page_result.dart';
import '../data/seed_data.dart';
import 'manufacturer_repository.dart';

class InMemoryManufacturerRepository implements ManufacturerRepository {
  final List<Manufacturer> _rows;
  final Duration delay;
  final Map<int, int> modelCounts;
  InMemoryManufacturerRepository({
    this.modelCounts = const {},
    List<Manufacturer>? initial,
    this.delay = const Duration(milliseconds: 250),
  }) : _rows = [...(initial ?? seedManufacturers)];
  @override
  Future<PageResult<Manufacturer>> find(ManufacturerQuery q) async {
    await Future<void>.delayed(delay);
    final needle = q.search.trim().toLowerCase();
    final rows = _rows
        .where(
          (b) =>
              (q.includeDeleted || !b.isDeleted) &&
              (q.country.isEmpty || b.country == q.country) &&
              (q.yearFrom == null || b.foundationYear >= q.yearFrom!) &&
              (q.yearTo == null || b.foundationYear <= q.yearTo!) &&
              (q.hasModels == null ||
                  ((modelCounts[b.id] ?? 0) > 0) == q.hasModels) &&
              (needle.isEmpty ||
                  b.name.toLowerCase().contains(needle) ||
                  b.country.toLowerCase().contains(needle)),
        )
        .toList();
    rows.sort((a, b) {
      int r;
      switch (q.sortField) {
        case 'country':
          r = a.country.compareTo(b.country);
          break;
        case 'foundationYear':
          r = a.foundationYear.compareTo(b.foundationYear);
          break;

        default:
          r = a.name.toLowerCase().compareTo(b.name.toLowerCase());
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
  Future<Manufacturer?> findById(int id) async {
    await Future<void>.delayed(delay);
    for (final b in _rows) {
      if (b.id == id) return b;
    }
    return null;
  }

  @override
  Future<Manufacturer> create(Manufacturer item) async {
    final nextId = _rows.fold<int>(0, (m, b) => b.id > m ? b.id : m) + 1;
    final created = item.copyWith(id: nextId);
    _rows.add(created);
    return created;
  }

  @override
  Future<Manufacturer> update(Manufacturer item) async {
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
