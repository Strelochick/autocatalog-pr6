import 'core/config.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'auto_catalog_app.dart';
import 'core/api_client.dart';
import 'repositories/pocketbase_catalog_repository.dart';
import 'repositories/pocketbase_sales_repository.dart';
import 'repositories/pocketbase_gateway.dart';
import 'auth/auth_api.dart';
import 'state/auth_notifier.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
  final gateway = PocketBaseGateway(
    api,
    token: () => auth.accessToken,
    refresh: auth.refreshAccessToken,
  );
  final catalog = PocketBaseCatalogRepository(gateway);
  runApp(
    AutoCatalogApp(
      catalog: catalog,
      auth: auth,
      sales: PocketBaseSalesRepository(gateway, auth),
    ),
  );
}
