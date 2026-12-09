import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../auth/app_user.dart';
import '../auth/auth_api.dart';
import '../auth/role.dart';
import '../core/api_exceptions.dart';

class AuthNotifier extends ChangeNotifier {
  AuthNotifier(this._preferences, this._api);

  static const _accessKey = 'auth_access_token';
  static const _refreshKey = 'auth_refresh_token';
  static const _userKey = 'auth_user_cache';
  static const _sessionExpiryKey = 'auth_session_expires_at';
  static const _activityKey = 'auth_last_activity_at';
  static const inactivityLimit = Duration(minutes: 3);
  static const inactivityWarningAt = Duration(seconds: 150);

  final SharedPreferences _preferences;
  final AuthApi _api;
  AppUser? _user;
  String? _accessToken;
  String? _refreshToken;
  DateTime? _sessionExpiresAt;
  DateTime? _lastActivityAt;
  DateTime? _lastActivityPersistedAt;
  Future<String?>? _refreshing;
  bool _busy = false;
  bool _ready = false;
  bool _loggingOut = false;
  String? _lastError;
  String? _logoutReason;

  AppUser? get user => _user;
  String? get accessToken => _accessToken;
  DateTime? get sessionExpiresAt => _sessionExpiresAt;
  DateTime? get lastActivityAt => _lastActivityAt;
  bool get isAuthenticated => _user != null && _accessToken != null;
  bool get isBusy => _busy;
  bool get isReady => _ready;
  String? get lastError => _lastError;
  String? get logoutReason => _logoutReason;
  bool can(AppPermission permission) => _user?.role.allows(permission) ?? false;

  Future<void> restore() async {
    _accessToken = _preferences.getString(_accessKey);
    _refreshToken = _preferences.getString(_refreshKey);
    _sessionExpiresAt = _date(_preferences.getString(_sessionExpiryKey));
    _lastActivityAt = _date(_preferences.getString(_activityKey));
    final cached = _preferences.getString(_userKey);
    if (cached != null) {
      try {
        _user = AppUser.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      } catch (_) {
        await _clearLocalSession();
      }
    }
    final now = DateTime.now();
    final idleTooLong =
        _lastActivityAt != null &&
        now.difference(_lastActivityAt!) >= inactivityLimit;
    final absoluteExpired =
        _sessionExpiresAt != null && !now.isBefore(_sessionExpiresAt!);
    if (idleTooLong ||
        absoluteExpired ||
        (_accessToken == null && _refreshToken == null)) {
      if (idleTooLong) _logoutReason = 'idle';
      if (absoluteExpired) _logoutReason = 'absolute';
      await _clearLocalSession();
    } else if (_accessToken != null) {
      try {
        final serverUser = await _api.me(_accessToken!);
        // The cached role is only a presentation hint. Keeping it separate
        // makes DevTools tampering demonstrable; every API operation still
        // authenticates the opaque server token and enforces the real role.
        final cachedRole = _user?.role;
        _user = AppUser(
          id: serverUser.id,
          email: serverUser.email,
          name: serverUser.name,
          role: cachedRole ?? serverUser.role,
        );
        await _saveUser();
        _lastError = null;
      } on UnauthorizedException {
        if (await _restoreAccessToken() == null) {
          _logoutReason ??= 'expired';
          await _clearLocalSession();
        }
      } on ApiException catch (error) {
        // Temporary network errors do not destroy a recoverable session.
        _lastError = error.message;
      }
    } else if (await _restoreAccessToken() == null) {
      _logoutReason ??= 'expired';
      await _clearLocalSession();
    }
    _ready = true;
    notifyListeners();
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) =>
      _api.register(name: name.trim(), email: email.trim(), password: password);

