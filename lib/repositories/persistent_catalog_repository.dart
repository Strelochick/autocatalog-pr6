import 'dart:convert';
import '../data/seed_data.dart';
import '../data/pr3_seed_data.dart';
import '../models/car.dart';
import '../models/manufacturer.dart';
import '../models/car_model.dart';
import '../models/category.dart';
import '../models/customer.dart';
import '../models/json_value.dart';
import '../services/storage_service.dart';
import '../utils/entity_validation.dart';
import 'catalog_repository.dart';

Record cloneRecord(Record r) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(r)) as Map);

class PersistentCatalogRepository implements CatalogRepository {
  static const storageKey = 'autocatalog_data_v2';
  final StorageService? storage;
  Map<String, List<Record>> _data = {for (final k in entityKinds) k: []};
  Map<String, int> _next = {for (final k in entityKinds) k: 1};
  Future<void> _tail = Future.value();
  @override
  String? notice;
  PersistentCatalogRepository.memory() : storage = null {
    _seed();
  }
  PersistentCatalogRepository._(this.storage);
  static Future<PersistentCatalogRepository> open(
    StorageService storage,
  ) async {
    final repo = PersistentCatalogRepository._(storage);
    await repo._load();
    return repo;
  }

  void _seed() {
    _data['manufacturers'] = seedManufacturers.map((m) => m.toJson()).toList();
    _data['cars'] = [
      ...seedCars,
      ...additionalCars,
    ].map((c) => c.copyWith(color: 'Серебристый').toJson()).toList();
    _deriveModels();
    _data['customers'] = demoCustomers.map((c) => c.toJson()).toList();
    _counters();
  }

  void _deriveModels() {
    _data['categories'] = [
      for (final (i, name) in [
        'Спортивные',
        'Семейные',
        'Городские',
        'Премиальные',
        'Коммерческие',
        'Внедорожные',
        'Электромобили',
        'Для путешествий',
      ].indexed)
        Category(id: i + 1, name: name).toJson(),
    ];
    _data['models'] = [];
    for (final c in _data['cars']!) {
      final found = _data['models']!
          .where(
            (m) =>
                m['manufacturerId'] == c['manufacturerId'] &&
                m['name'] == c['model'],
          )
          .firstOrNull;
      final id = found?['id'] ?? _data['models']!.length + 1;
      if (found == null) {
        _data['models']!.add(
          CarModel(
            id: id as int,
            manufacturerId: requiredId(c['manufacturerId']),
            name: '${c['model']}',
            productionStartYear: intValue(c['year'], 2000),
            categoryIds: c['fuelType'] == 'Электричество'
                ? [3, 7]
                : c['bodyTypeId'] == 5
                ? [1, 4]
                : [2, 3],
          ).toJson(),
        );
      }
      c['modelId'] = id;
    }
  }

  void _counters() {
    for (final k in entityKinds) {
      final max = _data[k]!.fold<int>(
        0,
        (v, r) => intValue(r['id']) > v ? intValue(r['id']) : v,
      );
      if (_next[k]! <= max) _next[k] = max + 1;
    }
  }

