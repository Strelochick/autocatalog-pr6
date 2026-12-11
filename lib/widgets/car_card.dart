import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/car.dart';
import '../data/seed_data.dart';
import '../data/car_photos.dart';
import 'comparison_actions.dart';

String priceText(double value) =>
    '${value.toStringAsFixed(0).replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ' ')} ₽';

class CarPhoto extends StatelessWidget {
  final Car car;
  final double height;
  const CarPhoto({super.key, required this.car, this.height = 200});

  @override
  Widget build(BuildContext context) {
    if (car.imageUrl.isEmpty) return const SizedBox.shrink();
    return Image.asset(
      car.imageUrl,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      semanticLabel: 'Фотография ${car.brand} ${car.model}',
      errorBuilder: (_, error, stack) => const SizedBox.shrink(),
    );
  }
}

class CarPhotoCredit extends StatelessWidget {
  final Car car;
  const CarPhotoCredit({super.key, required this.car});

  @override
  Widget build(BuildContext context) {
    final photo = carPhotos[car.id];
    if (photo == null || photo.asset != car.imageUrl) {
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xff63758f),
          textStyle: Theme.of(context).textTheme.labelMedium,
          visualDensity: VisualDensity.compact,
        ),
        icon: const Icon(Icons.info_outline, size: 15),
        label: const Text('О фотографии модели'),
        onPressed: () => showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('О фотографии'),
            content: SingleChildScrollView(
              child: SelectableText(
                '${photo.label}\n\nФото: ${photo.author}\nЛицензия: ${photo.license}\n${photo.licenseUrl}\n\nИсточник: ${photo.source}\n\nФотография показывает модель автомобиля. Год, цвет и комплектация могут отличаться от записи каталога.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Закрыть'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CarCard extends StatelessWidget {
  final Car car;
  final String manufacturer;
  final bool selected;
  final VoidCallback? onSelect;
  final List<Widget> actions;
  const CarCard({
    super.key,
    required this.car,
    required this.manufacturer,
    this.selected = false,
    this.onSelect,
    this.actions = const [],
  });
  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (car.imageUrl.isNotEmpty)
          Stack(
            children: [
              CarPhoto(car: car),
              if (onSelect != null)
                Positioned(
                  top: 8,
                  left: 8,
                  child: Material(
                    color: Colors.white,
                    shape: const CircleBorder(),
                    child: Checkbox(
                      value: selected,
                      onChanged: (_) => onSelect!(),
                    ),
                  ),
                ),
            ],
          ),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (car.isDeleted) const Chip(label: Text('Удалён')),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '${car.brand} ${car.model}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (car.imageUrl.isEmpty && onSelect != null)
                    Checkbox(value: selected, onChanged: (_) => onSelect!()),
                ],
              ),
              if (car.imageUrl.isNotEmpty) CarPhotoCredit(car: car),
              const SizedBox(height: 6),
              Text(
                '$manufacturer · ${car.year} · ${bodyTypes[car.bodyTypeId]}',
              ),
              const SizedBox(height: 8),
              Text('${car.horsepower} л.с. · ${car.engine}'),
              const SizedBox(height: 12),
              Text(
                priceText(car.price),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: const Color(0xff496b91),
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 4,
                children: [
                  OutlinedButton(
                    onPressed: () => context.push('/cars/${car.id}'),
                    child: const Text('Подробнее'),
                  ),
                  if (!car.isDeleted) CompareButton(carId: car.id),
                  ...actions,
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
