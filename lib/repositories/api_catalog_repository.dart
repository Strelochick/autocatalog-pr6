import 'dart:convert';
import '../core/api_client.dart';
import '../core/api_exceptions.dart';
import '../core/lookup_cache.dart';
import '../models/car.dart';
import '../models/car_model.dart';
import '../models/category.dart';
import '../models/customer.dart';
import '../models/manufacturer.dart';
import '../models/page_result.dart';
import '../utils/entity_validation.dart';
import 'catalog_repository.dart';
import 'remote_catalog_repository.dart';

const referenceKinds = ['manufacturers', 'models', 'categories'];
Record _copy(Record value) =>
    Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);

Record decodeApiRecord(String kind, dynamic value) {
  if (value is! Map<String, dynamic>) throw const InvalidResponseException();
  try {
    final requiredFields = switch (kind) {
      'cars' => [
        'id',
        'manufacturerId',
        'modelId',
        'vin',
        'year',
        'bodyTypeId',
        'price',
        'horsepower',
      ],
      'manufacturers' => ['id', 'name', 'country', 'foundationYear'],
      'models' => [
        'id',
        'manufacturerId',
        'name',
        'productionStartYear',
        'categoryIds',
      ],
      'categories' => ['id', 'name'],
      'customers' => ['id', 'firstName', 'lastName', 'email', 'birthDate'],
      _ => throw const FormatException(),
    };
    if (requiredFields.any((key) => value[key] == null)) {
      throw const FormatException();
    }
    for (final field in [
      'name',
      'country',
      'firstName',
      'lastName',
      'email',
      'vin',
      'brand',
      'model',
    ]) {
      if (value[field] != null && value[field] is! String) {
        throw const FormatException();
      }
    }
    for (final field in ['deletedAt', 'birthDate', 'issueDate', 'expiryDate']) {
      if (value[field] != null &&
          (value[field] is! String ||
              DateTime.tryParse(value[field] as String) == null)) {
        throw const FormatException();
      }
    }
    for (final field in [
      'year',
      'bodyTypeId',
      'price',
      'horsepower',
      'foundationYear',
      'productionStartYear',
      'productionEndYear',
      'engineVolume',
      'mileage',
    ]) {
      if (value[field] != null &&
          (num.tryParse('${value[field]}')?.isFinite != true)) {
        throw const FormatException();
      }
    }
    if (kind == 'models' && value['categoryIds'] is! List) {
      throw const FormatException();
    }
    for (final field in [
      'year',
      'bodyTypeId',
      'horsepower',
      'foundationYear',
      'productionStartYear',
      'productionEndYear',
      'mileage',
    ]) {
      if (value[field] != null) {
        final number = num.parse('${value[field]}');
        if (number != number.toInt()) throw const FormatException();
      }
    }
    final result = switch (kind) {
      'cars' => Car.fromJson(value).toJson(),
      'manufacturers' => Manufacturer.fromJson(value).toJson(),
      'models' => CarModel.fromJson(value).toJson(),
      'categories' => Category.fromJson(value).toJson(),
      'customers' => Customer.fromJson(value).toJson(),
      _ => throw const FormatException(),
    };
    if (kind == 'customers' && value['driverLicense'] != null) {
      final license = value['driverLicense'];
      if (license is! Map ||
          license['customerId'] != result['id'] ||
          license['categories'] is! List ||
          DateTime.tryParse('${license['issueDate']}') == null ||
          DateTime.tryParse('${license['expiryDate']}') == null) {
        throw const FormatException();
      }
    }
    return result;
  } on FormatException {
    throw const InvalidResponseException();
  } on TypeError {
    throw const InvalidResponseException();
  }
}