  Record _canonical(String kind, Record d) => switch (kind) {
    'cars' => Car.fromJson(d).toJson(),
    'manufacturers' => Manufacturer.fromJson(d).toJson(),
    'models' => CarModel.fromJson(d).toJson(),
    'categories' => Category.fromJson(d).toJson(),
    'customers' => Customer.fromJson(d).toJson(),
    _ => throw ArgumentError(kind),
  };
  Future<void> _load() async {
    final current = storage!.read(storageKey);
    final old = current == null ? storage!.read('autocatalog_data_v1') : null;
    final raw = current ?? old;
    if (raw == null) {
      _seed();
      await _persist(_data, _next);
      return;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('Ожидался объект JSON');
      final j = Map<String, dynamic>.from(decoded);
      final migrating = old != null || j['version'] == 1;
      if (!migrating && j['version'] != 2) {
        throw const FormatException('Неизвестная версия');
      }
      final source = j['entities'] is Map ? j['entities'] as Map : j;
      for (final k in entityKinds) {
        if (source[k] != null && source[k] is! List) {
          throw FormatException('Некорректный список $k');
        }
        if (!migrating && source[k] == null) {
          throw FormatException('Отсутствует список $k');
        }
        _data[k] = (source[k] as List? ?? [])
            .map((r) => _canonical(k, Map<String, dynamic>.from(r as Map)))
            .toList();
        if (_data[k]!.map((r) => r['id']).toSet().length != _data[k]!.length) {
          throw FormatException('Повтор ID в $k');
        }
      }
      if (migrating) {
        _deriveModels();
        notice =
            'Формат обновлён до версии 2. Автомобили и производители сохранены; добавлены модели и категории.';
        await storage!.write(
          'autocatalog_backup_${DateTime.now().microsecondsSinceEpoch}',
          raw,
        );
      }
      if (j['nextIds'] is Map) {
        for (final k in entityKinds) {
          _next[k] = intValue((j['nextIds'] as Map)[k], 1);
        }
      }
      _counters();
      _checkReferences();
      if (migrating) await _persist(_data, _next);
    } catch (e) {
      // Preserve the original bytes before presenting an empty recoverable catalog.
      final backup =
          'autocatalog_backup_${DateTime.now().microsecondsSinceEpoch}';
      await storage!.write(backup, raw);
      _data = {for (final k in entityKinds) k: []};
      _next = {for (final k in entityKinds) k: 1};
      notice =
          'Не удалось прочитать данные: $e. Исходный JSON сохранён в $backup. Каталог открыт пустым; резервную копию можно восстановить из localStorage.';
      await _persist(_data, _next);
    }
  }

  void _checkReferences() {
    bool exists(String k, Object? id) => _data[k]!.any((r) => r['id'] == id);
    for (final m in _data['models']!) {
      if (!exists('manufacturers', m['manufacturerId']) ||
          (m['categoryIds'] as List).any((id) => !exists('categories', id))) {
        throw const FormatException('Нарушены связи моделей');
      }
    }
    for (final c in _data['cars']!) {
      final m = _data['models']!
          .where((m) => m['id'] == c['modelId'])
          .firstOrNull;
      if (m == null ||
          m['manufacturerId'] != c['manufacturerId'] ||
          !exists('manufacturers', c['manufacturerId'])) {
        throw const FormatException('Нарушены связи автомобилей');
      }
    }
    final licenses = <int>{};
    for (final c in _data['customers']!) {
      final l = c['driverLicense'];
      if (l is Map &&
          (l['customerId'] != c['id'] || !licenses.add(requiredId(l['id'])))) {
        throw const FormatException('Нарушена связь удостоверения');
      }
    }
  }

  Future<void> _persist(
    Map<String, List<Record>> data,
    Map<String, int> next,
  ) async {
    await storage?.write(
      storageKey,
      jsonEncode({'version': 2, 'entities': data, 'nextIds': next}),
    );
  }

  Future<T> _transaction<T>(Future<T> Function() action) {
    final future = _tail.then((_) => action());
    _tail = future.then<void>((_) {}, onError: (Object e, StackTrace s) {});
    return future;
  }

