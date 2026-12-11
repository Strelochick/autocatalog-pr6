import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../data/seed_data.dart';
import '../models/car.dart';
import '../models/comparison_query.dart';
import '../repositories/car_repository.dart';
import '../services/order_pricing.dart';
import '../state/comparison_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/car_card.dart';
import '../widgets/car_picker.dart';
import '../widgets/sales_widgets.dart';

class ComparisonEntry {
  const ComparisonEntry(this.id, this.car, this.error);
  final int id;
  final Car? car;
  final String? error;
}

class ComparisonScreen extends StatefulWidget {
  const ComparisonScreen({super.key, required this.uri});
  final Uri uri;
  @override
  State<ComparisonScreen> createState() => _ComparisonScreenState();
}

class _ComparisonScreenState extends State<ComparisonScreen> {
  late final _selection = context.read<ComparisonNotifier>();
  late List<int> _ids;
  late Future<List<ComparisonEntry>> _future;
  String? _queryError;
  bool _onlyDifferences = false;
  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant ComparisonScreen old) {
    super.didUpdateWidget(old);
    if (old.uri != widget.uri) _sync();
  }

  void _sync() {
    _queryError = null;
    try {
      _ids = widget.uri.queryParameters.containsKey('ids')
          ? ComparisonQuery.fromUri(widget.uri).ids
          : _selection.ids;
    } on FormatException catch (e) {
      _queryError = e.message;
      _ids = [];
    }
    _future = _load();
    if (_queryError == null) {
      final uri = widget.uri, ids = [..._ids];
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.uri != uri) return;
        _selection.replace(ids);
        if (!uri.queryParameters.containsKey('ids') && ids.isNotEmpty) {
          context.replace(ComparisonQuery(ids).toUri().toString());
        }
      });
    }
  }

  Future<List<ComparisonEntry>> _load() async {
    if (_queryError != null) return [];
    final repository = context.read<CarRepository>();
    return Future.wait(
      _ids.map((id) async {
        try {
          final car = await repository.findById(id);
          return car == null || car.isDeleted
              ? ComparisonEntry(id, null, 'Автомобиль недоступен или удалён')
              : ComparisonEntry(id, car, null);
        } catch (e) {
          return ComparisonEntry(id, null, '$e');
        }
      }),
    );
  }

  void _go(List<int> ids) {
    _selection.replace(ids);
    context.go(ComparisonQuery(ids).toUri().toString());
  }

  Future<void> _add() async {
    final car = await showDialog<Car>(
      context: context,
      builder: (_) => CarPicker(
        title: 'Автомобили для сравнения',
        repository: context.read<CarRepository>(),
        selected: _ids.toSet(),
      ),
    );
    if (car == null || !mounted || _ids.contains(car.id)) return;
    _go([..._ids, car.id]);
  }

  Future<void> _copy() async {
    try {
      await Clipboard.setData(
        ClipboardData(
          text: ComparisonQuery(_ids).shareUri(Uri.base).toString(),
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Ссылка на сравнение скопирована')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Не удалось скопировать ссылку. Скопируйте адрес страницы.',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => AppSidebar(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SalesHeading(
          'Сравнение автомобилей',
          'Выберите два или три автомобиля и сопоставьте характеристики.',
          actions: [
            if (_queryError == null && _ids.length < 3)
              FilledButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add),
                label: const Text('Добавить автомобиль'),
              ),
            if (_ids.length >= 2)
              OutlinedButton.icon(
                onPressed: _copy,
                icon: const Icon(Icons.link),
                label: const Text('Скопировать ссылку'),
              ),
            OutlinedButton.icon(
              onPressed: () => context.go('/cars'),
              icon: const Icon(Icons.directions_car_outlined),
              label: const Text('В каталог'),
            ),
          ],
        ),
        if (_queryError != null)
          SalesNotice(
            'Не удалось открыть сравнение',
            _queryError!,
            action: TextButton(
              onPressed: () => _go(_selection.ids),
              child: const Text('К моему сравнению'),
            ),
          )
        else if (_ids.isEmpty)
          const SalesNotice(
            'Добавьте автомобили для сравнения',
            'Нажмите «Сравнить» в каталоге или выберите автомобиль здесь. Можно добавить до трёх экземпляров.',
            icon: Icons.compare_arrows,
          )
        else
          FutureBuilder<List<ComparisonEntry>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              final entries = snapshot.data ?? [];
              final cars = entries
                  .where((e) => e.car != null)
                  .map((e) => e.car!)
                  .toList();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  LayoutBuilder(
                    builder: (_, box) {
                      final columns = box.maxWidth < 600 ? 1 : entries.length;
                      final width =
                          (box.maxWidth - (columns - 1) * 16) / columns;
                      return Wrap(
                        spacing: 16,
                        runSpacing: 16,
                        children: [
                          for (var i = 0; i < entries.length; i++)
                            SizedBox(
                              width: width,
                              child: _carCard(entries[i], i + 1),
                            ),
                        ],
                      );
                    },
                  ),
                  if (entries.any((e) => e.error != null))
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () => setState(() {
                          _future = _load();
                        }),
                        icon: const Icon(Icons.refresh),
                        label: const Text('Повторить загрузку'),
                      ),
                    ),
                  const SizedBox(height: 20),
                  if (cars.length < 2)
                    const SalesNotice(
                      'Для сравнения нужны два доступных автомобиля',
                      'Добавьте ещё один автомобиль или замените недоступную запись.',
                    )
                  else ...[
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Только различия'),
                      value: _onlyDifferences,
                      onChanged: (v) => setState(() => _onlyDifferences = v),
                    ),
                    const SizedBox(height: 12),
                    _attributes(cars),
                  ],
                ],
              );
            },
          ),
      ],
    ),
  );
  Widget _carCard(ComparisonEntry entry, int number) {
    final car = entry.car;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (car != null && car.imageUrl.isNotEmpty)
            CarPhoto(car: car, height: 150),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Автомобиль $number',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  car == null
                      ? 'Автомобиль №${entry.id}'
                      : '${car.brand} ${car.model}',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                if (car != null) ...[
                  const SizedBox(height: 8),
                  Text(_price(car)),
                  Text('VIN: ${car.vin}'),
                  TextButton(
                    onPressed: () => context.go('/cars/${car.id}'),
                    child: const Text('Подробнее'),
                  ),
                ] else
                  Text(entry.error!),
                TextButton.icon(
                  onPressed: () =>
                      _go(_ids.where((id) => id != entry.id).toList()),
                  icon: const Icon(Icons.close, size: 18),
                  label: const Text('Убрать из сравнения'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _attributes(List<Car> cars) {
    final fields = <(String, String Function(Car))>[
      ('Цена', _price),
      ('Год выпуска', (c) => '${c.year}'),
      ('Пробег', (c) => '${c.mileage} км'),
      ('Мощность', (c) => '${c.horsepower} л.с.'),
      ('Тип кузова', (c) => bodyTypes[c.bodyTypeId] ?? 'Не указан'),
      ('Двигатель', (c) => c.engine),
      (
        'Объём двигателя',
        (c) => c.engineVolume > 0
            ? '${c.engineVolume} л'
            : '${c.engine} ${c.fuelType}'.toLowerCase().contains('электр')
            ? 'Не применяется'
            : 'Не указан',
      ),
      ('Коробка передач', (c) => c.transmission),
      ('Топливо', (c) => c.fuelType),
      ('Цвет', (c) => c.color.isEmpty ? 'Не указан' : c.color),
      ('VIN', (c) => c.vin),
    ];
    final shown = fields
        .where((f) => !_onlyDifferences || cars.map(f.$2).toSet().length > 1)
        .toList();
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth < 650) {
          return Column(
            children: [
              for (final field in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            field.$1,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          for (final car in cars)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Text(
                                '${car.brand} ${car.model}: ${field.$2(car)}',
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        }
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {0: FixedColumnWidth(150)},
              border: TableBorder(
                horizontalInside: BorderSide(
                  color: Theme.of(context).dividerColor,
                ),
              ),
              children: [
                TableRow(
                  children: [
                    _cell('Характеристика', strong: true),
                    for (final c in cars)
                      _cell('${c.brand} ${c.model}', strong: true),
                  ],
                ),
                for (final field in shown)
                  TableRow(
                    children: [
                      _cell(field.$1, strong: true),
                      for (final c in cars) _cell(field.$2(c)),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _cell(String value, {bool strong = false}) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
    child: Text(
      value,
      style: TextStyle(
        fontWeight: strong ? FontWeight.w600 : FontWeight.normal,
      ),
    ),
  );
  String _price(Car car) {
    final minor = MoneyInput.tryParse(car.price.toString());
    return minor == null ? 'Цена недоступна' : MoneyInput.format(minor);
  }
}
