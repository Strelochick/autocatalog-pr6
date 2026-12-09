import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calc_web/models/car.dart';
import 'package:calc_web/models/manufacturer.dart';
import 'package:calc_web/models/car_model.dart';
import 'package:calc_web/models/category.dart';
import 'package:calc_web/models/customer.dart';
import 'package:calc_web/models/driver_license.dart';
import 'package:calc_web/models/entity_query.dart';
import 'package:calc_web/repositories/catalog_repository.dart';
import 'package:calc_web/repositories/persistent_catalog_repository.dart';
import 'package:calc_web/repositories/persistent_adapters.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/models/manufacturer_query.dart';
import 'package:calc_web/services/storage_service.dart';
import 'package:calc_web/state/catalog_store.dart';
import 'package:calc_web/state/entity_list_notifier.dart';
import 'package:calc_web/utils/validators.dart';

class MemoryStorage implements StorageService {
  final Map<String, String> data = {};
  bool fail = false;
  @override
  String? read(String key) => data[key];
  @override
  Future<void> write(String key, String value) async {
    if (fail) throw StateError('Quota exceeded');
    data[key] = value;
  }
}

Record carDraft(
  PersistentCatalogRepository r, {
  String vin = 'WBAAA000000000999',
}) => {...r.all('cars').first, 'vin': vin}..remove('id');
Record customerDraft({
  String email = 'test@example.test',
  bool license = false,
}) => {
  'firstName': 'Антон',
  'lastName': 'Тестов',
  'email': email,
  'phone': '+7 900 000-00-02',
  'birthDate': '1990-06-15',
  if (license)
    'driverLicense': {
      'number': 'DEMO-123456',
      'issueDate': '2015-01-01',
      'expiryDate': '2020-01-01',
      'categories': ['B'],
    },
};

