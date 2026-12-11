import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../state/catalog_store.dart';
import '../state/catalog_reference_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/sales_widgets.dart';

class AdminOverviewScreen extends StatelessWidget {
  const AdminOverviewScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final store = context.watch<CatalogStore>();
    final refs = context.watch<CatalogReferenceNotifier>();
    return AppSidebar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SalesHeading(
            'Администрирование',
            'Учётные записи, доступ и восстановление данных автосалона.',
          ),
          LayoutBuilder(
            builder: (_, box) {
              final width = box.maxWidth < 620
                  ? box.maxWidth
                  : (box.maxWidth - 16) / 2;
              return Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  _tile(
                    context,
                    width,
                    'Пользователи и роли',
                    'Назначение ролей и контроль доступа.',
                    Icons.admin_panel_settings_outlined,
                    '/admin/users',
                  ),
                  _tile(
                    context,
                    width,
                    'Заказы',
                    'Просмотр заказов и административные действия.',
                    Icons.receipt_long_outlined,
                    '/orders',
                  ),
                  for (final pair in [
                    ('cars', 'Автомобили', Icons.directions_car_outlined),
                    ('customers', 'Клиенты', Icons.people_outline),
                    ('manufacturers', 'Производители', Icons.factory_outlined),
                    ('models', 'Модели', Icons.car_repair_outlined),
                    ('categories', 'Категории', Icons.category_outlined),
                  ])
                    _tile(
                      context,
                      width,
                      'Удалённые: ${pair.$2.toLowerCase()}',
                      'Просмотр, восстановление и окончательное удаление.',
                      pair.$3,
                      '/${pair.$1}?includeDeleted=true',
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            'Сведения о каталоге',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          if (refs.loading)
            const LinearProgressIndicator()
          else if (refs.error != null)
            SalesNotice(
              'Не удалось загрузить сведения',
              refs.error!,
              action: TextButton(
                onPressed: refs.load,
                child: const Text('Повторить'),
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                Chip(label: Text('Автомобилей: ${refs.carTotal}')),
                Chip(label: Text('Моделей: ${store.count('models')}')),
                Chip(label: Text('Производителей: ${refs.manufacturerTotal}')),
                Chip(label: Text('Клиентов: ${store.count('customers')}')),
              ],
            ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    double width,
    String title,
    String subtitle,
    IconData icon,
    String path,
  ) => SizedBox(
    width: width,
    child: Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => context.go(path),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                size: 28,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 14),
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 8),
              Text(subtitle),
              const SizedBox(height: 12),
              const Icon(Icons.arrow_forward, size: 20),
            ],
          ),
        ),
      ),
    ),
  );
}
