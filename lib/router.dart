import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'screens/home_screen.dart';
import 'screens/cars_screen.dart';
import 'screens/manufacturers_screen.dart';
import 'screens/car_detail_screen.dart';
import 'screens/manufacturer_detail_screen.dart';
import 'widgets/app_sidebar.dart';
import 'screens/entity_form_screen.dart';
import 'screens/entity_catalog_screen.dart';
import 'screens/entity_detail_screen.dart';
import 'widgets/forms/form_exit_guard.dart';
import 'widgets/catalog_ready.dart';
import 'auth/role.dart';
import 'screens/auth_screens.dart';
import 'state/auth_notifier.dart';

String? redirectForAuth(AuthNotifier auth, Uri uri) {
  final path = uri.path;
  final isPublic = path == '/login' || path == '/register';
  if (!auth.isAuthenticated && !isPublic) {
    return Uri(
      path: '/login',
      queryParameters: {
        'from': uri.toString(),
        if (auth.logoutReason != null) 'reason': auth.logoutReason!,
      },
    ).toString();
  }
  if (auth.isAuthenticated && isPublic) {
    final from = uri.queryParameters['from'];
    if (from != null && from.startsWith('/') && !from.startsWith('//')) {
      final target = Uri.tryParse(from);
      if (target != null &&
          !target.hasScheme &&
          !target.hasAuthority &&
          target.path != '/login' &&
          target.path != '/register') {
        return from;
      }
    }
    return '/';
  }
  if (!auth.isAuthenticated) return null;
  final role = auth.user?.role;
  if (path == '/cabinet' && role != AppRole.customer) return '/forbidden';
  if (path == '/manager' && role != AppRole.manager) return '/forbidden';
  if (path == '/admin/users' && role != AppRole.administrator) {
    return '/forbidden';
  }
  if (uri.queryParameters['includeDeleted'] == 'true' &&
      role != AppRole.administrator) {
    return '/forbidden';
  }
  if ((path == '/customers' || path.startsWith('/customers/')) &&
      role == AppRole.customer) {
    return '/forbidden';
  }
  final isMutation = path.endsWith('/new') || path.endsWith('/edit');
  if (isMutation && role == AppRole.customer) return '/forbidden';
  return null;
}

GoRouter createRouter({
  String? initialLocation,
  AuthNotifier? auth,
}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: auth,
  redirect: auth == null
      ? null
      : (context, state) => redirectForAuth(auth, state.uri),
  routes: [
    GoRoute(
      path: '/login',
      builder: (_, state) => LoginScreen(
        from: state.uri.queryParameters['from'],
        reason: state.uri.queryParameters['reason'],
        registered: state.uri.queryParameters['registered'] == '1',
      ),
    ),
    GoRoute(path: '/register', builder: (_, state) => const RegisterScreen()),
    GoRoute(path: '/forbidden', builder: (_, state) => const ForbiddenScreen()),
    GoRoute(
      path: '/cabinet',
      builder: (_, state) => const CustomerCabinetScreen(),
    ),
    GoRoute(
      path: '/manager',
      builder: (_, state) => const ManagerWorkspaceScreen(),
    ),
    GoRoute(
      path: '/admin/users',
      builder: (_, state) => const AdminUsersScreen(),
    ),
    GoRoute(path: '/', builder: (_, state) => const HomeScreen()),
    for (final kind in [
      'cars',
      'manufacturers',
      'models',
      'categories',
      'customers',
    ]) ...[
      GoRoute(
        path: '/$kind/new',
        builder: (_, state) => CatalogReady(
          key: ValueKey('$kind/new'),
          kind: kind,
          child: EntityFormScreen(key: ValueKey('$kind/new'), kind: kind),
        ),
        onExit: (_, state) => FormExitGuard.canLeave(),
      ),
      GoRoute(
        path: '/$kind/:id/edit',
        builder: (_, state) => CatalogReady(
          key: ValueKey('$kind/${state.pathParameters['id']}/edit'),
          kind: kind,
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
          child: EntityFormScreen(
            key: ValueKey('$kind/${state.pathParameters['id']}/edit'),
            kind: kind,
            id: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
          ),
        ),
        onExit: (_, state) => FormExitGuard.canLeave(),
      ),
    ],
    for (final kind in ['models', 'categories', 'customers']) ...[
      GoRoute(
        path: '/$kind',
        builder: (_, state) => EntityCatalogScreen(
          key: ValueKey(kind),
          kind: kind,
          uri: state.uri,
        ),
      ),
      GoRoute(
        path: '/$kind/:id',
        builder: (_, state) => CatalogReady(
          key: ValueKey('$kind/${state.pathParameters['id']}'),
          kind: kind,
          id: int.tryParse(state.pathParameters['id'] ?? '') ?? -1,
          child: EntityDetailScreen(
            kind: kind,
            id: int.tryParse(state.pathParameters['id'] ?? ''),
          ),
        ),
      ),
    ],
    GoRoute(
      path: '/cars',
      builder: (_, state) => CarsScreen(uri: state.uri),
    ),
    GoRoute(
      path: '/cars/:id',
      builder: (_, state) =>
          CarDetailScreen(id: int.tryParse(state.pathParameters['id'] ?? '')),
    ),
    GoRoute(
      path: '/manufacturers',
      builder: (_, state) => ManufacturersScreen(uri: state.uri),
    ),
    GoRoute(
      path: '/manufacturers/:id',
      builder: (_, state) => ManufacturerDetailScreen(
        id: int.tryParse(state.pathParameters['id'] ?? ''),
      ),
    ),
  ],
  errorBuilder: (context, state) => AppSidebar(
    child: Column(
      children: [
        const Text('Страница не найдена'),
        TextButton(
          onPressed: () => context.go('/'),
          child: const Text('На главную'),
        ),
      ],
    ),
  ),
);
