import 'package:dio/dio.dart';
import 'package:calc_web/core/api_client.dart';
import 'core/api_client_test.dart' show StubAdapter, jsonBody;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calc_web/core/api_exceptions.dart';
import 'package:calc_web/state/auth_notifier.dart';
import 'package:calc_web/auth/app_user.dart';
import 'auth/auth_notifier_test.dart' show FakeAuthApi;

class OfflineRefresh extends FakeAuthApi {
  bool offline = false;
  bool rejected = false;
  bool expiredAccess = false;
  @override
  Future<AppUser> me(String accessToken) async {
    if (expiredAccess) throw const UnauthorizedException();
    return super.me(accessToken);
  }

  @override
  Future<AuthSession> refresh(String refreshToken) async {
    if (offline) throw const NetworkException();
    if (rejected) throw const UnauthorizedException();
    return super.refresh(refreshToken);
  }
}

void main() {
  for (final allowErrors in [false, true]) {
    test(
      'PR6 transport refresh outage propagates network error, validateStatus=$allowErrors',
      () async {
        final dio = Dio(
          BaseOptions(validateStatus: allowErrors ? (_) => true : null),
        );
        dio.httpClientAdapter = StubAdapter(
          (_, _) async => jsonBody({'message': 'Expired'}, 401),
        );
        var authFailures = 0;
        final client = ApiClient(
          dio: dio,
          baseUrl: 'https://api.example.test/api',
          refreshToken: () async => throw const NetworkException(),
          onAuthFailure: () async {
            authFailures++;
          },
        );
        addTearDown(client.close);
        await expectLater(
          client.request('POST', 'cars'),
          throwsA(isA<NetworkException>()),
        );
        expect(authFailures, 0);
      },
    );
  }

  test(
    'PR6 refresh network failure retains session and later recovers',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = OfflineRefresh();
      final auth = AuthNotifier(prefs, api);
      addTearDown(auth.dispose);
      await auth.login('client@example.test', 'test');
      final token = auth.accessToken;
      api.offline = true;
      await expectLater(
        auth.refreshAccessToken(),
        throwsA(isA<NetworkException>()),
      );
      expect(auth.accessToken, token);
      expect(auth.isAuthenticated, true);
      expect(prefs.getString('auth_refresh_token'), isNotNull);
      api.offline = false;
      expect(await auth.refreshAccessToken(), isNotNull);
    },
  );
  test(
    'PR6 restore retains expired access session when refresh API is offline',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final api = OfflineRefresh();
      final auth = AuthNotifier(prefs, api);
      addTearDown(auth.dispose);
      await auth.login('client@example.test', 'test');
      api.expiredAccess = true;
      api.offline = true;
      final restored = AuthNotifier(prefs, api);
      addTearDown(restored.dispose);
      await restored.restore();
      expect(restored.isReady, true);
      expect(restored.isAuthenticated, true);
      expect(restored.lastError, isNotNull);
      api.offline = false;
      expect(await restored.refreshAccessToken(), isNotNull);
    },
  );
  test('PR6 rejected refresh still clears session', () async {
    SharedPreferences.setMockInitialValues({});
    final api = OfflineRefresh();
    final auth = AuthNotifier(await SharedPreferences.getInstance(), api);
    addTearDown(auth.dispose);
    await auth.login('client@example.test', 'test');
    api.rejected = true;
    expect(await auth.refreshAccessToken(), isNull);
    expect(auth.isAuthenticated, false);
  });
}
