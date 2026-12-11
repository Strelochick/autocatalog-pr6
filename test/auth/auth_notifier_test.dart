import 'dart:async';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calc_web/auth/app_user.dart';
import 'package:calc_web/auth/auth_api.dart';
import 'package:calc_web/auth/role.dart';
import 'package:calc_web/state/auth_notifier.dart';

const _customer = AppUser(
  id: 1,
  email: 'client@example.test',
  name: 'Тестовый клиент',
  role: AppRole.customer,
);
const _admin = AppUser(
  id: 3,
  email: 'admin@example.test',
  name: 'Тестовый администратор',
  role: AppRole.administrator,
);

AuthSession _session(
  AppUser user, {
  String access = 'access-1',
  String refresh = 'refresh-1',
}) => AuthSession(
  accessToken: access,
  refreshToken: refresh,
  accessExpiresAt: DateTime.now().add(const Duration(minutes: 15)),
  sessionExpiresAt: DateTime.now().add(const Duration(hours: 8)),
  user: user,
);

class FakeAuthApi extends AuthApi {
  FakeAuthApi() : super(baseUrl: 'https://api.example.test/api');
  AuthSession result = _session(_customer);
  AppUser current = _customer;
  Completer<AuthSession>? refreshBarrier;
  int refreshCalls = 0;
  int logoutCalls = 0;
  String? logoutRefreshToken;

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {}
  @override
  Future<AuthSession> login(String email, String password) async => result;
  @override
  Future<AppUser> me(String accessToken) async => current;
  @override
  Future<AuthSession> refresh(String refreshToken) async {
    refreshCalls++;
    final barrier = refreshBarrier;
    if (barrier != null) return barrier.future;
    return result;
  }

  @override
  Future<void> logout(String refreshToken) async {
    logoutCalls++;
    logoutRefreshToken = refreshToken;
  }
}

void main() {
  late SharedPreferences preferences;
  late FakeAuthApi api;
  late AuthNotifier auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    api = FakeAuthApi();
    auth = AuthNotifier(preferences, api);
  });

  tearDown(() => auth.dispose());

  test('login persists only session data and never the password', () async {
    await auth.login('client@example.test', 'secret-password');
    expect(auth.isAuthenticated, isTrue);
    expect(preferences.getString('auth_access_token'), 'access-1');
    expect(preferences.getString('auth_refresh_token'), 'refresh-1');
    expect(preferences.getString('auth_user_cache'), contains('customer'));
    final values = preferences
        .getKeys()
        .map((key) => preferences.get(key).toString())
        .join(' ');
    expect(values, isNot(contains('secret-password')));
  });

  test(
    'session restores the account identity and checked last activity',
    () async {
      SharedPreferences.setMockInitialValues({
        'auth_access_token': 'access-1',
        'auth_refresh_token': 'refresh-1',
        'auth_user_cache': jsonEncode(_customer.toJson()),
        'auth_session_expires_at': DateTime.now()
            .add(const Duration(hours: 1))
            .toIso8601String(),
        'auth_last_activity_at': DateTime.now().toIso8601String(),
      });
      preferences = await SharedPreferences.getInstance();
      auth = AuthNotifier(preferences, api);
      await auth.restore();
      expect(auth.isReady, isTrue);
      expect(auth.user?.email, _customer.email);
      expect(auth.accessToken, 'access-1');
    },
  );

  test('expired inactivity across reload clears saved credentials', () async {
    SharedPreferences.setMockInitialValues({
      'auth_access_token': 'access-1',
      'auth_refresh_token': 'refresh-1',
      'auth_user_cache': jsonEncode(_customer.toJson()),
      'auth_session_expires_at': DateTime.now()
          .add(const Duration(hours: 1))
          .toIso8601String(),
      'auth_last_activity_at': DateTime.now()
          .subtract(const Duration(minutes: 4))
          .toIso8601String(),
    });
    preferences = await SharedPreferences.getInstance();
    auth = AuthNotifier(preferences, api);
    await auth.restore();
    expect(auth.isAuthenticated, isFalse);
    expect(preferences.getString('auth_access_token'), isNull);
    expect(preferences.getString('auth_refresh_token'), isNull);
  });

  test('parallel 401 responses share one refresh request', () async {
    await auth.login('client@example.test', 'secret-password');
    api.result = _session(_customer, access: 'access-2', refresh: 'refresh-2');
    api.refreshBarrier = Completer<AuthSession>();
    final first = auth.refreshAccessToken();
    final second = auth.refreshAccessToken();
    expect(api.refreshCalls, 1);
    api.refreshBarrier!.complete(api.result);
    expect(await first, 'access-2');
    expect(await second, 'access-2');
    expect(preferences.getString('auth_refresh_token'), 'refresh-2');
  });

  test('logout clears local tokens and revokes the refresh session', () async {
    await auth.login('client@example.test', 'secret-password');
    await auth.logout();
    expect(auth.isAuthenticated, isFalse);
    expect(preferences.getString('auth_access_token'), isNull);
    expect(preferences.getString('auth_refresh_token'), isNull);
    expect(api.logoutCalls, 1);
    expect(api.logoutRefreshToken, 'refresh-1');
  });

  test(
    'restore replaces a modified cached role with the server role',
    () async {
      SharedPreferences.setMockInitialValues({
        'auth_access_token': 'customer-token',
        'auth_refresh_token': 'customer-refresh',
        'auth_user_cache': jsonEncode(_admin.toJson()),
        'auth_session_expires_at': DateTime.now()
            .add(const Duration(hours: 1))
            .toIso8601String(),
        'auth_last_activity_at': DateTime.now().toIso8601String(),
      });
      preferences = await SharedPreferences.getInstance();
      api.current = _customer;
      auth = AuthNotifier(preferences, api);
      await auth.restore();
      expect(auth.user?.role, AppRole.customer);
      expect(auth.accessToken, 'customer-token');
      expect(
        jsonDecode(preferences.getString('auth_user_cache')!)['role'],
        'customer',
      );
    },
  );
}
