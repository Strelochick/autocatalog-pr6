import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/core/api_client.dart';
import 'package:calc_web/core/api_exceptions.dart';
import 'package:calc_web/models/car_query.dart';
import 'package:calc_web/repositories/api_adapters.dart';
import 'package:calc_web/repositories/api_catalog_repository.dart';

class RepositoryAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions) respond;
  final requests = <RequestOptions>[];
  RepositoryAdapter(this.respond);
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody response(Object body, [int code = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  code,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);
void main() {
  final seed =
      jsonDecode(File('api/seed.json').readAsStringSync())
          as Map<String, dynamic>;
  late RepositoryAdapter adapter;
  late ApiCatalogRepository catalog;
  void setup(Future<ResponseBody> Function(RequestOptions) respond) {
    final dio = Dio();
    adapter = RepositoryAdapter(respond);
    dio.httpClientAdapter = adapter;
    catalog = ApiCatalogRepository(
      ApiClient(
        baseUrl: 'http://localhost:8080/api',
        dio: dio,
        retryDelay: Duration.zero,
        logger: (_) {},
      ),
    );
    addTearDown(catalog.close);
  }

  test('list deserializes typed cars and retains server totals', () async {
    setup(
      (_) async => response({
        'items': seed['cars'].take(10).toList(),
        'page': 2,
        'size': 10,
        'total': 30,
      }),
    );
    final page = await ApiCarRepository(catalog).find(const CarQuery(page: 2));
    expect(page.total, 30);
    expect(page.page, 2);
    expect(page.items.first.manufacturerId, 1);
    expect(
      catalog.all('cars'),
      isEmpty,
      reason: 'The main catalog is not accumulated locally',
    );
  });
  test('search, all filters, sorting and pagination are sent to API', () async {
    setup(
      (_) async => response({'items': [], 'page': 2, 'size': 25, 'total': 30}),
    );
    await ApiCarRepository(catalog).find(
      const CarQuery(
        search: 'BMW',
        manufacturerId: 1,
        modelId: 2,
        bodyTypeId: 3,
        yearFrom: 2000,
        yearTo: 2025,
        priceFrom: 100,
        priceTo: 200,
        sortField: 'year',
        sortAscending: false,
        page: 2,
        size: 25,
        includeDeleted: true,
      ),
    );
    final q = adapter.requests.single.queryParameters;
    expect(q, containsPair('search', 'BMW'));
    expect(q, containsPair('manufacturerId', '1'));
    expect(q, containsPair('modelId', '2'));
    expect(q, containsPair('bodyTypeId', '3'));
    expect(q, containsPair('sort', 'year,desc'));
    expect(q, containsPair('page', '2'));
    expect(q, containsPair('size', '25'));
    expect(q, containsPair('includeDeleted', 'true'));
    expect(q, containsPair('priceFrom', '100.0'));
    expect(q, containsPair('yearTo', '2025'));
  });
  test('422 preserves field errors and performs a single POST', () async {
    setup(
      (_) async => response({
        'message': 'Уникальность',
        'errors': {'vin': 'VIN занят'},
      }, 422),
    );
    await expectLater(
      catalog.save('cars', {}),
      throwsA(
        isA<ValidationException>().having(
          (e) => e.errors['vin'],
          'vin',
          'VIN занят',
        ),
      ),
    );
    expect(adapter.requests.single.method, 'POST');
  });
  test('offline read is a NetworkException after three attempts', () async {
    setup(
      (o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'Offline',
      ),
    );
    await expectLater(
      catalog.openList('cars').find({}),
      throwsA(isA<NetworkException>()),
    );
    expect(adapter.requests.length, 3);
  });
  test('409 deletion produces ConflictException', () async {
    setup((_) async => response({'message': 'Связаны модели'}, 409));
    await expectLater(
      catalog.delete('manufacturers', 1),
      throwsA(
        isA<ConflictException>().having(
          (e) => e.message,
          'message',
          'Связаны модели',
        ),
      ),
    );
    expect(adapter.requests.single.method, 'DELETE');
  });
  test('create strips server fields and uses server-assigned id', () async {
    setup((_) async => response({...seed['cars'][0] as Map, 'id': 101}, 201));
    final data = Map<String, dynamic>.from(seed['cars'][0] as Map)
      ..remove('id');
    final saved = await catalog.save('cars', data);
    final payload = adapter.requests.single.data as Map;
    for (final key in ['id', 'brand', 'model', 'deletedAt']) {
      expect(payload.containsKey(key), isFalse);
    }
    expect(saved['id'], 101);
    expect(catalog.byId('cars', 101)?['vin'], data['vin']);
  });
  test('create is not retried during connection failure', () async {
    setup(
      (o) async => throw DioException.connectionError(
        requestOptions: o,
        reason: 'Offline',
      ),
    );
    await expectLater(
      catalog.save('categories', {'name': 'Test'}),
      throwsA(isA<NetworkException>()),
    );
    expect(adapter.requests.length, 1);
  });
  test(
    'lookup cache coalesces parallel loads and invalidates changed kind',
    () async {
      setup((o) async {
        final parts = o.uri.pathSegments;
        final kind = parts[parts.length - 2];
        if (o.method == 'POST') {
          return response({
            'id': 100,
            'name': 'Новая категория',
            'description': '',
            'deletedAt': null,
          }, 201);
        }
        return response({'items': seed[kind]});
      });
      await Future.wait([catalog.loadReferences(), catalog.loadReferences()]);
      await catalog.loadReferences();
      expect(adapter.requests.length, 3);
      expect(catalog.all('models').length, 24);
      await catalog.save('categories', {'name': 'Новая категория'});
      await catalog.loadReferences();
      expect(
        adapter.requests
            .where((r) => r.uri.path.endsWith('categories/lookup'))
            .length,
        2,
      );
      expect(
        adapter.requests
            .where((r) => r.uri.path.endsWith('models/lookup'))
            .length,
        1,
      );
    },
  );
  test('lookup failures are retryable on next form open', () async {
    var fail = true;
    setup((o) async {
      if (fail) return response({'message': 'Ошибка'}, 500);
      final kind = o.uri.pathSegments[1];
      return response({'items': seed[kind]});
    });
    await expectLater(
      catalog.loadReferences(),
      throwsA(isA<ServerException>()),
    );
    fail = false;
    await catalog.loadReferences();
    expect(catalog.all('models'), hasLength(24));
  });
  test(
    'hard delete, restore and bulk delete use exact contract and handle 204',
    () async {
      setup(
        (o) async => o.uri.path.endsWith('bulk-delete')
            ? response({'deleted': 2})
            : ResponseBody.fromString('', 204),
      );
      await catalog.delete('cars', 1, permanently: true);
      await catalog.restore('cars', 1);
      expect(await catalog.deleteMany('cars', [1, 2, 2]), 2);
      expect(adapter.requests[0].queryParameters, {'hard': true});
      expect(adapter.requests[1].uri.path, '/api/cars/1/restore');
      expect(adapter.requests[2].data, {
        'ids': [1, 2],
      });
    },
  );
  test('missing card returns null and does not invent a record', () async {
    setup((_) async => response({'message': 'Нет записи'}, 404));
    expect(await catalog.fetch('cars', 999), isNull);
  });
  test('malformed record and page metadata cause controlled errors', () async {
    setup(
      (_) async => response({
        'items': [
          {'id': 1},
        ],
        'page': 1,
        'size': 10,
        'total': 1,
      }),
    );
    await expectLater(
      catalog.openList('cars').find({}),
      throwsA(isA<InvalidResponseException>()),
    );
    expect(
      () => decodeApiRecord('models', {'id': 2, 'manufacturerId': null}),
      throwsA(isA<InvalidResponseException>()),
    );
    expect(
      () => decodeApiRecord('customers', {
        'id': 1,
        'firstName': 'Имя',
        'lastName': 'Фамилия',
        'email': 'test@example.test',
        'birthDate': 'invalid',
      }),
      throwsA(isA<InvalidResponseException>()),
    );
  });
  test(
    'a superseded repository result is cancelled before it can be displayed',
    () async {
      final started = Completer<void>(),
          oldResponse = Completer<ResponseBody>();
      setup((o) async {
        if (o.queryParameters['search'] == 'old') {
          started.complete();
          return oldResponse.future;
        }
        return response({'items': [], 'page': 1, 'size': 10, 'total': 0});
      });
      final list = catalog.openList('cars');
      final old = list.find({'search': 'old'});
      final check = expectLater(old, throwsA(isA<RequestCancelledException>()));
      await started.future;
      final current = await list.find({'search': 'new'});
      oldResponse.complete(
        response({
          'items': seed['cars'].take(10).toList(),
          'page': 1,
          'size': 10,
          'total': 30,
        }),
      );
      await check;
      expect(current.total, 0);
    },
  );
  test(
    'lookup started before a mutation cannot overwrite fresh references',
    () async {
      final started = Completer<void>(), old = Completer<ResponseBody>();
      var categoryReads = 0;
      final fresh = {
        'id': 100,
        'name': 'Новая категория',
        'description': '',
        'deletedAt': null,
      };
      setup((o) async {
        if (o.method == 'POST') return response(fresh, 201);
        final kind = o.uri.pathSegments[1];
        if (kind == 'categories' && ++categoryReads == 1) {
          started.complete();
          return old.future;
        }
        return response({
          'items': kind == 'categories'
              ? [...seed[kind] as List, fresh]
              : seed[kind],
        });
      });
      final previous = catalog.loadReferences();
      await started.future;
      await catalog.save('categories', {'name': 'Новая категория'});
      await catalog.loadReferences();
      old.complete(response({'items': seed['categories']}));
      await previous;
      expect(catalog.all('categories').any((r) => r['id'] == 100), isTrue);
      expect(categoryReads, 2);
    },
  );
  test('session reset removes cards, lookups and overview cache', () async {
    setup((o) async {
      final kind = o.uri.pathSegments[1];
      if (o.uri.pathSegments.last == 'lookup') {
        return response({'items': seed[kind]});
      }
      return response((seed[kind] as List).first);
    });
    await catalog.loadReferences();
    final customer = (seed['customers'] as List).first as Map;
    await catalog.fetch('customers', customer['id'] as int);
    expect(catalog.all('categories'), isNotEmpty);
    expect(catalog.byId('customers', customer['id'] as int), isNotNull);
    catalog.resetSession();
    expect(catalog.all('categories'), isEmpty);
    expect(catalog.byId('customers', customer['id'] as int), isNull);
    await catalog.loadReferences();
    expect(catalog.all('categories'), isNotEmpty);
  });
  test(
    'a card response from an old session cannot repopulate the cache',
    () async {
      final started = Completer<void>(), old = Completer<ResponseBody>();
      var calls = 0;
      final row = (seed['customers'] as List).first as Map;
      setup((_) async {
        if (++calls == 1) {
          started.complete();
          return old.future;
        }
        return response(row);
      });
      final previous = catalog.fetch('customers', row['id'] as int);
      final checked = expectLater(
        previous,
        throwsA(isA<RequestCancelledException>()),
      );
      await started.future;
      catalog.resetSession();
      old.complete(response(row));
      await checked;
      expect(catalog.byId('customers', row['id'] as int), isNull);
    },
  );
}