void main() {
  late MemoryStorage storage;
  late PersistentCatalogRepository repo;
  setUp(() async {
    storage = MemoryStorage();
    repo = await PersistentCatalogRepository.open(storage);
  });
  test(
    'extended deterministic seed meets the requested sizes and validates',
    () {
      expect(repo.all('cars').length, greaterThanOrEqualTo(30));
      expect(repo.all('manufacturers').length, greaterThanOrEqualTo(10));
      expect(repo.all('models').length, greaterThanOrEqualTo(20));
      expect(repo.all('categories').length, greaterThanOrEqualTo(8));
      expect(repo.all('customers').length, greaterThanOrEqualTo(12));
      for (final k in entityKinds) {
        for (final row in repo.all(k)) {
          expect(repo.validate(k, row), isEmpty, reason: '$k ${row['id']}');
        }
      }
    },
  );
  test('six models JSON roundtrip and copyWith', () {
    final c = Car.fromJson(repo.all('cars').first);
    expect(Car.fromJson(c.toJson()).toJson(), c.toJson());
    expect(c.copyWith(mileage: 55).mileage, 55);
    final m = Manufacturer.fromJson(repo.all('manufacturers').first);
    expect(Manufacturer.fromJson(m.toJson()).toJson(), m.toJson());
    expect(
      m.copyWith(website: 'https://example.test').website,
      'https://example.test',
    );
    final model = CarModel.fromJson(repo.all('models').first);
    expect(CarModel.fromJson(model.toJson()).toJson(), model.toJson());
    expect(model.copyWith(categoryIds: [1, 2]).categoryIds, [1, 2]);
    final cat = Category.fromJson(repo.all('categories').first);
    expect(Category.fromJson(cat.toJson()).toJson(), cat.toJson());
    expect(cat.copyWith(name: 'Тест').name, 'Тест');
    final l = DriverLicense(
      id: 1,
      customerId: 1,
      number: 'TEST-123',
      issueDate: DateTime(2015),
      expiryDate: DateTime(2020),
      categories: ['B'],
    );
    expect(DriverLicense.fromJson(l.toJson()).toJson(), l.toJson());
    expect(l.copyWith(number: 'TEST-456').number, 'TEST-456');
    final customer = Customer.fromJson({
      ...customerDraft(),
      'id': 1,
      'driverLicense': l.toJson(),
    });
    expect(Customer.fromJson(customer.toJson()).toJson(), customer.toJson());
    expect(customer.copyWith(clearDriverLicense: true).driverLicense, isNull);
  });
  test('optional nulls, numeric conversions, invalid required IDs', () {
    expect(
      Car.fromJson({
        'id': 1,
        'manufacturerId': 1,
        'price': '25.5',
        'horsepower': 123.0,
      }).price,
      25.5,
    );
    expect(Manufacturer.fromJson({'id': 1, 'name': null}).name, '');
    expect(
      CarModel.fromJson({
        'id': 1,
        'manufacturerId': 1,
        'categoryIds': null,
      }).categoryIds,
      isEmpty,
    );
    expect(Category.fromJson({'id': 1, 'deletedAt': 'bad'}).isDeleted, false);
    expect(
      Customer.fromJson({'id': 1, 'driverLicense': null}).driverLicense,
      isNull,
    );
    expect(
      DriverLicense.fromJson({'id': 1, 'customerId': 1}).categories,
      isEmpty,
    );
    expect(
      () => Car.fromJson({'id': null, 'manufacturerId': 1}),
      throwsFormatException,
    );
    expect(
      () => CarModel.fromJson({'id': 1, 'manufacturerId': -1}),
      throwsFormatException,
    );
  });
  test('preferences storage survives a new repository instance', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = PreferencesStorage(await SharedPreferences.getInstance());
    final first = await PersistentCatalogRepository.open(prefs);
    final created = await first.save('cars', carDraft(first));
    final reopened = await PersistentCatalogRepository.open(prefs);
    expect(reopened.byId('cars', created['id'] as int)?['vin'], created['vin']);
  });
  test(
    'update and restart retain values and stable next IDs after hard delete',
    () async {
      final c = await repo.save('cars', carDraft(repo));
      await repo.save('cars', {...c, 'price': 555555, 'mileage': 123});
      repo = await PersistentCatalogRepository.open(storage);
      expect(repo.byId('cars', c['id'] as int)?['mileage'], 123);
      await repo.delete('cars', c['id'] as int, permanently: true);
      repo = await PersistentCatalogRepository.open(storage);
      final next = await repo.save('cars', carDraft(repo));
      expect(next['id'] as int, greaterThan(c['id'] as int));
    },
  );
  test('empty lists do not get seeded again', () async {
    for (final k in [
      'cars',
      'models',
      'categories',
      'manufacturers',
      'customers',
    ]) {
      for (final r in repo.all(k)) {
        await repo.delete(k, r['id'] as int, permanently: true);
      }
    }
    repo = await PersistentCatalogRepository.open(storage);
    for (final k in entityKinds) {
      expect(repo.all(k), isEmpty);
    }
  });
  test(
    'legacy v1 migrates cars manufacturers and creates consistent models',
    () async {
      final oldCar = {...repo.all('cars').first}..remove('modelId');
      final legacy = MemoryStorage();
      legacy.data['autocatalog_data_v1'] = jsonEncode({
        'version': 1,
        'cars': [oldCar],
        'manufacturers': repo.all('manufacturers'),
      });
      final migrated = await PersistentCatalogRepository.open(legacy);
      expect(migrated.notice, contains('Формат обновлён'));
      expect(migrated.all('cars').single['vin'], oldCar['vin']);
      expect(
        migrated.all('models').single['id'],
        migrated.all('cars').single['modelId'],
      );
      expect(
        legacy.data.keys.any((k) => k.startsWith('autocatalog_backup_')),
        true,
      );
      final restart = await PersistentCatalogRepository.open(legacy);
      expect(restart.notice, isNull);
    },
  );
  for (final raw in [
    '{broken',
    '{"version":999}',
    '{"version":2,"entities":{"cars":[{"id":null}]}}',
  ]) {
    test('corrupt JSON is backed up without app crash: $raw', () async {
      storage.data[PersistentCatalogRepository.storageKey] = raw;
      final recovered = await PersistentCatalogRepository.open(storage);
      expect(recovered.notice, contains('Исходный JSON сохранён'));
      expect(storage.data.values, contains(raw));
      expect(recovered.all('cars'), isEmpty);
    });
  }
  test('failed writes leave data and ID counters unchanged', () async {
    final before = repo.all('cars');
    storage.fail = true;
    await expectLater(repo.save('cars', carDraft(repo)), throwsStateError);
    expect(repo.all('cars'), before);
    storage.fail = false;
    final saved = await repo.save('cars', carDraft(repo));
    expect(saved['id'], 31);
  });
  test('concurrent writes are serialized and cannot duplicate VIN', () async {
    final results = await Future.wait([
      for (var i = 0; i < 2; i++)
        repo
            .save('cars', carDraft(repo))
            .then<Object>((r) => r, onError: (Object e) => e),
    ]);
    expect(results.whereType<ValidationException>().length, 1);
    expect(repo.all('cars').length, 31);
  });
  test(
    'VIN uniqueness ignores case spaces current ID and includes archived',
    () async {
      final c = repo.all('cars').first;
      await repo.save('cars', {...c, 'price': 123456});
      await repo.delete('cars', c['id'] as int);
      await expectLater(
        repo.save(
          'cars',
          carDraft(repo, vin: ' ${c['vin'].toString().toLowerCase()} '),
        ),
        throwsA(
          isA<ValidationException>().having(
            (e) => e.errors,
            'field errors',
            contains('vin'),
          ),
        ),
      );
    },
  );
  test('email and license uniqueness and self update', () async {
    final c = await repo.save('customers', customerDraft(license: true));
    await repo.save('customers', {...c, 'address': 'Вымышленная улица'});
    await expectLater(
      repo.save('customers', customerDraft(email: ' TEST@EXAMPLE.TEST ')),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.errors,
          'email',
          contains('email'),
        ),
      ),
    );
    await expectLater(
      repo.save(
        'customers',
        customerDraft(email: 'other@example.test', license: true),
      ),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.errors,
          'license',
          contains('license.number'),
        ),
      ),
    );
  });
  test('repository enforces required ranges formats and cross field dates', () {
    final e = repo.validate('cars', {
      'vin': 'IOQ',
      'price': -1,
      'year': 1800,
      'horsepower': 0,
      'mileage': -1,
    });
    for (final k in [
      'vin',
      'price',
      'year',
      'horsepower',
      'mileage',
      'modelId',
      'manufacturerId',
      'bodyTypeId',
    ]) {
      expect(e, contains(k));
    }
    final customer = repo.validate('customers', {
      ...customerDraft(),
      'email': 'bad',
      'birthDate': '${DateTime.now().year - 17}-01-01',
    });
    expect(customer, contains('email'));
    expect(customer, contains('birthDate'));
    expect(Validators.date('2025-02-31'), isNotNull);
    expect(Validators.date('2024-02-29'), isNull);
    expect(Validators.numberRange(0, 10)('NaN'), isNotNull);
  });
  test('electric engine volume can be empty', () {
    expect(
      repo.validate('cars', {
        ...repo.all('cars').last,
        'fuelType': 'Электричество',
        'engineVolume': '',
      }),
      isEmpty,
    );
  });
  test(
    'model categories must exist and manufacturer must agree with car',
    () async {
      final c = carDraft(repo);
      expect(
        repo.validate('cars', {...c, 'manufacturerId': 2}),
        contains('modelId'),
      );
      final model = repo.all('models').first;
      expect(
        repo.validate('models', {...model, 'categoryIds': []}),
        contains('categoryIds'),
      );
      expect(
        repo.validate('models', {
          ...model,
          'categoryIds': [999],
        }),
        contains('categoryIds'),
      );
      final saved = await repo.save('models', {
        ...model,
        'categoryIds': [1, 2, 3],
      });
      expect(saved['categoryIds'], [1, 2, 3]);
      expect(
        repo.validate('models', {...model, 'productionEndYear': 1800}),
        contains('productionEndYear'),
      );
      expect(
        repo.validate('models', {...model, 'manufacturerId': 2}),
        contains('manufacturerId'),
      );
    },
  );
  test(
    'deletion protects all relation types including archived references',
    () async {
      await expectLater(
        repo.delete('manufacturers', 1),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'counts',
            contains('моделей: 3'),
          ),
        ),
      );
      await repo.delete('cars', 1);
      await expectLater(
        repo.delete('models', 1, permanently: true),
        throwsStateError,
      );
      await expectLater(repo.delete('categories', 2), throwsStateError);
      await expectLater(
        repo.deleteMany('manufacturers', [1, 2]),
        throwsStateError,
      );
      expect(repo.byId('manufacturers', 1)?['deletedAt'], isNull);
    },
  );
  test('soft delete restore hard delete and batch persist', () async {
    expect(await repo.deleteMany('cars', [1, 2, 2, 999]), 2);
    repo = await PersistentCatalogRepository.open(storage);
    expect(repo.byId('cars', 1)?['deletedAt'], isNotNull);
    await repo.restore('cars', 1);
    await repo.delete('cars', 2, permanently: true);
    repo = await PersistentCatalogRepository.open(storage);
    expect(repo.byId('cars', 1)?['deletedAt'], isNull);
    expect(repo.byId('cars', 2), isNull);
  });
  test('customer nested license CRUD keeps one to one identity', () async {
    var c = await repo.save('customers', customerDraft(license: true));
    final id = c['id'] as int;
    expect((c['driverLicense'] as Map)['customerId'], id);
    final licenseId = (c['driverLicense'] as Map)['id'];
    c = await repo.save('customers', {
      ...c,
      'driverLicense': {...c['driverLicense'] as Map, 'number': 'CHANGED-123'},
    });
    expect((c['driverLicense'] as Map)['id'], licenseId);
    await repo.delete('customers', id);
    await repo.restore('customers', id);
    expect(repo.byId('customers', id)?['driverLicense'], isNotNull);
    c = await repo.save('customers', {...c, 'driverLicense': null});
    expect(c['driverLicense'], isNull);
    await repo.delete('customers', id, permanently: true);
    expect(repo.byId('customers', id), isNull);
  });
  test('all entity CRUD and reference display name updates', () async {
    for (final k in ['manufacturers', 'categories']) {
      final d = k == 'manufacturers'
          ? <String, dynamic>{
              'name': 'Тестовый бренд',
              'country': 'Тестовая страна',
              'foundationYear': 2000,
            }
          : <String, dynamic>{'name': 'Тестовая категория'};
      var r = await repo.save(k, d);
      r = await repo.save(k, {...r, 'description': 'Изменено'});
      expect(r['description'], 'Изменено');
      await repo.delete(k, r['id'] as int);
      await repo.restore(k, r['id'] as int);
      await repo.delete(k, r['id'] as int, permanently: true);
    }
    final model = await repo.save('models', {
      'name': 'Новая модель',
      'manufacturerId': 1,
      'productionStartYear': 2020,
      'categoryIds': [1, 2],
    });
    await repo.delete('models', model['id'] as int);
    await repo.restore('models', model['id'] as int);
    await repo.delete('models', model['id'] as int, permanently: true);
    await repo.save('manufacturers', {
      ...repo.byId('manufacturers', 1)!,
      'name': 'BMW TEST',
    });
    expect(repo.byId('cars', 1)?['brand'], 'BMW TEST');
  });
  test('PR2 adapters retain extended filters sorting and pagination', () async {
    final cars = PersistentCarRepository(repo),
        makers = PersistentManufacturerRepository(repo);
    expect((await cars.find(const CarQuery(modelId: 1))).total, 1);
    expect(
      (await cars.find(
        const CarQuery(priceFrom: 10000000),
      )).items.every((c) => c.price >= 10000000),
      true,
    );
    expect(
      (await makers.find(
        const ManufacturerQuery(country: 'Япония', hasModels: true),
      )).total,
      3,
    );
    final q = CarQuery.fromUri(
      Uri.parse('/cars?modelId=1&priceFrom=10&priceTo=100'),
    );
    expect(CarQuery.fromUri(q.toUri()).priceTo, 100);
    final mq = ManufacturerQuery.fromUri(
      Uri.parse('/manufacturers?country=Германия&hasModels=true&yearFrom=1900'),
    );
    expect(ManufacturerQuery.fromUri(mq.toUri()).yearFrom, 1900);
  });
  test('new catalogs filter search sort pagination and URL roundtrip', () async {
    final store = CatalogStore(repo),
        list = EntityListNotifier(CatalogStore(repo), 'models');
    addTearDown(store.dispose);
    addTearDown(list.dispose);
    addTearDown(list.store.dispose);
    final q = EntityQuery.fromUri(
      'models',
      Uri.parse(
        '/models?manufacturerId=1&categoryId=2&yearFrom=2000&sort=productionStartYear,desc&size=10&page=999',
      ),
    );
    final result = await list.find(q);
    expect(result.total, 3);
    expect(result.page, 1);
    expect(EntityQuery.fromUri('models', q.toUri()).toUri(), q.toUri());
    expect((await list.find(q.copyWith(search: 'X5'))).total, 1);
    for (var i = 0; i < 12; i++) {
      await repo.save('categories', {'name': 'Дополнительная $i'});
    }
    final cats = EntityListNotifier(store, 'categories');
    addTearDown(cats.dispose);
    expect(
      (await cats.find(
        const EntityQuery(kind: 'categories', page: 2),
      )).items.length,
      10,
    );
    expect(
      (await cats.find(
        const EntityQuery(kind: 'categories', filters: {'hasModels': 'false'}),
      )).total,
      greaterThan(0),
    );
    final clients = EntityListNotifier(store, 'customers');
    addTearDown(clients.dispose);
    await repo.save('customers', customerDraft(license: true));
    expect(
      (await clients.find(
        const EntityQuery(kind: 'customers', filters: {'license': 'expired'}),
      )).total,
      3,
    );
    expect(
      (await clients.find(
        const EntityQuery(kind: 'customers', filters: {'age': '30-59'}),
      )).total,
      11,
    );
  });
}
