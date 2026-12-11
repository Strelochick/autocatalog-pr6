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
import 'screens/admin_overview_screen.dart';
import 'screens/quote_screen.dart';
import 'screens/comparison_screen.dart';
import 'screens/car_loan_screen.dart';
import 'screens/orders_screen.dart';
import 'screens/order_detail_screen.dart';
import 'screens/order_form_screen.dart';
import 'screens/dealership_profile_screens.dart';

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
  bool under(String root) => path == root || path.startsWith('$root/');
  if ((under('/cabinet') || under('/my-orders')) && role != AppRole.customer) {
    return '/forbidden';
  }
  if (under('/manager') && role != AppRole.manager) return '/forbidden';
  if (under('/admin') && role != AppRole.administrator) {
    return '/forbidden';
  }
  if (under('/orders') && role == AppRole.customer) return '/forbidden';
  if (under('/orders') &&
      (path.endsWith('/new') || path.endsWith('/edit')) &&
      role != AppRole.manager) {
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
      builder: (_, state) => AdminUsersScreen(uri: state.uri),
    ),
    GoRoute(path: '/admin', builder: (_, _) => const AdminOverviewScreen()),
    GoRoute(
      path: '/cabinet/contacts',
      builder: (_, _) => const ContactFormScreen(),
      onExit: (_, _) =>
          FormExitGuard.canLeave(force: auth != null && !auth.isAuthenticated),
    ),
    GoRoute(
      path: '/admin/users/new',
      builder: (_, _) => const AccountFormScreen(),
      onExit: (_, _) =>
          FormExitGuard.canLeave(force: auth != null && !auth.isAuthenticated),
    ),
    GoRoute(
      path: '/admin/users/:id/edit',
      builder: (_, state) => AccountFormScreen(
        key: ValueKey('account:${state.pathParameters['id']}'),
        id: state.pathParameters['id'],
      ),
      onExit: (_, _) =>
          FormExitGuard.canLeave(force: auth != null && !auth.isAuthenticated),
    ),
    GoRoute(
      path: '/manager/quote',
      builder: (_, state) => QuoteScreen(
        initialCarId: state.uri.queryParameters.containsKey('car')
            ? int.tryParse(state.uri.queryParameters['car']!) ?? -1
            : null,
      ),
      onExit: (_, _) =>
          FormExitGuard.canLeave(force: auth != null && !auth.isAuthenticated),
    ),
    GoRoute(
      path: '/compare',
      builder: (_, state) => ComparisonScreen(uri: state.uri),
    ),
    GoRoute(
      path: '/car-loan',
      builder: (_, state) => CarLoanScreen(
        initialCarId: state.uri.queryParameters.containsKey('car')
            ? int.tryParse(state.uri.queryParameters['car']!) ?? -1
            : null,
      ),
    ),
    for (final mine in [false, true]) ...[
      GoRoute(
        path: mine ? '/my-orders' : '/orders',
        builder: (_, state) => OrdersScreen(
          key: ValueKey(mine ? 'my-orders' : 'orders'),
          uri: state.uri,
          mine: mine,
        ),
      ),
    ],
    GoRoute(
      path: '/orders/new',
      builder: (_, _) => const OrderFormScreen(),
      onExit: (_, _) =>
          FormExitGuard.canLeave(force: auth != null && !auth.isAuthenticated),
    ),
    GoRoute(
      path: '/orders/:id/edit',
      builder: (_, state) => OrderFormScreen(
        key: ValueKey('order-edit:${state.pathParameters['id']}'),
        orderId: state.pathParameters['id'],
      ),
      onExit: (_, _) =>
          FormExitGuard.canLeave(force: auth != null && !auth.isAuthenticated),
    ),
    for (final pair in [
      ('items', OrderEditorKind.item),
      ('payments', OrderEditorKind.payment),
    ]) ...[
      GoRoute(
        path: '/orders/:id/${pair.$1}/new',
        builder: (_, state) => OrderFormScreen(
          key: ValueKey('${state.pathParameters['id']}:${pair.$1}:new'),
          orderId: state.pathParameters['id'],
          kind: pair.$2,
        ),
        onExit: (_, _) => FormExitGuard.canLeave(
          force: auth != null && !auth.isAuthenticated,
        ),
      ),
      GoRoute(
        path: '/orders/:id/${pair.$1}/:record/edit',
        builder: (_, state) => OrderFormScreen(
          key: ValueKey(
            '${state.pathParameters['id']}:${pair.$1}:${state.pathParameters['record']}',
          ),
          orderId: state.pathParameters['id'],
          recordId: state.pathParameters['record'],
          kind: pair.$2,
        ),
        onExit: (_, _) => FormExitGuard.canLeave(
          force: auth != null && !auth.isAuthenticated,
        ),
      ),
    ],
    for (final mine in [false, true])
      GoRoute(
        path: mine ? '/my-orders/:id' : '/orders/:id',
        builder: (_, state) => OrderDetailScreen(
          key: ValueKey(
            '${mine ? 'mine' : 'all'}:${state.pathParameters['id']}',
          ),
          id: state.pathParameters['id']!,
          mine: mine,
        ),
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
        onExit: (_, state) => FormExitGuard.canLeave(
          force: auth != null && !auth.isAuthenticated,
        ),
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
        onExit: (_, state) => FormExitGuard.canLeave(
          force: auth != null && !auth.isAuthenticated,
        ),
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
