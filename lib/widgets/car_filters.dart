import 'package:flutter/material.dart';
import '../models/car_query.dart';
import '../models/manufacturer.dart';
import '../data/seed_data.dart';

class CarFilters extends StatelessWidget {
  final CarQuery query;
  final List<Manufacturer> manufacturers;
  final ValueChanged<CarQuery> onChanged;
  const CarFilters({
    super.key,
    required this.query,
    required this.manufacturers,
    required this.onChanged,
  });
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 12,
    runSpacing: 12,
    children: [
      SizedBox(
        width: 210,
        child: DropdownButtonFormField<int>(
          key: ValueKey('body-${query.bodyTypeId}'),
          initialValue: bodyTypes.containsKey(query.bodyTypeId)
              ? query.bodyTypeId
              : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Тип кузова'),
          items: [
            const DropdownMenuItem<int>(child: Text('Все типы')),
            ...bodyTypes.entries.map(
              (b) => DropdownMenuItem(value: b.key, child: Text(b.value)),
            ),
          ],
          onChanged: (v) => onChanged(query.copyWith(bodyTypeId: v)),
        ),
      ),
      SizedBox(
        width: 210,
        child: DropdownButtonFormField<int>(
          key: ValueKey(
            'maker-${query.manufacturerId}-${manufacturers.length}',
          ),
          initialValue: manufacturers.any((m) => m.id == query.manufacturerId)
              ? query.manufacturerId
              : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Производитель'),
          items: [
            const DropdownMenuItem<int>(child: Text('Все производители')),
            ...manufacturers.map(
              (m) => DropdownMenuItem(value: m.id, child: Text(m.name)),
            ),
          ],
          onChanged: (v) =>
              onChanged(query.copyWith(manufacturerId: v, modelId: null)),
        ),
      ),
      for (final from in [true, false])
        SizedBox(
          width: 140,
          child: TextFormField(
            key: ValueKey(
              '${from ? 'from' : 'to'}-${from ? query.yearFrom : query.yearTo}',
            ),
            initialValue: '${(from ? query.yearFrom : query.yearTo) ?? ''}',
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: from ? 'Год от' : 'Год до',
              helperText: 'Enter — применить',
            ),
            onFieldSubmitted: (text) {
              final year = int.tryParse(text.trim());
              if (text.trim().isEmpty || year != null) {
                onChanged(
                  from
                      ? query.copyWith(yearFrom: year)
                      : query.copyWith(yearTo: year),
                );
              }
            },
          ),
        ),
    ],
  );
}
