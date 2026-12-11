import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../state/catalog_store.dart';
import '../widgets/app_sidebar.dart';
import 'entity_catalog_screen.dart';
import '../state/auth_notifier.dart';
import '../auth/role.dart';

class EntityDetailScreen extends StatelessWidget {
  final String kind;
  final int? id;
  const EntityDetailScreen({super.key, required this.kind, required this.id});
  @override
  Widget build(BuildContext context) {
    final store = context.watch<CatalogStore>(),
        r = id == null ? null : context.watch<CatalogStore>().byId(kind, id!);
    if (r == null) {
      return AppSidebar(
        child: Column(
          children: [
            const Text('Запись не найдена'),
            TextButton(
              onPressed: () => context.go('/$kind'),
              child: const Text('В каталог'),
            ),
          ],
        ),
      );
    }
    final fields = kind == 'customers'
        ? {
            'Фамилия': r['lastName'],
            'Имя': r['firstName'],
            'Отчество': r['patronymic'],
            'Email': r['email'],
            'Телефон': r['phone'],
            'Дата рождения': '${r['birthDate']}'.split('T').first,
            'Адрес': r['address'],
            'Удостоверение': licenseStatus(r),
          }
        : kind == 'models'
        ? {
            'Производитель': store.byId(
              'manufacturers',
              r['manufacturerId'] as int,
            )?['name'],
            'Начало производства': r['productionStartYear'],
            'Окончание производства': r['productionEndYear'] ?? 'Выпускается',
            'Описание': r['description'],
          }
        : {'Описание': r['description']};
    final license = r['driverLicense'] as Map?;
    final auth = context.watch<AuthNotifier?>();
    final canManage =
        auth == null ||
        auth.can(
          kind == 'customers'
              ? AppPermission.manageCustomers
              : AppPermission.manageReferenceData,
        );
    return AppSidebar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: () => context.go('/$kind'),
            icon: const Icon(Icons.chevron_left),
            label: const Text('В каталог'),
          ),
          Text(
            kind == 'customers'
                ? '${r['lastName']} ${r['firstName']}'
                : '${r['name']}',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 16),
          if (canManage && r['deletedAt'] == null)
            FilledButton.icon(
              onPressed: () => context.push('/$kind/$id/edit'),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Редактировать'),
            ),
          if (r['deletedAt'] != null)
            const Chip(label: Text('Запись логически удалена')),
          const SizedBox(height: 18),
          ...fields.entries.map(
            (e) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('${e.key}: ${e.value ?? '—'}'),
            ),
          ),
          if (kind == 'models') ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: store.categories
                  .where((c) => (r['categoryIds'] as List).contains(c.id))
                  .map(
                    (c) => ActionChip(
                      label: Text(c.name),
                      onPressed: () => context.push('/categories/${c.id}'),
                    ),
                  )
                  .toList(),
            ),
            TextButton(
              onPressed: () => context.go('/cars?modelId=$id'),
              child: const Text('Автомобили этой модели'),
            ),
            TextButton(
              onPressed: () =>
                  context.push('/manufacturers/${r['manufacturerId']}'),
              child: const Text('О производителе'),
            ),
          ],
          if (kind == 'categories') ...[
            Text(
              'Связанных моделей: ${store.all('models').where((m) => (m['categoryIds'] as List).contains(id)).length}',
            ),
            TextButton(
              onPressed: () => context.go('/models?categoryId=$id'),
              child: const Text('Модели этой категории'),
            ),
          ],
          if (license != null) ...[
            const SizedBox(height: 20),
            Text(
              'Водительское удостоверение',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text('Номер: ${license['number']}'),
            Text('Выдано: ${'${license['issueDate']}'.split('T').first}'),
            Text(
              'Действует до: ${'${license['expiryDate']}'.split('T').first}',
            ),
            Text('Категории: ${(license['categories'] as List).join(', ')}'),
          ],
        ],
      ),
    );
  }
}
