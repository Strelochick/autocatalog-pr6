import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../models/manufacturer.dart';

class ManufacturerCard extends StatelessWidget {
  final Manufacturer manufacturer;
  final int count;
  final bool selected;
  final VoidCallback onSelect;
  final List<Widget> actions;
  const ManufacturerCard({
    super.key,
    required this.manufacturer,
    required this.count,
    required this.selected,
    required this.onSelect,
    required this.actions,
  });
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 30,
                child: Text(
                  manufacturer.logo.length > 4
                      ? manufacturer.logo.substring(0, 3)
                      : manufacturer.logo,
                ),
              ),
              const Spacer(),
              Checkbox(value: selected, onChanged: (_) => onSelect()),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            manufacturer.name,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          Text(
            '${manufacturer.country} · с ${manufacturer.foundationYear} года',
          ),
          Text('Автомобилей: $count'),
          if (manufacturer.isDeleted) const Chip(label: Text('Удалён')),
          const SizedBox(height: 12),
          Wrap(
            children: [
              OutlinedButton(
                onPressed: () =>
                    context.push('/manufacturers/${manufacturer.id}'),
                child: const Text('Подробнее'),
              ),
              ...actions,
            ],
          ),
        ],
      ),
    ),
  );
}