class ApiCatalogRepository
    implements RemoteCatalogRepository, SessionScopedRepository {
  int _sessionGeneration = 0;
  @override
  void resetSession() {
    _sessionGeneration++;
    for (final session in _sessions.toList()) {
      session.cancel();
    }
    _lookups.clear();
    _overview.clear();
    _references.clear();
    _cards.clear();
    for (final kind in referenceKinds) {
      _referenceVersions[kind] = (_referenceVersions[kind] ?? 0) + 1;
    }
  }

  final ApiClient client;
  final Map<String, dynamic> diagnostics;
  final _lookups = LookupCache<String, List<Record>>();
  final _overview = LookupCache<String, Record>();
  final _references = <String, List<Record>>{};
  final _referenceVersions = <String, int>{};
  final _cards = <String, Record>{};
  final _sessions = <_ApiCatalogSession>{};
  ApiCatalogRepository(this.client, {this.diagnostics = const {}});
  @override
  String? get notice => null;
  @override
  List<Record> all(String kind) =>
      (_references[kind] ?? <Record>[]).map(_copy).toList();
  @override
  Record? byId(String kind, int id) {
    final row =
        _cards['$kind/$id'] ??
        _references[kind]?.where((r) => r['id'] == id).firstOrNull;
    return row == null ? null : _copy(row);
  }

  void _remember(String kind, Record row) {
    _cards['$kind/${row['id']}'] = _copy(row);
    if (_cards.length > 32) _cards.remove(_cards.keys.first);
  }

  @override
  Map<String, String> validate(String kind, Record data) =>
      validateEntity(kind, data, all);
  @override
  CatalogReadSession openList(String kind) {
    if (!entityKinds.contains(kind)) throw ArgumentError.value(kind);
    final session = _ApiCatalogSession(this, kind);
    _sessions.add(session);
    return session;
  }

  @override
  Future<Record?> fetch(String kind, int id) async {
    final generation = _sessionGeneration;
    try {
      final row = decodeApiRecord(kind, await client.read('$kind/$id'));
      if (generation != _sessionGeneration) {
        throw const RequestCancelledException();
      }
      _remember(kind, row);
      return _copy(row);
    } on NotFoundException {
      if (generation != _sessionGeneration) {
        throw const RequestCancelledException();
      }
      _cards.remove('$kind/$id');
      return null;
    }
  }

  @override
  Future<void> loadReferences() async {
    final generation = _sessionGeneration;
    await Future.wait(
      referenceKinds.map((kind) async {
        while (true) {
          final version = _referenceVersions[kind] ?? 0;
          final records = await _lookups.get(kind, () async {
            final data = await client.read('$kind/lookup');
            if (data is! Map || data['items'] is! List) {
              throw const InvalidResponseException();
            }
            return (data['items'] as List)
                .map((r) => decodeApiRecord(kind, r))
                .toList();
          });
          if (generation != _sessionGeneration) {
            throw const RequestCancelledException();
          }
          if (version != (_referenceVersions[kind] ?? 0)) continue;
          _references[kind] = records;
          break;
        }
      }),
    );
  }

  @override
  Future<Record> overview() => _overview.get('overview', () async {
    final data = await client.read('overview');
    if (data is! Map<String, dynamic> ||
        data['totals'] is! Map ||
        data['cars'] is! List ||
        data['manufacturerCarCounts'] is! Map) {
      throw const InvalidResponseException();
    }
    for (final k in entityKinds) {
      final n = data['totals'][k];
      if (n is! int || n < 0) throw const InvalidResponseException();
    }
    return {
      ...data,
      'cars': (data['cars'] as List)
          .map((r) => decodeApiRecord('cars', r))
          .toList(),
    };
  });
  void _invalidate(String kind, [int? id]) {
    if (referenceKinds.contains(kind)) {
      _referenceVersions[kind] = (_referenceVersions[kind] ?? 0) + 1;
      _lookups.invalidate(kind);
      _references.remove(kind);
    }
    if (kind == 'manufacturers' || kind == 'models') _cards.clear();
    if (id != null) _cards.remove('$kind/$id');
    _overview.clear();
  }

  @override
  Future<Record> save(String kind, Record data) async {
    final id = data['id'];
    final payload = _copy(data)
      ..remove('id')
      ..remove('deletedAt')
      ..remove('brand')
      ..remove('model');
    if (payload['driverLicense'] case final Map license) {
      license.remove('id');
      license.remove('customerId');
    }
    final response = await client.request(
      id == null ? 'POST' : 'PUT',
      id == null ? kind : '$kind/$id',
      data: payload,
    );
    final saved = decodeApiRecord(kind, response);
    _invalidate(kind, id as int?);
    // Read the authoritative card after writing. A refresh failure must not
    // make a successful POST look retryable and create a duplicate.
    _remember(kind, saved);
    return _copy(saved);
  }

  @override
  Future<void> delete(String kind, int id, {bool permanently = false}) async {
    await client.request(
      'DELETE',
      '$kind/$id',
      query: permanently ? {'hard': true} : null,
    );
    _invalidate(kind, id);
  }

  @override
  Future<void> restore(String kind, int id) async {
    await client.request('POST', '$kind/$id/restore');
    _invalidate(kind, id);
  }

  @override
  Future<int> deleteMany(String kind, Iterable<int> ids) async {
    final data = await client.request(
      'POST',
      '$kind/bulk-delete',
      data: {'ids': ids.toSet().toList()},
    );
    if (data is! Map ||
        data['deleted'] is! int ||
        (data['deleted'] as int) < 0) {
      throw const InvalidResponseException();
    }
    _invalidate(kind);
    _cards.removeWhere((key, _) => key.startsWith('$kind/'));
    return data['deleted'] as int;
  }

  @override
  void close() {
    for (final s in _sessions.toList()) {
      s.dispose();
    }
    client.close();
  }
}

class _ApiCatalogSession implements CatalogReadSession {
  final ApiCatalogRepository repository;
  final String kind;
  late final _channel = ApiReadChannel(repository.client);
  _ApiCatalogSession(this.repository, this.kind);
  @override
  Future<PageResult<Record>> find(Map<String, dynamic> parameters) async {
    final data = await _channel.read(
      kind,
      query: {...parameters, ...repository.diagnostics},
    );
    if (data is! Map ||
        data['items'] is! List ||
        data['page'] is! int ||
        data['size'] is! int ||
        data['total'] is! int ||
        data['page'] < 1 ||
        ![10, 25, 50].contains(data['size']) ||
        data['total'] < 0 ||
        (data['items'] as List).length > data['size']) {
      throw const InvalidResponseException();
    }
    return PageResult(
      items: (data['items'] as List)
          .map((r) => decodeApiRecord(kind, r))
          .toList(),
      page: data['page'] as int,
      size: data['size'] as int,
      total: data['total'] as int,
    );
  }

  @override
  void cancel() => _channel.cancel();
  @override
  void dispose() {
    _channel.dispose();
    repository._sessions.remove(this);
  }
}
