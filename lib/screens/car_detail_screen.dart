import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import '../models/car.dart';
import '../state/car_list_notifier.dart';
import '../state/catalog_reference_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../state/auth_notifier.dart';
import '../auth/role.dart';
import '../widgets/car_card.dart';
import '../data/seed_data.dart';
import '../widgets/comparison_actions.dart';

class CarDetailScreen extends StatefulWidget {
  final int? id;
  const CarDetailScreen({super.key, required this.id});
  @override
  State<CarDetailScreen> createState() => _CarDetailScreenState();
}

class _CarDetailScreenState extends State<CarDetailScreen> {
  Object? _referenceSnapshot;
  late Future<Car?> _item = _load();
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final snapshot = context.watch<CatalogReferenceNotifier>().cars;
    if (!identical(_referenceSnapshot, snapshot)) {
      _referenceSnapshot = snapshot;
      _item = _load();
    }
  }

  Future<Car?> _load() => widget.id == null
      ? Future.value()
      : context.read<CarListNotifier>().findById(widget.id!);
  @override
  void didUpdateWidget(covariant CarDetailScreen old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _item = _load();
  }

  @override
  Widget build(BuildContext context) => AppSidebar(
    child: FutureBuilder<Car?>(
      future: _item,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Column(
            children: [
              const Text('Не удалось загрузить автомобиль'),
              OutlinedButton(
                onPressed: () => setState(() => _item = _load()),
                child: const Text('Повторить'),
              ),
            ],
          );
        }
        final c = snapshot.data;
        if (c == null) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Запись не найдена'),
              TextButton(
                onPressed: () => context.go('/cars'),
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
                  context.go('/cars');
                }
              },
              icon: const Icon(Icons.chevron_left),
              label: const Text('К автомобилям'),
            ),
            Text(
              '${c.brand} ${c.model}',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                if (auth == null || auth.can(AppPermission.manageCars))
                  FilledButton.icon(
                    onPressed: () => context.push('/cars/${c.id}/edit'),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Редактировать'),
                  ),
                if (!c.isDeleted) CompareButton(carId: c.id),
                if (!c.isDeleted)
                  OutlinedButton.icon(
                    onPressed: () => context.go('/car-loan?car=${c.id}'),
                    icon: const Icon(Icons.calculate_outlined),
                    label: const Text('Рассчитать кредит'),
                  ),
                if (!c.isDeleted &&
                    auth?.can(AppPermission.prepareQuotes) == true)
                  FilledButton.tonalIcon(
                    onPressed: () => context.go(
                      Uri(
                        path: '/manager/quote',
                        queryParameters: {'car': '${c.id}'},
                      ).toString(),
                    ),
                    icon: const Icon(Icons.calculate_outlined),
                    label: const Text('Рассчитать стоимость'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text('${c.year} · ${bodyTypes[c.bodyTypeId]}'),
            if (c.isDeleted)
              const Chip(label: Text('Запись логически удалена')),
            const SizedBox(height: 24),
            if (c.imageUrl.isNotEmpty) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: CarPhoto(car: c, height: 360),
              ),
              CarPhotoCredit(car: c),
              const SizedBox(height: 24),
            ],
            Text(
              priceText(c.price),
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 18),
            Text(c.description),
            const SizedBox(height: 18),
            ...{
              'VIN': c.vin,
              'Производитель': refs.manufacturerName(c.manufacturerId),
              'Двигатель': c.engine,
              'Объём': '${c.engineVolume} л',
              'Мощность': '${c.horsepower} л.с.',
              'Коробка передач': c.transmission,
              'Топливо': c.fuelType,
              'Цвет': c.color,
              'Пробег': '${c.mileage} км',
            }.entries.map(
              (e) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 7),
                child: Text('${e.key}: ${e.value}'),
              ),
            ),
            TextButton(
              onPressed: () =>
                  context.push('/manufacturers/${c.manufacturerId}'),
              child: const Text('О производителе'),
            ),
            if (c.modelId != null)
              TextButton(
                onPressed: () => context.push('/models/${c.modelId}'),
                child: const Text('О модели'),
              ),
          ],
        );
      },
    ),
  );
}
