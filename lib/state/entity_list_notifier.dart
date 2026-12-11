import '../models/entity_query.dart';
import '../models/page_result.dart';
import '../repositories/catalog_repository.dart';
import '../repositories/remote_catalog_repository.dart';
import '../utils/validators.dart';
import 'catalog_store.dart';
import 'list_notifier.dart';

class EntityListNotifier extends ListNotifier<Record, EntityQuery> {
  final CatalogStore store;
  final String kind;
  late final CatalogReadSession? _remote = store.openList(kind);
  EntityListNotifier(this.store, this.kind) : super(EntityQuery(kind: kind)) {
    store.addListener(_changed);
  }
  void _changed() {
    load();
  }

  @override
  Future<PageResult<Record>> find(EntityQuery q) async {
    if (_remote != null) return _remote.find(q.toUri().queryParameters);
    final needle = q.search.trim().toLowerCase(), f = q.filters;
    final rows = store.all(kind).where((r) {
      if (!q.includeDeleted && r['deletedAt'] != null) return false;
      if (!r.values
          .whereType<String>()
          .join(' ')
          .toLowerCase()
          .contains(needle)) {
        return false;
      }
      if (f['manufacturerId'] != null &&
          '${r['manufacturerId']}' != f['manufacturerId']) {
        return false;
      }
      if (f['categoryId'] != null &&
          !(r['categoryIds'] as List? ?? []).contains(
            int.tryParse(f['categoryId']!),
          )) {
        return false;
      }
      final start = r['productionStartYear'] as int? ?? 0;
      if (int.tryParse(f['yearFrom'] ?? '') case final int n) {
        if (start < n) return false;
      }
      if (int.tryParse(f['yearTo'] ?? '') case final int n) {
        if (start > n) return false;
      }
      if (f['hasModels'] != null) {
        final has = store
            .all('models')
            .any((m) => (m['categoryIds'] as List).contains(r['id']));
        if (has != (f['hasModels'] == 'true')) return false;
      }
      final license = r['driverLicense'] as Map?;
      if (f['license'] == 'none' && license != null) return false;
      if (f['license'] == 'any' && license == null) return false;
      if (f['license'] == 'valid' || f['license'] == 'expired') {
        final date = DateTime.tryParse('${license?['expiryDate']}');
        if (date == null ||
            date.isBefore(DateTime.now()) != (f['license'] == 'expired')) {
          return false;
        }
      }
      if (f['age'] != null) {
        final birth = DateTime.tryParse('${r['birthDate']}');
        if (birth == null) return false;
        final age = Validators.age(birth);
        if (f['age'] == '18-29' && (age < 18 || age >= 30)) return false;
        if (f['age'] == '30-59' && (age < 30 || age >= 60)) return false;
        if (f['age'] == '60+' && age < 60) return false;
      }
      return true;
    }).toList();
    Object value(Record r) => q.sortField == 'name' && kind == 'customers'
        ? '${r['lastName']} ${r['firstName']}'
        : r[q.sortField] ?? '';
    rows.sort((a, b) {
      final av = value(a), bv = value(b);
      var n = av is num && bv is num
          ? av.compareTo(bv)
          : '$av'.toLowerCase().compareTo('$bv'.toLowerCase());
      if (n == 0) n = (a['id'] as int).compareTo(b['id'] as int);
      return q.ascending ? n : -n;
    });
    final pages = rows.isEmpty ? 1 : (rows.length / q.size).ceil();
    final page = q.page > pages ? 1 : q.page,
        from = (q.page > pages ? 0 : q.page - 1) * q.size;
    return PageResult(
      items: rows.skip(from).take(q.size).toList(),
      page: page,
      size: q.size,
      total: rows.length,
    );
  }

  @override
  Future<Record?> findById(int id) => store.fetch(kind, id);
  @override
  Future<Record> create(Record item) =>
      store.save(kind, {...item}..remove('id'));
  @override
  Future<Record> update(Record item) => store.save(kind, item);
  @override
  Future<void> remove(int id, {bool permanently = false}) =>
      store.delete(kind, id, permanently: permanently);
  @override
  Future<void> restore(int id) => store.restore(kind, id);
  @override
  Future<int> removeMany(List<int> ids) => store.deleteMany(kind, ids);
  @override
  void dispose() {
    store.removeListener(_changed);
    _remote?.dispose();
    super.dispose();
  }
}
