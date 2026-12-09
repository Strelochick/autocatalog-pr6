import 'package:dio/dio.dart';
import '../core/api_client.dart';
import '../core/config.dart';
import '../core/api_exceptions.dart';
import 'app_user.dart';

class AuthApi {
  AuthApi({Dio? dio, String baseUrl = apiBaseUrl}) : _dio = dio ?? Dio() {
    _dio.options
      ..baseUrl = normalizeApiBaseUrl(baseUrl)
      ..connectTimeout = const Duration(seconds: 10)
      ..receiveTimeout = const Duration(seconds: 15)
      ..contentType = Headers.jsonContentType
      ..responseType = ResponseType.json;
  }

  final Dio _dio;

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Map<String, Object?>? data,
    String? accessToken,
  }) async {
    try {
      final response = await _dio.request<Map<String, dynamic>>(
        path,
        data: data,
        options: Options(
          method: method,
          headers: accessToken == null
              ? null
              : {'Authorization': 'Bearer $accessToken'},
          validateStatus: (status) => status != null && status < 400,
        ),
      );
      return response.data ?? <String, dynamic>{};
    } on DioException catch (error) {
      throw mapDioError(error);
    } on FormatException {
      rethrow;
    } catch (error) {
      if (error is ApiException) rethrow;
      throw const InvalidResponseException();
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    await _send(
      'POST',
      'auth/register',
      data: {'name': name, 'email': email, 'password': password},
    );
  }

  Future<AuthSession> login(String email, String password) async =>
      AuthSession.fromJson(
        await _send(
          'POST',
          'auth/login',
          data: {'email': email, 'password': password},
        ),
      );

  Future<AppUser> me(String accessToken) async => AppUser.fromJson(
    (await _send('GET', 'auth/me', accessToken: accessToken))['user']
        as Map<String, dynamic>,
  );

  Future<AuthSession> refresh(String refreshToken) async =>
      AuthSession.fromJson(
        await _send(
          'POST',
          'auth/refresh',
          data: {'refreshToken': refreshToken},
        ),
      );

  Future<void> logout(String refreshToken) async {
    await _send('POST', 'auth/logout', data: {'refreshToken': refreshToken});
  }

  Future<List<AppUser>> users(String accessToken) async =>
      ((await _send('GET', 'auth/users', accessToken: accessToken))['items']
              as List)
          .cast<Map<String, dynamic>>()
          .map(AppUser.fromJson)
          .toList(growable: false);

  Future<AppUser> changeRole(
    String accessToken,
    int userId,
    String role,
  ) async => AppUser.fromJson(
    (await _send(
          'PATCH',
          'auth/users/$userId/role',
          accessToken: accessToken,
          data: {'role': role},
        ))['user']
        as Map<String, dynamic>,
  );

  void close() => _dio.close(force: true);
}
