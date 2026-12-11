import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/core/api_client.dart';
import 'package:calc_web/core/api_exceptions.dart';
import 'package:calc_web/core/config.dart';
import 'package:calc_web/core/lookup_cache.dart';

class StubAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions, Future<void>?) respond;
  final requests = <RequestOptions>[];
  StubAdapter(this.respond);
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return respond(options, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonBody(Object data, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(data),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

void main() {
  late Dio dio;
  late ApiClient client;
  late StubAdapter adapter;
  void setup(
    Future<ResponseBody> Function(RequestOptions, Future<void>?) respond, {
    bool allowErrors = false,
    Duration delay = Duration.zero,
  }) {
    dio = Dio(BaseOptions(validateStatus: allowErrors ? (_) => true : null));
    adapter = StubAdapter(respond);
    dio.httpClientAdapter = adapter;
    client = ApiClient(
      baseUrl: 'http://localhost:8080/api',
      dio: dio,
      retryDelay: delay,
      logger: (_) {},
    );
    addTearDown(client.close);
  }

  test('base URL retains api prefix and configured timeouts', () async {
    setup((_, _) async => jsonBody({'items': [], 'total': 0}));
    expect(await client.read('/test-resource'), {'items': [], 'total': 0});
    expect(
      adapter.requests.single.uri.toString(),
      'http://localhost:8080/api/test-resource',
    );
    expect(dio.options.connectTimeout, const Duration(seconds: 10));
    expect(dio.options.receiveTimeout, const Duration(seconds: 15));
    expect(
      normalizeApiBaseUrl('https://example.test/api///'),
      'https://example.test/api/',
    );
    expect(() => normalizeApiBaseUrl('invalid'), throwsArgumentError);
  });

  test('query parameters reach adapter without local filtering', () async {
    setup((_, _) async => jsonBody({'items': []}));
    final query = {
      'search': 'BMW',
      'manufacturerId': 2,
      'sort': 'year,desc',
      'page': 2,
      'size': 25,
      'includeDeleted': true,
      '__delay': 1500,
    };
    await client.read('test-resource', query: query);
    expect(adapter.requests.single.queryParameters, query);
  });

  for (final allowErrors in [false, true]) {
    test(
      '422 retains field errors (validateStatus allows 4xx: $allowErrors)',
      () async {
        setup(
          (_, _) async => jsonBody({
            'message': 'Дубликат',
            'errors': {'vin': 'VIN уже существует'},
          }, 422),
          allowErrors: allowErrors,
        );
        await expectLater(
          client.request('POST', 'test-resource'),
          throwsA(
            isA<ValidationException>().having(
              (e) => e.errors['vin'],
              'vin',
              'VIN уже существует',
            ),
          ),
        );
        expect(adapter.requests, hasLength(1));
      },
    );

    test(
      '409 preserves message (validateStatus allows 4xx: $allowErrors)',
      () async {
        setup(
          (_, _) async => jsonBody({'message': 'Есть связанные модели'}, 409),
          allowErrors: allowErrors,
        );
        await expectLater(
          client.request('DELETE', 'test-resource/1'),
          throwsA(
            isA<ConflictException>().having(
              (e) => e.message,
              'message',
              'Есть связанные модели',
            ),
          ),
        );
      },
    );

    test(
      '500 maps to server exception (validateStatus allows errors: $allowErrors)',
      () async {
        setup(
          (_, _) async => jsonBody({'message': 'Сбой'}, 500),
          allowErrors: allowErrors,
        );
        await expectLater(
          client.read('test-resource'),
          throwsA(isA<ServerException>()),
        );
        expect(adapter.requests, hasLength(1));
      },
    );
  }

  for (final status in [401, 403, 404]) {
    test('HTTP $status is a domain error without retries', () async {
      setup((_, _) async => jsonBody({}, status));
      await expectLater(
        client.read('test-resource'),
        throwsA(switch (status) {
          401 => isA<UnauthorizedException>(),
          403 => isA<ForbiddenException>(),
          _ => isA<NotFoundException>(),
        }),
      );
      expect(adapter.requests, hasLength(1));
    });
  }

  test(
    'unreachable server is NetworkException after exactly three attempts',
    () async {
      setup(
        (options, _) async => throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        ),
      );
      await expectLater(
        client.read('test-resource'),
        throwsA(isA<NetworkException>()),
      );
      expect(adapter.requests, hasLength(3));
    },
  );

  test('read recovers on third attempt', () async {
    var attempts = 0;
    setup((options, _) async {
      if (++attempts < 3) {
        throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );
      }
      return jsonBody({'id': 9});
    });
    expect(await client.read('test-resource/9'), {'id': 9});
    expect(attempts, 3);
  });

  for (final method in ['POST', 'PUT', 'PATCH', 'DELETE']) {
    test('$method is never automatically retried', () async {
      setup(
        (options, _) async => throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        ),
      );
      await expectLater(
        client.request(method, 'test-resource', data: {'name': 'Test'}),
        throwsA(isA<NetworkException>()),
      );
      expect(adapter.requests, hasLength(1));
    });
  }

  test('empty 204 response does not require JSON', () async {
    setup((_, _) async => ResponseBody.fromString('', 204));
    expect(await client.request('DELETE', 'test-resource/1'), isNull);
  });

  test('malformed JSON gives controlled error without retry', () async {
    setup(
      (_, _) async => ResponseBody.fromString(
        '{broken',
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      ),
    );
    await expectLater(
      client.read('test-resource'),
      throwsA(isA<InvalidResponseException>()),
    );
    expect(adapter.requests, hasLength(1));
  });

  test('new read cancels previous read and keeps the current result', () async {
    final started = Completer<void>();
    final firstResponse = Completer<ResponseBody>();
    setup((options, _) async {
      if (options.queryParameters['search'] == 'old') {
        started.complete();
        return firstResponse.future;
      }
      return jsonBody({'search': 'new'});
    });
    final channel = ApiReadChannel(client);
    addTearDown(channel.dispose);
    final old = channel.read('test-resource', query: {'search': 'old'});
    final cancelled = expectLater(
      old,
      throwsA(isA<RequestCancelledException>()),
    );
    await started.future;
    expect(await channel.read('test-resource', query: {'search': 'new'}), {
      'search': 'new',
    });
    firstResponse.complete(jsonBody({'search': 'old'}));
    await cancelled;
    expect(adapter.requests, hasLength(2));
  });

  test('disposing channel cancels an in-flight request', () async {
    final started = Completer<void>();
    final response = Completer<ResponseBody>();
    setup((_, _) {
      started.complete();
      return response.future;
    });
    final channel = ApiReadChannel(client);
    final request = channel.read('test-resource');
    final check = expectLater(
      request,
      throwsA(isA<RequestCancelledException>()),
    );
    await started.future;
    channel.dispose();
    response.complete(jsonBody({}));
    await check;
    await expectLater(
      channel.read('test-resource'),
      throwsA(isA<RequestCancelledException>()),
    );
  });

  test('cancellation interrupts retry backoff', () async {
    final failed = Completer<void>();
    setup((options, _) async {
      failed.complete();
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }, delay: const Duration(milliseconds: 30));
    final token = CancelToken();
    final request = client.read('test-resource', cancelToken: token);
    final check = expectLater(
      request,
      throwsA(isA<RequestCancelledException>()),
    );
    await failed.future;
    // Let the first failure enter its backoff.
    await Future<void>.delayed(const Duration(milliseconds: 5));
    token.cancel();
    await check;
    expect(adapter.requests, hasLength(1));
  });

  test(
    'logs do not disclose tokens, query values or customer payloads',
    () async {
      final logs = <String>[];
      dio = Dio();
      adapter = StubAdapter((_, _) async => jsonBody({'id': 1}));
      dio.httpClientAdapter = adapter;
      client = ApiClient(
        baseUrl: 'http://localhost:8080/api',
        dio: dio,
        logger: logs.add,
        tokenProvider: () => 'secret-token',
      );
      addTearDown(client.close);
      await client.request(
        'POST',
        'test-resource/123',
        query: {'search': 'private-email'},
        data: {'name': 'private-name'},
      );
      expect(
        adapter.requests.single.headers['Authorization'],
        'Bearer secret-token',
      );
      expect(logs.join(), contains('POST'));
      expect(logs.join(), contains('200'));
      for (final secret in [
        'secret-token',
        'private-email',
        'private-name',
        '123',
      ]) {
        expect(logs.join(), isNot(contains(secret)));
      }
    },
  );

  test(
    '401 refreshes once and retries the original request with the new token',
    () async {
      var requests = 0, refreshes = 0;
      dio = Dio();
      adapter = StubAdapter((options, _) async {
        requests++;
        if (requests == 1) return jsonBody({'message': 'expired'}, 401);
        expect(options.headers['Authorization'], 'Bearer renewed-token');
        return jsonBody({
          'items': [1],
        });
      });
      dio.httpClientAdapter = adapter;
      client = ApiClient(
        baseUrl: 'http://localhost:8080/api',
        dio: dio,
        tokenProvider: () => 'old-token',
        refreshToken: () async {
          refreshes++;
          return 'renewed-token';
        },
        logger: (_) {},
      );
      addTearDown(client.close);
      expect(await client.read('cars'), {
        'items': [1],
      });
      expect(requests, 2);
      expect(refreshes, 1);
    },
  );

  test('auth 401 is never refreshed and failed refresh cannot loop', () async {
    var requests = 0, refreshes = 0, expired = 0;
    dio = Dio();
    adapter = StubAdapter((options, _) async {
      requests++;
      return jsonBody({'message': 'denied'}, 401);
    });
    dio.httpClientAdapter = adapter;
    client = ApiClient(
      baseUrl: 'http://localhost:8080/api',
      dio: dio,
      refreshToken: () async {
        refreshes++;
        return null;
      },
      onAuthFailure: () async {
        expired++;
      },
      logger: (_) {},
    );
    addTearDown(client.close);
    await expectLater(
      client.request('POST', 'auth/login'),
      throwsA(isA<UnauthorizedException>()),
    );
    expect(refreshes, 0);
    await expectLater(
      client.read('cars'),
      throwsA(isA<UnauthorizedException>()),
    );
    expect(requests, 2);
    expect(refreshes, 1);
    expect(expired, 1);
  });

  test('lookup deduplicates parallel loads and caches success', () async {
    final cache = LookupCache<String, List<int>>();
    final response = Completer<List<int>>();
    var calls = 0;
    Future<List<int>> load() {
      calls++;
      return response.future;
    }

    final first = cache.get('models', load);
    final second = cache.get('models', load);
    response.complete([1, 2]);
    expect(await first, [1, 2]);
    expect(await second, [1, 2]);
    expect(await cache.get('models', load), [1, 2]);
    expect(calls, 1);
  });

  test('lookup failure is not cached; invalidation reloads data', () async {
    final cache = LookupCache<String, int>();
    await expectLater(
      cache.get('models', () async => throw const NetworkException()),
      throwsA(isA<NetworkException>()),
    );
    expect(await cache.get('models', () async => 2), 2);
    cache.invalidate('models');
    expect(await cache.get('models', () async => 3), 3);
  });

  test('old lookup cannot repopulate cache after invalidation', () async {
    final cache = LookupCache<String, int>();
    final old = Completer<int>();
    final first = cache.get('models', () => old.future);
    cache.invalidate('models');
    expect(await cache.get('models', () async => 2), 2);
    old.complete(1);
    await first;
    expect(await cache.get('models', () async => 3), 2);
  });
}
