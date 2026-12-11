import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/core/api_client.dart';
import 'package:calc_web/core/api_exceptions.dart';
import 'package:calc_web/repositories/pocketbase_gateway.dart';
import 'package:calc_web/repositories/pocketbase_catalog_repository.dart';
import 'api_catalog_repository_test.dart' show RepositoryAdapter, response;

void main() {
  test(
    'PocketBase native field errors and batch errors map back to form keys',
    () {
      final error = mapHttpError(400, {
        'data': {
          'requests': {
            '1': {
              'response': {
                'status': 422,
                'message': 'Проверьте поля',
                'data': {
                  'priceMinor': {
                    'code': 'min',
                    'message': 'Цена положительная',
                  },
                },
              },
            },
          },
        },
      });
      expect(error, isA<ValidationException>());
      expect((error as ValidationException).errors, {
        'price': 'Цена положительная',
      });
      expect(mapHttpError(409, {'message': 'Занят'}), isA<ConflictException>());
    },
  );
  test(
    'catalog keeps numeric route IDs while using actual PocketBase relations',
    () {
      final client = ApiClient(baseUrl: 'http://example.test/api');
      addTearDown(client.close);
      final repo = PocketBaseCatalogRepository(PocketBaseGateway(client));
      final car = repo.decode('cars', {
        'id': 'native-car-0001',
        'legacyId': 7,
        'deletedAt': '',
        'expand': {
          'manufacturer': {'legacyId': 2, 'name': 'BMW'},
          'carModel': {'legacyId': 3, 'name': '320i'},
        },
      });
      expect(car['id'], 7);
      expect(car['pbId'], 'native-car-0001');
      expect(car['manufacturerId'], 2);
      expect(car['modelId'], 3);
      expect(car['deletedAt'], null);
    },
  );
  test(
    'one-to-one backlink accepts native singleton expansion and maps IDs',
    () {
      final client = ApiClient(baseUrl: 'http://example.test/api');
      addTearDown(client.close);
      final repo = PocketBaseCatalogRepository(PocketBaseGateway(client));
      final c = repo.decode('customers', {
        'id': 'native-customer',
        'legacyId': 8,
        'deletedAt': '',
        'expand': {
          'driver_licenses_via_customer': {
            'id': 'native-license',
            'legacyId': 9,
            'number': 'DEMO-000009',
          },
        },
      });
      expect((c['driverLicense'] as Map)['id'], 9);
      expect((c['driverLicense'] as Map)['customerId'], 8);
    },
  );
  test(
    'car search criteria sort and page are sent to PocketBase server',
    () async {
      final adapter = RepositoryAdapter(
        (r) async => response({
          'items': [],
          'page': 2,
          'totalItems': 30,
          'totalPages': 3,
        }),
      );
      final client = ApiClient(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: 'http://example.test/api',
      );
      addTearDown(client.close);
      final repo = PocketBaseCatalogRepository(PocketBaseGateway(client));
      final result = await repo.openList('cars').find({
        'search': 'BMW',
        'manufacturerId': '2',
        'modelId': '3',
        'yearFrom': '2020',
        'priceTo': '5000000',
        'sort': 'price,desc',
        'page': '2',
        'size': '10',
      });
      final q = adapter.requests.single.queryParameters;
      expect(q['filter'], contains('manufacturer.legacyId=2'));
      expect(q['filter'], contains('carModel.legacyId=3'));
      expect(q['filter'], contains('year >= 2020'));
      expect(q['filter'], contains('price <= 5000000'));
      expect(q['sort'], '-price,legacyId');
      expect(q['page'], 2);
      expect(result.total, 30);
    },
  );
  test(
    'category backlinks and license filters use the real relation names',
    () async {
      final adapter = RepositoryAdapter(
        (r) async => response({
          'items': [],
          'page': 1,
          'totalItems': 0,
          'totalPages': 0,
        }),
      );
      final client = ApiClient(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: 'http://example.test/api',
      );
      addTearDown(client.close);
      final repo = PocketBaseCatalogRepository(PocketBaseGateway(client));
      await repo.openList('categories').find({'hasModels': 'true'});
      expect(
        adapter.requests.last.queryParameters['filter'],
        contains('models_via_categories'),
      );
      await repo.openList('customers').find({
        'license': 'valid',
        'age': '30-59',
      });
      expect(
        adapter.requests.last.queryParameters['filter'],
        contains('driver_licenses_via_customer.expiryDate >='),
      );
      expect(
        adapter.requests.last.queryParameters['filter'],
        contains('birthDate <='),
      );
    },
  );
  test(
    'expired PocketBase JWT triggers refresh before a record request',
    () async {
      final payload = base64Url
          .encode(utf8.encode(jsonEncode({'exp': 1})))
          .replaceAll('=', '');
      var refreshes = 0;
      final adapter = RepositoryAdapter(
        (r) async => response({
          'items': [],
          'page': 1,
          'totalItems': 0,
          'totalPages': 0,
        }),
      );
      final client = ApiClient(
        dio: Dio()..httpClientAdapter = adapter,
        baseUrl: 'http://example.test/api',
      );
      addTearDown(client.close);
      final pb = PocketBaseGateway(
        client,
        token: () => 'header.$payload.signature',
        refresh: () async {
          refreshes++;
          return 'renewed';
        },
      );
      await pb.list('cars');
      expect(refreshes, 1);
      expect(adapter.requests.length, 1);
    },
  );
}
