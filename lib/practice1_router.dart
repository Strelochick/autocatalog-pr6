import 'package:go_router/go_router.dart';
import 'screens/practice1_home_screen.dart';
import 'screens/calculator_screen.dart';
import 'screens/converter_screen.dart';
import 'screens/result_screen.dart';
import 'screens/not_found_screen.dart';

GoRouter createRouter({String? initialLocation}) => GoRouter(
  // null в приложении: берём начальный адрес из браузера, включая deep link.
  initialLocation: initialLocation,
  routes: [
    GoRoute(path: '/', builder: (context, state) => const HomeScreen()),
    GoRoute(
      path: '/calculator',
      builder: (context, state) => const CalculatorScreen(),
    ),
    GoRoute(
      path: '/calculator/result',
      builder: (context, state) =>
          ResultScreen(query: state.uri.queryParameters, converter: false),
    ),
    GoRoute(
      path: '/converter',
      builder: (context, state) => const ConverterScreen(),
    ),
    GoRoute(
      path: '/converter/result',
      builder: (context, state) =>
          ResultScreen(query: state.uri.queryParameters, converter: true),
    ),
  ],
  errorBuilder: (context, state) =>
      NotFoundScreen(location: state.uri.toString()),
);
