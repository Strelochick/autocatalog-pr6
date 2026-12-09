import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calc_web/auth/app_user.dart';
import 'package:calc_web/auth/auth_api.dart';
import 'package:calc_web/auth/role.dart';
import 'package:calc_web/router.dart';
import 'package:calc_web/state/auth_notifier.dart';

class RedirectAuthApi extends AuthApi {
  RedirectAuthApi() : super(baseUrl: 'https://api.example.test/api');
  AppRole role = AppRole.customer;

  AppUser get _user => AppUser(
    id: 1,
    email: 'route@example.test',
    name: 'Route Test',
    role: role,
  );

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {}
  @override
  Future<AuthSession> login(String email, String password) async => AuthSession(
    accessToken: 'access',
    refreshToken: 'refresh',
    accessExpiresAt: DateTime.now().add(const Duration(minutes: 15)),
    sessionExpiresAt: DateTime.now().add(const Duration(hours: 8)),
    user: _user,
  );
  @override
  Future<AppUser> me(String accessToken) async => _user;
  @override
  Future<AuthSession> refresh(String refreshToken) async => login('', '');
  @override
  Future<void> logout(String refreshToken) async {}
}

void main() {
  late SharedPreferences preferences;
  late RedirectAuthApi api;
  late AuthNotifier auth;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    api = RedirectAuthApi();
    auth = AuthNotifier(preferences, api);
  });

  tearDown(() => auth.dispose());

  test('unauthenticated deep link is saved in from with its query', () {
    final result = redirectForAuth(auth, Uri.parse('/cars?page=2&search=BMW'));
    expect(Uri.parse(result!).path, '/login');
    expect(
      Uri.parse(result).queryParameters['from'],
      '/cars?page=2&search=BMW',
    );
  });

  test('public registration route remains available before sign-in', () {
    expect(redirectForAuth(auth, Uri.parse('/register')), isNull);
  });

  test('successful login returns to the preserved deep link', () async {
    await auth.login('route@example.test', 'Password123!');
    expect(
      redirectForAuth(
        auth,
        Uri.parse('/login?from=%2Fcars%3Fpage%3D2%26search%3DBMW'),
      ),
      '/cars?page=2&search=BMW',
    );
  });

  test('external or public from links cannot become open redirects', () async {
    await auth.login('route@example.test', 'Password123!');
    expect(
      redirectForAuth(
        auth,
        Uri.parse('/login?from=https%3A%2F%2Fexample.test'),
      ),
      '/',
    );
    expect(
      redirectForAuth(auth, Uri.parse('/login?from=%2F%2Fevil.test')),
      '/',
    );
    expect(redirectForAuth(auth, Uri.parse('/login?from=%2Fregister')), '/');
  });

  test('role-specific routes and catalog mutations are redirected', () async {
    await auth.login('route@example.test', 'Password123!');
    expect(redirectForAuth(auth, Uri.parse('/cabinet')), null);
    expect(redirectForAuth(auth, Uri.parse('/manager')), '/forbidden');
    expect(redirectForAuth(auth, Uri.parse('/admin/users')), '/forbidden');
    expect(redirectForAuth(auth, Uri.parse('/cars/3/edit')), '/forbidden');
    expect(redirectForAuth(auth, Uri.parse('/customers')), '/forbidden');
    expect(
      redirectForAuth(auth, Uri.parse('/cars?includeDeleted=true')),
      '/forbidden',
    );
  });

  test('manager and administrator get separate workspaces', () async {
    api.role = AppRole.manager;
    await auth.login('route@example.test', 'Password123!');
    expect(redirectForAuth(auth, Uri.parse('/manager')), null);
    expect(redirectForAuth(auth, Uri.parse('/cabinet')), '/forbidden');
    expect(redirectForAuth(auth, Uri.parse('/admin/users')), '/forbidden');
    await auth.logout();
    api.role = AppRole.administrator;
    await auth.login('route@example.test', 'Password123!');
    expect(redirectForAuth(auth, Uri.parse('/admin/users')), null);
    expect(redirectForAuth(auth, Uri.parse('/manager')), '/forbidden');
    expect(redirectForAuth(auth, Uri.parse('/cabinet')), '/forbidden');
  });

  test(
    'expired sessions preserve a visible reason on the login redirect',
    () async {
      await auth.logout(reason: 'idle');
      final result = Uri.parse(redirectForAuth(auth, Uri.parse('/cars'))!);
      expect(result.queryParameters['reason'], 'idle');
    },
  );
}
