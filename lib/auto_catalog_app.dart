import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'auth/session_guard.dart';
import 'auth/role.dart';
import 'repositories/car_repository.dart';
import 'repositories/manufacturer_repository.dart';
import 'repositories/catalog_repository.dart';
import 'repositories/persistent_catalog_repository.dart';
import 'repositories/persistent_adapters.dart';
import 'repositories/api_adapters.dart';
import 'repositories/remote_catalog_repository.dart';
import 'state/catalog_store.dart';
import 'state/car_list_notifier.dart';
import 'state/manufacturer_list_notifier.dart';
import 'state/catalog_reference_notifier.dart';
import 'router.dart';
import 'state/auth_notifier.dart';
import 'repositories/sales_repository.dart';
import 'state/comparison_notifier.dart';
import 'services/quote_pdf_exporter.dart';

class AutoCatalogApp extends StatefulWidget {
  final GoRouter? router;
  final CarRepository? cars;
  final ManufacturerRepository? manufacturers;
  final CatalogRepository? catalog;
  final AuthNotifier? auth;
  final SalesRepository? sales;
  final QuotePdfExporter? pdfExporter;
  const AutoCatalogApp({
    super.key,
    this.router,
    this.cars,
    this.manufacturers,
    this.catalog,
    this.auth,
    this.sales,
    this.pdfExporter,
  });
  @override
  State<AutoCatalogApp> createState() => _AutoCatalogAppState();
}

class _AutoCatalogAppState extends State<AutoCatalogApp> {
  String? _sessionKey;
  late final CatalogRepository _catalog =
      widget.catalog ?? PersistentCatalogRepository.memory();
  late final GoRouter _router =
      widget.router ?? createRouter(auth: widget.auth);
  @override
  void dispose() {
    if (widget.router == null) _router.dispose();
    widget.auth?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.auth == null
      ? _buildScope()
      : AnimatedBuilder(
          animation: widget.auth!,
          builder: (_, _) => _buildScope(),
        );

  Widget _buildScope() {
    final auth = widget.auth;
    final key = auth?.isAuthenticated == true
        ? '${auth!.user!.id}:${auth.user!.role.name}'
        : 'anonymous';
    if (key != _sessionKey) {
      if (_catalog case final SessionScopedRepository scoped) {
        scoped.resetSession();
      }
      _sessionKey = key;
    }
    return MultiProvider(
      key: ValueKey('catalog-session:$key'),
      providers: [
        if (widget.auth != null)
          ChangeNotifierProvider<AuthNotifier>.value(value: widget.auth!),
        ChangeNotifierProvider(create: (_) => CatalogStore(_catalog)),
        ChangeNotifierProvider(create: (_) => ComparisonNotifier()),
        Provider<QuotePdfExporter>(
          create: (_) => widget.pdfExporter ?? QuotePdfExporter(),
        ),
        Provider<SalesRepository>.value(
          value: widget.sales ?? DisconnectedSalesRepository(),
        ),
        Provider<CarRepository>(
          create: (_) =>
              widget.cars ??
              (_catalog is RemoteCatalogRepository
                  ? ApiCarRepository(_catalog)
                  : PersistentCarRepository(_catalog)),
        ),
        Provider<ManufacturerRepository>(
          create: (_) =>
              widget.manufacturers ??
              (_catalog is RemoteCatalogRepository
                  ? ApiManufacturerRepository(_catalog)
                  : PersistentManufacturerRepository(_catalog)),
        ),
        ChangeNotifierProvider(
          create: (c) => CarListNotifier(c.read<CarRepository>()),
        ),
        ChangeNotifierProvider(
          create: (c) =>
              ManufacturerListNotifier(c.read<ManufacturerRepository>()),
        ),
        ChangeNotifierProvider<CatalogReferenceNotifier>(
          create: (c) {
            final refs = CatalogReferenceNotifier(
              c.read<CarRepository>(),
              c.read<ManufacturerRepository>(),
              store: c.read<CatalogStore>(),
              includeOverview:
                  widget.auth?.can(AppPermission.viewStatistics) ?? true,
              includeDeleted:
                  widget.auth?.can(AppPermission.hardDelete) ?? true,
            );
            if (widget.auth == null || widget.auth!.isAuthenticated) {
              refs.load();
            }
            return refs;
          },
        ),
      ],
      child: MaterialApp.router(
        title: 'AutoCatalog — автосалон',
        debugShowCheckedModeBanner: false,
        locale: const Locale('ru'),
        supportedLocales: const [Locale('ru')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: _router,
        builder: (context, child) => widget.auth == null
            ? child ?? const SizedBox.shrink()
            : SessionGuard(
                auth: widget.auth!,
                child: child ?? const SizedBox.shrink(),
              ),
        theme: ThemeData(
          useMaterial3: true,
          fontFamily: 'AppRoboto',
          colorScheme:
              ColorScheme.fromSeed(
                seedColor: const Color(0xff55769a),
                brightness: Brightness.light,
                surface: const Color(0xfffbfcfd),
              ).copyWith(
                primary: const Color(0xff496b91),
                onPrimary: Colors.white,
                secondary: const Color(0xff7892ad),
                surface: const Color(0xfffbfcfd),
                onSurface: const Color(0xff263445),
                outline: const Color(0xffdfe5ec),
              ),
          scaffoldBackgroundColor: const Color(0xfff4f6f8),
          textTheme: const TextTheme(
            headlineLarge: TextStyle(
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
              color: Color(0xff263445),
            ),
            headlineMedium: TextStyle(
              fontSize: 27,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.3,
              color: Color(0xff263445),
            ),
            headlineSmall: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: Color(0xff263445),
            ),
            titleLarge: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w600,
              color: Color(0xff263445),
            ),
            titleMedium: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: Color(0xff344459),
            ),
            bodyLarge: TextStyle(
              fontSize: 15,
              height: 1.5,
              color: Color(0xff3d4b5d),
            ),
            bodyMedium: TextStyle(
              fontSize: 14,
              height: 1.5,
              color: Color(0xff586678),
            ),
            labelLarge: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          cardTheme: CardThemeData(
            color: const Color(0xfffdfefe),
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Color(0xffe3e8ee)),
            ),
          ),
          inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: Colors.white,
            hintStyle: const TextStyle(color: Color(0xff8995a4)),
            labelStyle: const TextStyle(color: Color(0xff59697b)),
            floatingLabelStyle: const TextStyle(color: Color(0xff496b91)),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(color: Color(0xffdce3eb)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(color: Color(0xffdce3eb)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: const BorderSide(
                color: Color(0xff6f8eaf),
                width: 1.5,
              ),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 15,
            ),
          ),
          filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xff496b91),
              side: const BorderSide(color: Color(0xffcbd6e2)),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          dividerColor: const Color(0xffe3e8ee),
          snackBarTheme: const SnackBarThemeData(
            behavior: SnackBarBehavior.floating,
          ),
        ),
      ),
    );
  }
}