  Future<void> login(String email, String password) async {
    if (_busy) return;
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      await _apply(await _api.login(email.trim(), password));
    } on ApiException catch (error) {
      _lastError = error.message;
      rethrow;
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> logout({String? reason}) async {
    if (_loggingOut) return;
    _loggingOut = true;
    _logoutReason = reason;
    final refreshToken = _refreshToken;
    await _clearLocalSession();
    notifyListeners();
    if (refreshToken != null) {
      try {
        await _api.logout(refreshToken);
      } catch (_) {
        // The local session is cleared even if the server is offline.
      }
    }
    _loggingOut = false;
  }

  Future<String?> _restoreAccessToken() async {
    try {
      return await refreshAccessToken();
    } on NetworkException catch (error) {
      _lastError = error.message;
      return _accessToken ?? '';
    } on ServerException catch (error) {
      _lastError = error.message;
      return _accessToken ?? '';
    }
  }

  Future<String?> refreshAccessToken() {
    if (_refreshing != null) return _refreshing!;
    final refresh = _refreshToken;
    if (refresh == null || _loggingOut) return Future.value(null);
    final completer = Completer<String?>();
    _refreshing = completer.future;
    () async {
      try {
        if (_sessionExpiresAt != null &&
            !DateTime.now().isBefore(_sessionExpiresAt!)) {
          await _clearLocalSession();
          completer.complete(null);
        } else {
          final session = await _api.refresh(refresh);
          await _apply(session);
          completer.complete(session.accessToken);
        }
      } on NetworkException catch (error, stack) {
        _lastError = error.message;
        completer.completeError(error, stack);
      } on ServerException catch (error, stack) {
        _lastError = error.message;
        completer.completeError(error, stack);
      } catch (_) {
        await _clearLocalSession();
        completer.complete(null);
      } finally {
        _refreshing = null;
        notifyListeners();
      }
    }();
    return completer.future;
  }

  Future<void> recordActivity({DateTime? at}) async {
    if (!isAuthenticated) return;
    final time = at ?? DateTime.now();
    _lastActivityAt = time;
    if (_lastActivityPersistedAt != null &&
        time.difference(_lastActivityPersistedAt!) <
            const Duration(seconds: 5)) {
      return;
    }
    _lastActivityPersistedAt = time;
    await _preferences.setString(_activityKey, time.toIso8601String());
  }

  Future<List<AppUser>> fetchUsers() async {
    final token = _accessToken;
    if (token == null) throw const UnauthorizedException();
    return _api.users(token);
  }

  Future<AppUser> changeRole(int userId, AppRole role) async {
    final token = _accessToken;
    if (token == null) throw const UnauthorizedException();
    final updated = await _api.changeRole(token, userId, role.serverValue);
    if (_user?.id == updated.id) {
      _user = updated;
      await _saveUser();
    }
    notifyListeners();
    return updated;
  }

  Future<void> _apply(AuthSession session) async {
    _logoutReason = null;
    _accessToken = session.accessToken;
    _refreshToken = session.refreshToken;
    _sessionExpiresAt = session.sessionExpiresAt;
    _user = session.user;
    _lastActivityAt = DateTime.now();
    _lastActivityPersistedAt = _lastActivityAt;
    await Future.wait([
      _preferences.setString(_accessKey, session.accessToken),
      _preferences.setString(_refreshKey, session.refreshToken),
      _preferences.setString(_userKey, jsonEncode(session.user.toJson())),
      _preferences.setString(
        _sessionExpiryKey,
        session.sessionExpiresAt.toIso8601String(),
      ),
      _preferences.setString(_activityKey, _lastActivityAt!.toIso8601String()),
    ]);
  }

  Future<void> _saveUser() async {
    final current = _user;
    if (current != null) {
      await _preferences.setString(_userKey, jsonEncode(current.toJson()));
    }
  }

  Future<void> _clearLocalSession() async {
    _user = null;
    _accessToken = null;
    _refreshToken = null;
    _sessionExpiresAt = null;
    _lastActivityAt = null;
    _lastActivityPersistedAt = null;
    await Future.wait([
      _preferences.remove(_accessKey),
      _preferences.remove(_refreshKey),
      _preferences.remove(_userKey),
      _preferences.remove(_sessionExpiryKey),
      _preferences.remove(_activityKey),
    ]);
  }

  DateTime? _date(String? value) =>
      value == null ? null : DateTime.tryParse(value);

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }
}
