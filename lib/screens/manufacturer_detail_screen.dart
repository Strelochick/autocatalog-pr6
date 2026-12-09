import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../models/manufacturer.dart';
import '../models/car_query.dart';
import '../state/manufacturer_list_notifier.dart';
import '../state/catalog_reference_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../state/auth_notifier.dart';
import '../auth/role.dart';

class ManufacturerDetailScreen extends StatefulWidget {
  final int? id;
  const ManufacturerDetailScreen({super.key, required this.id});
  @override
  State<ManufacturerDetailScreen> createState() =>
      _ManufacturerDetailScreenState();
}

class _ManufacturerDetailScreenState extends State<ManufacturerDetailScreen> {
  Object? _referenceSnapshot;
  late Future<Manufacturer?> _item = _load();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final snapshot = context.watch<CatalogReferenceNotifier>().manufacturers;
    if (!identical(_referenceSnapshot, snapshot)) {
      _referenceSnapshot = snapshot;
      _item = _load();
    }
  }

  Future<Manufacturer?> _load() => widget.id == null
      ? Future.value()
      : context.read<ManufacturerListNotifier>().findById(widget.id!);
  @override
  void didUpdateWidget(covariant ManufacturerDetailScreen old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _item = _load();
  }

  @override
  Widget build(BuildContext context) => AppSidebar(
    child: FutureBuilder<Manufacturer?>(
      future: _item,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Column(
            children: [
              const Text('Не удалось загрузить производителя'),
              OutlinedButton(
                onPressed: () => setState(() => _item = _load()),
                child: const Text('Повторить'),
              ),
            ],
          );
        }
        final m = snapshot.data;
        if (m == null) {
          return Column(
            children: [
              const Text('Запись не найдена'),
              TextButton(
                onPressed: () => context.go('/manufacturers'),
                child: const Text('В каталог'),
              ),
            ],
          );
        }
        final refs = context.watch<CatalogReferenceNotifier>();
        final auth = context.watch<AuthNotifier?>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton.icon(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go('/manufacturers');
                }
              },
              icon: const Icon(Icons.chevron_left),
              label: const Text('К производителям'),
            ),
            const SizedBox(height: 18),
            CircleAvatar(
              radius: 48,
              child: Text(
                m.logo,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(m.name, style: Theme.of(context).textTheme.headlineLarge),
            const SizedBox(height: 16),
            if (auth == null || auth.can(AppPermission.manageReferenceData))
              FilledButton.icon(
                onPressed: () => context.push('/manufacturers/${m.id}/edit'),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Редактировать'),
              ),
            if (m.isDeleted)
              const Chip(label: Text('Запись логически удалена')),
            const SizedBox(height: 12),
            Text('${m.country} · Основан в ${m.foundationYear} году'),
            if (m.website.isNotEmpty) Text('Сайт: ${m.website}'),
            const SizedBox(height: 24),
            Text(m.description, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 24),
            Text('Автомобилей в каталоге: ${refs.countFor(m.id)}'),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () =>
                  context.go(CarQuery(manufacturerId: m.id).toUri().toString()),
              child: const Text('Автомобили производителя'),
            ),
            TextButton(
              onPressed: () => context.go('/models?manufacturerId=${m.id}'),
              child: const Text('Модели производителя'),
            ),
          ],
        );
      },
    ),
  );
}
