import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'api_exceptions.dart';
import 'config.dart';

ApiException mapDioError(DioException error) {
  if (error.error case final ApiException existing) return existing;
  if (error.type == DioExceptionType.cancel) {
    return const RequestCancelledException();
  }
  if (error.response case final Response response) {
    return mapHttpError(response.statusCode ?? 0, response.data);
  }
  return switch (error.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => const NetworkException(
      'Сервер не ответил вовремя. Попробуйте повторить запрос.',
    ),
    DioExceptionType.connectionError => const NetworkException(),
    _ => const InvalidResponseException(),
  };
}

Future<T> guard<T>(Future<T> Function() action) async {
  try {
    return await action();
  } on DioException catch (error) {
    throw mapDioError(error);
  } on FormatException {
    throw const InvalidResponseException();
  }
}

/// Transport only. Resource URLs and DTOs must come from the supplied contract.
class ApiClient {
  final Dio _dio;
  final Duration retryDelay;

  ApiClient({
    Dio? dio,
    String baseUrl = apiBaseUrl,
    this.retryDelay = const Duration(milliseconds: 500),
    String? Function()? tokenProvider,
    Future<String?> Function()? refreshToken,
    Future<void> Function()? onAuthFailure,
    void Function(String)? logger,
  }) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = normalizeApiBaseUrl(baseUrl)
      ..connectTimeout = const Duration(seconds: 10)
      ..receiveTimeout = const Duration(seconds: 15)
      ..contentType = Headers.jsonContentType
      ..responseType = ResponseType.json;
    void log(String message) {
      if (kDebugMode) (logger ?? debugPrint)(message);
    }

    Future<Response<dynamic>?> retryAfterRefresh(RequestOptions options) async {
      try {
        final renewed = await refreshToken?.call();
        if (renewed == null || renewed.isEmpty) {
          throw const UnauthorizedException();
        }
        return await _dio.fetch<dynamic>(
          options.copyWith(
            headers: {...options.headers, 'Authorization': 'Bearer $renewed'},
            extra: {...options.extra, 'authRetried': true},
          ),
        );
      } on ApiException catch (error) {
        if (error is! UnauthorizedException) rethrow;
        await onAuthFailure?.call();
        return null;
      } on DioException catch (error) {
        final mapped = mapDioError(error);
        if (mapped is! UnauthorizedException) throw mapped;
        await onAuthFailure?.call();
        return null;
      } catch (_) {
        try {
          await onAuthFailure?.call();
        } catch (_) {}
        return null;
      }
    }

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final token = tokenProvider?.call();
          if (options.extra['authRetried'] != true &&
              token != null &&
              token.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          // Do not log payloads, identifiers, search text, tokens or personal data.
          final uri = options.uri;
          final path = uri.path.replaceAll(RegExp(r'/\d+(?=/|$)'), '/:id');
          final keys = uri.queryParameters.keys.join(',');
          log('[API] ${options.method} ${uri.origin}$path query=[$keys]');
          handler.next(options);
        },
        onResponse: (response, handler) async {
          final status = response.statusCode ?? 0;
          log('[API] ${response.requestOptions.method} HTTP $status');
          if (status >= 400) {
            final options = response.requestOptions;
            if (status == 401 &&
                !options.uri.path.contains('/auth/') &&
                options.extra['authRetried'] != true &&
                refreshToken != null) {
              try {
                final retried = await retryAfterRefresh(options);
                if (retried != null) {
                  handler.resolve(retried);
                  return;
                }
              } on ApiException catch (failure) {
                handler.reject(
                  DioException(requestOptions: options, error: failure),
                );
                return;
              }
            }
            handler.reject(
              DioException(
                requestOptions: response.requestOptions,
                response: response,
                type: DioExceptionType.badResponse,
                error: mapHttpError(status, response.data),
              ),
            );
          } else {
            handler.next(response);
          }
        },
        onError: (error, handler) async {
          log(
            '[API] ${error.requestOptions.method} '
            '${error.response?.statusCode ?? error.type.name}',
          );
          final options = error.requestOptions;
          final protected = !options.uri.path.contains('/auth/');
          if (error.response?.statusCode == 401 &&
              protected &&
              options.extra['authRetried'] != true &&
              refreshToken != null) {
            try {
              final retried = await retryAfterRefresh(options);
              if (retried != null) {
                handler.resolve(retried);
                return;
              }
            } on ApiException catch (failure) {
              handler.reject(
                DioException(requestOptions: options, error: failure),
              );
              return;
            }
          }
          handler.next(error);
        },
      ),
    );
  }

  String _resource(String path) {
    final relative = path.replaceFirst(RegExp(r'^/+'), '');
    final uri = Uri.parse(relative);
    if (uri.hasScheme ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.any((part) => part == '..' || part == '.')) {
      throw ArgumentError.value(path, 'path', 'Ожидается путь ресурса API');
    }
    return relative;
  }

  Future<dynamic> read(
    String path, {
    Map<String, dynamic>? query,
    CancelToken? cancelToken,
  }) async {
    for (var attempt = 1; ; attempt++) {
      try {
        return await request(
          'GET',
          path,
          query: query,
          cancelToken: cancelToken,
        );
      } on NetworkException {
        if (attempt >= 3) rethrow;
        final delay = Future<void>.delayed(retryDelay * attempt);
        if (cancelToken == null) {
          await delay;
        } else {
          await Future.any<void>([
            delay,
            cancelToken.whenCancel.then<void>((_) {
              throw const RequestCancelledException();
            }),
          ]);
        }
      }
    }
  }

  /// Writes go through this method once, without automatic retry.
  Future<dynamic> request(
    String method,
    String path, {
    Map<String, dynamic>? query,
    Object? data,
    CancelToken? cancelToken,
  }) => guard(() async {
    final response = await _dio.request<dynamic>(
      _resource(path),
      options: Options(method: method),
      queryParameters: query,
      data: data,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled ?? false) {
      throw const RequestCancelledException();
    }
    return response.statusCode == 204 ? null : response.data;
  });

  void close() => _dio.close(force: true);
}

/// One independent channel per list/repository consumer. Keep out of widgets.
class ApiReadChannel {
  final ApiClient client;
  CancelToken? _active;
  bool _disposed = false;
  ApiReadChannel(this.client);

  void cancel() {
    _active?.cancel('Screen closed');
    _active = null;
  }

  Future<dynamic> read(String path, {Map<String, dynamic>? query}) async {
    if (_disposed) throw const RequestCancelledException();
    _active?.cancel('Superseded');
    final token = _active = CancelToken();
    try {
      return await client.read(path, query: query, cancelToken: token);
    } finally {
      if (identical(_active, token)) _active = null;
    }
  }

  void dispose() {
    _disposed = true;
    _active?.cancel('Disposed');
    _active = null;
  }
}
