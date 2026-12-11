import 'dart:convert';
import '../core/api_exceptions.dart';
import '../models/page_result.dart';
import '../utils/entity_validation.dart';
import 'catalog_repository.dart';
import 'remote_catalog_repository.dart';
import 'pocketbase_gateway.dart';

class PocketBaseCatalogRepository
    implements RemoteCatalogRepository, SessionScopedRepository {
  PocketBaseCatalogRepository(this.pb);
  final PocketBaseGateway pb;
  final _cache = <String, List<Record>>{};
  final _cards = <String, Record>{};
  int _generation = 0;
  static const expansion =
      'manufacturer,carModel,categories,driver_licenses_via_customer';
  @override
  String? get notice => null;
  Record decode(String kind, Record row) {
    final expand = row['expand'] as Map? ?? {};
    final manufacturer = expand['manufacturer'] as Map?;
    final model = expand['carModel'] as Map?;
    final result = <String, dynamic>{
      ...row,
      'id': row['legacyId'],
      'pbId': row['id'],
      'deletedAt': row['deletedAt'] == '' ? null : row['deletedAt'],
    };
    if (manufacturer != null) {
      result['manufacturerId'] = manufacturer['legacyId'];
    }
    if (model != null) result['modelId'] = model['legacyId'];
    if (kind == 'models') {
      result['categoryIds'] = (expand['categories'] as List? ?? [])
          .map((r) => r['legacyId'])
          .toList();
      if (result['productionEndYear'] == 0) result['productionEndYear'] = null;
    }
    if (kind == 'cars') {
      result['brand'] = manufacturer?['name'] ?? row['brand'];
      result['model'] = model?['name'] ?? row['model'];
    }
    if (kind == 'customers') {
      if (result['birthDate'] == '') result['birthDate'] = null;
      final expanded = expand['driver_licenses_via_customer'];
      final licenses = expanded is Map ? [expanded] : expanded as List? ?? [];
      result['driverLicense'] = licenses.isEmpty
          ? null
          : {
              ...licenses.first as Map,
              'id': licenses.first['legacyId'],
              'customerId': row['legacyId'],
            };
    }
    result.remove('expand');
    _cards['$kind/${row['legacyId']}'] = result;
    return result;
  }

  @override
  List<Record> all(String kind) => List.unmodifiable(_cache[kind] ?? []);
  @override
  Record? byId(String kind, int id) => _cards['$kind/$id'];
  @override
  Map<String, String> validate(String kind, Record data) =>
      validateEntity(kind, data, all);
  Future<Record?> rawByLegacy(String kind, int id) async {
    final rows = await pb.list(
      kind,
      filter: 'legacyId=$id',
      expand: expansion,
      perPage: 1,
    );
    return (rows['items'] as List).cast<Record>().firstOrNull;
  }

  @override
  Future<Record?> fetch(String kind, int id) async {
    final ticket = _generation, row = await rawByLegacy(kind, id);
    if (ticket != _generation) throw const RequestCancelledException();
    return row == null ? null : decode(kind, row);
  }

  @override
  Future<void> loadReferences() async {
    final ticket = _generation;
    await Future.wait(
      ['manufacturers', 'categories', 'models'].map((kind) async {
        final rows = await pb.all(kind, expand: expansion);
        if (ticket != _generation) throw const RequestCancelledException();
        _cache[kind] = rows.map((r) => decode(kind, r)).toList();
      }),
    );
  }

  @override
  CatalogReadSession openList(String kind) => _PocketBaseList(this, kind);
  Future<Record> _payload(String kind, Record input) async {
    final data = Map<String, dynamic>.from(
      jsonDecode(jsonEncode(input)) as Map,
    );
    data.remove('id');
    data.remove('pbId');
    data.remove('deletedAt');
    Future<String> related(String k, Object? id) async {
      if (id is! int) {
        throw ValidationException({k: 'Выберите существующую запись'});
      }
      final row = await rawByLegacy(k, id);
      if (row == null || row['deletedAt'] != '') {
        throw ValidationException({k: 'Связанная запись недоступна'});
      }
      return row['id'] as String;
    }

    if (kind == 'models' || kind == 'cars') {
      data['manufacturer'] = await related(
        'manufacturers',
        data.remove('manufacturerId'),
      );
    }
    if (kind == 'cars') {
      data['carModel'] = await related('models', data.remove('modelId'));
    }
    if (kind == 'models') {
      final ids = data.remove('categoryIds') as List? ?? [];
      data['categories'] = await Future.wait(
        ids.map((id) => related('categories', id)),
      );
      data['productionEndYear'] ??= 0;
    }
    data.remove('driverLicense');
    return data;
  }

  @override
  Future<Record> save(String kind, Record data) async {
    final errors = validate(kind, data);
    if (errors.isNotEmpty) throw ValidationException(errors);
    final old = data['id'] == null
        ? null
        : await rawByLegacy(kind, data['id'] as int);
    final payload = await _payload(kind, data);
    if (old == null) payload['legacyId'] = newLegacyId();
    Map<String, dynamic> saved;
    if (kind == 'customers') {
      final id = old?['id'] as String? ?? newPocketBaseId();
      final licenses = old == null
          ? <Record>[]
          : await pb.all('driver_licenses', filter: 'customer=${pbValue(id)}');
      final license = data['driverLicense'] as Map?;
      final requests = <Map<String, dynamic>>[
        {
          'method': old == null ? 'POST' : 'PATCH',
          'url':
              '/api/collections/customers/records${old == null ? '' : '/$id'}',
          'body': {...payload, if (old == null) 'id': id},
        },
      ];
      if (license == null && licenses.isNotEmpty) {
        requests.add({
          'method': 'DELETE',
          'url':
              '/api/collections/driver_licenses/records/${licenses.first['id']}',
        });
      }
      if (license != null) {
        final l = Map<String, dynamic>.from(license)
          ..remove('id')
          ..remove('customerId');
        l['customer'] = id;
        if (licenses.isEmpty) l['legacyId'] = newLegacyId();
        requests.add({
          'method': licenses.isEmpty ? 'POST' : 'PATCH',
          'url':
              '/api/collections/driver_licenses/records${licenses.isEmpty ? '' : '/${licenses.first['id']}'}',
          'body': l,
        });
      }
      late final List<Map<String, dynamic>> result;
      try {
        result = await pb.batch(requests);
      } on ValidationException catch (error) {
        throw ValidationException(
          error.errors.map(
            (key, value) => MapEntry(
              ['number', 'issueDate', 'expiryDate', 'categories'].contains(key)
                  ? 'license.$key'
                  : key,
              value,
            ),
          ),
          error.message,
        );
      }
      saved = Map<String, dynamic>.from(result.first['body'] as Map);
    } else {
      saved = await pb.save(kind, payload, id: old?['id'] as String?);
    }
    // The primary write succeeded. A reference refresh must never repeat a POST.
    final decoded = decode(kind, {...saved, 'expand': old?['expand'] ?? {}});
    try {
      await loadReferences();
      return await fetch(kind, saved['legacyId'] as int) ?? decoded;
    } catch (_) {
      return decoded;
    }
  }

  @override
  Future<void> delete(String kind, int id, {bool permanently = false}) async {
    final row = await rawByLegacy(kind, id);
    if (row == null) throw const NotFoundException();
    if (permanently) {
      await pb.delete(kind, row['id'] as String);
    } else {
      await pb.save(kind, {
        'deletedAt': pbDate(DateTime.now()),
      }, id: row['id'] as String);
    }
    _cards.remove('$kind/$id');
  }

  @override
  Future<void> restore(String kind, int id) async {
    final row = await rawByLegacy(kind, id);
    if (row == null) throw const NotFoundException();
    await pb.save(kind, {'deletedAt': ''}, id: row['id'] as String);
  }

  @override
  Future<int> deleteMany(String kind, Iterable<int> ids) async {
    final records = await Future.wait(
      ids.toSet().map((id) => rawByLegacy(kind, id)),
    );
    if (records.any((r) => r == null)) throw const NotFoundException();
    if (records.isEmpty) return 0;
    await pb.batch([
      for (final record in records)
        {
          'method': 'PATCH',
          'url': '/api/collections/$kind/records/${record!['id']}',
          'body': {'deletedAt': pbDate(DateTime.now())},
        },
    ]);
    for (final record in records) {
      _cards.remove('$kind/${record!['legacyId']}');
    }
    return records.length;
  }

  @override
  Future<Record> overview() async {
    final totals = <String, int>{};
    for (final kind in entityKinds) {
      totals[kind] =
          (await pb.list(
                kind,
                filter: 'deletedAt=""',
                perPage: 1,
              ))['totalItems']
              as int;
    }
    final rows = await pb.all(
      'cars',
      filter: 'deletedAt=""',
      expand: expansion,
    );
    final cars = rows.map((r) => decode('cars', r)).toList();
    final counts = <String, int>{};
    for (final car in cars) {
      final key = '${car['manufacturerId']}';
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return {'totals': totals, 'cars': cars, 'manufacturerCarCounts': counts};
  }

  @override
  void resetSession() {
    _generation++;
    _cache.clear();
    _cards.clear();
  }

  @override
  void close() => pb.client.close();
}

class _PocketBaseList implements CatalogReadSession {
  _PocketBaseList(this.repo, this.kind);
  final PocketBaseCatalogRepository repo;
  final String kind;
  int _generation = 0;
  bool _disposed = false;
  @override
  Future<PageResult<Record>> find(Map<String, dynamic> parameters) async {
    final ticket = ++_generation, session = repo._generation;
    final conditions = <String>[
      if (parameters['includeDeleted'] != 'true') 'deletedAt=""',
    ];
    final search = '${parameters['search'] ?? ''}'.trim();
    final fields = switch (kind) {
      'cars' => ['brand', 'model', 'vin'],
      'customers' => ['firstName', 'lastName', 'email', 'phone'],
      _ => ['name'],
    };
    if (search.isNotEmpty) {
      conditions.add(
        '(${fields.map((f) => '$f ~ ${pbValue(search)}').join(' || ')})',
      );
    }
    const relations = {
      'manufacturerId': 'manufacturer.legacyId',
      'modelId': 'carModel.legacyId',
      'categoryId': 'categories.legacyId',
    };
    for (final key in [
      'manufacturerId',
      'modelId',
      'categoryId',
      'bodyTypeId',
    ]) {
      final v = int.tryParse('${parameters[key]}');
      if (v != null) conditions.add('${relations[key] ?? key}=$v');
    }
    final yearField = kind == 'manufacturers'
        ? 'foundationYear'
        : kind == 'models'
        ? 'productionStartYear'
        : 'year';
    for (final entry in {
      'yearFrom': [yearField, '>='],
      'yearTo': [yearField, '<='],
      'priceFrom': ['price', '>='],
      'priceTo': ['price', '<='],
    }.entries) {
      final n = num.tryParse('${parameters[entry.key]}');
      if (n != null && n.isFinite) {
        conditions.add('${entry.value[0]} ${entry.value[1]} $n');
      }
    }
    if (parameters['country'] != null && parameters['country'] != '') {
      conditions.add('country=${pbValue(parameters['country'])}');
    }
    if (parameters['hasModels'] != null) {
      conditions.add(
        '${kind == 'categories' ? 'models_via_categories' : 'models_via_manufacturer'}.id ${parameters['hasModels'] == 'true' ? '!=' : '='} ""',
      );
    }
    final license = parameters['license'];
    if (['any', 'none', 'valid', 'expired'].contains(license)) {
      conditions.add(
        'driver_licenses_via_customer.id ${license == 'none' ? '=' : '!='} ""',
      );
      if (license == 'valid' || license == 'expired') {
        conditions.add(
          'driver_licenses_via_customer.expiryDate ${license == 'valid' ? '>=' : '<'} ${pbValue(pbDate(DateTime.now().toUtc()))}',
        );
      }
    }
    if (kind == 'customers' && parameters['age'] != null) {
      final now = DateTime.now().toUtc();
      final ages = {
        '18-29': [18, 29],
        '30-59': [30, 59],
        '60+': [60, 150],
      }[parameters['age']];
      if (ages != null) {
        conditions.add(
          'birthDate <= ${pbValue(pbDate(DateTime.utc(now.year - ages[0], now.month, now.day)))}',
        );
        conditions.add(
          'birthDate > ${pbValue(pbDate(DateTime.utc(now.year - ages[1] - 1, now.month, now.day)))}',
        );
      }
    }
    final sortText = '${parameters['sort'] ?? 'name,asc'}'.split(',');
    final allowed = switch (kind) {
      'cars' => ['brand', 'model', 'year', 'price', 'horsepower'],
      'manufacturers' => ['name', 'country', 'foundationYear'],
      'customers' => ['name', 'email', 'birthDate'],
      _ => ['name', 'productionStartYear'],
    };
    var field = allowed.contains(sortText.first)
        ? sortText.first
        : allowed.first;
    if (kind == 'customers' && field == 'name') field = 'lastName';
    final sort =
        '${sortText.length > 1 && sortText[1] == 'desc' ? '-' : ''}$field,legacyId';
    final size = int.tryParse('${parameters['size']}') ?? 10;
    final page = int.tryParse('${parameters['page']}') ?? 1;
    final data = await repo.pb.list(
      kind,
      filter: conditions.join(' && '),
      sort: sort,
      page: page,
      perPage: size,
      expand: PocketBaseCatalogRepository.expansion,
    );
    if (_disposed || ticket != _generation || session != repo._generation) {
      throw const RequestCancelledException();
    }
    return PageResult(
      items: (data['items'] as List)
          .cast<Record>()
          .map((r) => repo.decode(kind, r))
          .toList(),
      page: data['page'] as int,
      size: size,
      total: data['totalItems'] as int,
    );
  }

  @override
  void cancel() {
    _generation++;
  }

  @override
  void dispose() {
    _disposed = true;
    cancel();
  }
}
