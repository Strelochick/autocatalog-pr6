import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../settings.dart';

class PageFrame extends StatelessWidget {
  const PageFrame({super.key, required this.child, this.wide = false});
  final Widget child;
  final bool wide;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = SettingsScope.of(context);
    // Доступно и в errorBuilder, где GoRouterState.of(context) отсутствует.
    final path = GoRouter.of(context).routeInformationProvider.value.uri.path;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  bottom: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.calculate_rounded,
                            color: theme.colorScheme.primary,
                            size: 30,
                          ),
                          TextButton(
                            onPressed: () => context.go('/'),
                            child: Text(
                              'Считай',
                              style: theme.textTheme.titleLarge,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            tooltip: settings.dark
                                ? 'Светлая тема'
                                : 'Тёмная тема',
                            onPressed: () => settings.toggleTheme(),
                            icon: Icon(
                              settings.dark
                                  ? Icons.light_mode_outlined
                                  : Icons.dark_mode_outlined,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 4,
                        children: [
                          for (final item in [
                            ('Главная', '/'),
                            ('Калькулятор', '/calculator'),
                            ('Валюты', '/converter'),
                          ])
                            TextButton(
                              style: TextButton.styleFrom(
                                backgroundColor:
                                    (item.$2 == '/'
                                        ? path == '/'
                                        : path.startsWith(item.$2))
                                    ? theme.colorScheme.primaryContainer
                                    : null,
                              ),
                              onPressed: () => context.go(item.$2),
                              child: Text(item.$1),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.symmetric(
                  horizontal: MediaQuery.sizeOf(context).width < 600 ? 16 : 32,
                  vertical: 36,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1000 : 560),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        child,
                        const SizedBox(height: 36),
                        Text(
                          'Считай • Калькулятор и конвертер валют',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SurfaceCard extends StatelessWidget {
  const SurfaceCard({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    elevation: 0,
    color: Theme.of(context).colorScheme.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(24),
      side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
    ),
    child: Padding(padding: const EdgeInsets.all(24), child: child),
  );
}

class ScreenHeading extends StatelessWidget {
  const ScreenHeading(this.title, this.description, {super.key});
  final String title;
  final String description;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextButton(
        onPressed: () => context.go('/'),
        child: const Text('На главную'),
      ),
      const SizedBox(height: 12),
      Text(title, style: Theme.of(context).textTheme.headlineMedium),
      const SizedBox(height: 8),
      Text(description, style: Theme.of(context).textTheme.bodyLarge),
      const SizedBox(height: 24),
    ],
  );
}