  @override
  List<Record> all(String kind) => _data[kind]!.map(cloneRecord).toList();
  @override
  Record? byId(String kind, int id) =>
      all(kind).where((r) => r['id'] == id).firstOrNull;
  @override
  Map<String, String> validate(String kind, Record data) =>
      validateEntity(kind, data, all);
  @override
  Future<Record> save(String kind, Record data) => _transaction(() async {
    final d = cloneRecord(data);
    for (final key in d.keys.toList()) {
      if (d[key] is String) d[key] = (d[key] as String).trim();
    }
    for (final key in ['price', 'engineVolume']) {
      if (d[key] is String) d[key] = (d[key] as String).replaceAll(',', '.');
    }
    if (d['vin'] is String) d['vin'] = (d['vin'] as String).toUpperCase();
    final existing = d['id'] == null ? null : byId(kind, requiredId(d['id']));
    if (d['id'] != null && existing == null) {
      throw StateError('Запись не найдена');
    }
    final errors = validate(kind, d);
    if (errors.isNotEmpty) throw ValidationException(errors);
    final next = {..._next};
    final id = existing?['id'] ?? next[kind]!;
    if (existing == null) next[kind] = (id as int) + 1;
    d['id'] = id;
    d['deletedAt'] = existing?['deletedAt'];
    if (kind == 'cars') {
      final model = byId('models', requiredId(d['modelId']))!;
      d['brand'] = byId(
        'manufacturers',
        requiredId(d['manufacturerId']),
      )!['name'];
      d['model'] = model['name'];
    }
    if (kind == 'customers' && d['driverLicense'] is Map) {
      final license = d['driverLicense'] as Map;
      license['id'] = (existing?['driverLicense'] as Map?)?['id'] ?? id;
      license['customerId'] = id;
    }
    final row = _canonical(kind, d);
    final snapshot = {for (final k in entityKinds) k: all(k)};
    snapshot[kind] = [...snapshot[kind]!.where((r) => r['id'] != id), row];
    if (kind == 'manufacturers' || kind == 'models') {
      for (final c in snapshot['cars']!) {
        if (kind == 'manufacturers' && c['manufacturerId'] == id) {
          c['brand'] = row['name'];
        }
        if (kind == 'models' && c['modelId'] == id) c['model'] = row['name'];
      }
    }
    await _persist(snapshot, next);
    _data = snapshot;
    _next = next;
    return cloneRecord(row);
  });
  String? _blocked(String kind, int id) {
    final refs = <String>[];
    void count(String k, bool Function(Record) test, String name) {
      final n = _data[k]!.where(test).length;
      if (n > 0) refs.add('$name: $n');
    }

    if (kind == 'manufacturers') {
      count('models', (m) => m['manufacturerId'] == id, 'моделей');
      count('cars', (c) => c['manufacturerId'] == id, 'автомобилей');
    }
    if (kind == 'models') {
      count('cars', (c) => c['modelId'] == id, 'автомобилей');
    }
    if (kind == 'categories') {
      count(
        'models',
        (m) => (m['categoryIds'] as List).contains(id),
        'моделей',
      );
    }
    return refs.isEmpty
        ? null
        : 'Невозможно удалить ${byId(kind, id)?['name'] ?? id}. Связано ${refs.join(', ')} (включая удалённые записи).';
  }

  @override
  Future<void> delete(String kind, int id, {bool permanently = false}) =>
      _transaction(() async {
        final item = byId(kind, id);
        if (item == null) throw StateError('Запись не найдена');
        final blocked = _blocked(kind, id);
        if (blocked != null) throw StateError(blocked);
        final snapshot = {for (final k in entityKinds) k: all(k)};
        if (permanently) {
          snapshot[kind]!.removeWhere((r) => r['id'] == id);
        } else {
          snapshot[kind]!.firstWhere((r) => r['id'] == id)['deletedAt'] =
              DateTime.now().toIso8601String();
        }
        await _persist(snapshot, _next);
        _data = snapshot;
      });
  @override
  Future<void> restore(String kind, int id) => _transaction(() async {
    final item = byId(kind, id);
    if (item == null) throw StateError('Запись не найдена');
    final snapshot = {for (final k in entityKinds) k: all(k)};
    snapshot[kind]!.firstWhere((r) => r['id'] == id)['deletedAt'] = null;
    await _persist(snapshot, _next);
    _data = snapshot;
  });
  @override
  Future<int> deleteMany(String kind, Iterable<int> ids) =>
      _transaction(() async {
        final rows = ids
            .toSet()
            .map((id) => byId(kind, id))
            .whereType<Record>()
            .where((r) => r['deletedAt'] == null)
            .toList();
        final blocked = rows
            .map((r) => _blocked(kind, r['id'] as int))
            .whereType<String>()
            .toList();
        if (blocked.isNotEmpty) throw StateError(blocked.join('\n'));
        final snapshot = {for (final k in entityKinds) k: all(k)};
        final selected = rows.map((r) => r['id']).toSet();
        for (final row in snapshot[kind]!) {
          if (selected.contains(row['id'])) {
            row['deletedAt'] = DateTime.now().toIso8601String();
          }
        }
        await _persist(snapshot, _next);
        _data = snapshot;
        return rows.length;
      });
}
