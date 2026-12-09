import 'core/config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auto_catalog_app.dart';
import 'core/api_client.dart';
import 'repositories/api_catalog_repository.dart';
import 'auth/auth_api.dart';
import 'state/auth_notifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy();
  try {
    normalizeApiBaseUrl(apiBaseUrl);
    if (Uri.base.scheme == 'https' && Uri.parse(apiBaseUrl).scheme != 'https') {
      throw ArgumentError('Для HTTPS-сайта требуется HTTPS API.');
    }
  } on ArgumentError catch (error) {
    runApp(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: SelectableText(
                  'AutoCatalog — ошибка настройки\n${error.message}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
  final preferences = await SharedPreferences.getInstance();
  final auth = AuthNotifier(preferences, AuthApi());
  final api = ApiClient(
    tokenProvider: () => auth.accessToken,
    refreshToken: auth.refreshAccessToken,
    onAuthFailure: () => auth.logout(reason: 'expired'),
  );
  await auth.restore();
  final diagnostics = <String, dynamic>{};
  for (final key in ['__delay', '__fail']) {
    final value = int.tryParse(Uri.base.queryParameters[key] ?? '');
    if (value != null) diagnostics[key] = value;
  }
  final catalog = ApiCatalogRepository(api, diagnostics: diagnostics);
  runApp(AutoCatalogApp(catalog: catalog, auth: auth));
}
