import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/car_query.dart';
import '../models/manufacturer_query.dart';
import '../state/catalog_store.dart';

class CatalogExtraFilters extends StatelessWidget {
  final CarQuery car;
  final ManufacturerQuery maker;
  final bool manufacturers;
  final ValueChanged<CarQuery> onCar;
  final ValueChanged<ManufacturerQuery> onMaker;
  const CatalogExtraFilters({
    super.key,
    required this.car,
    required this.maker,
    required this.manufacturers,
    required this.onCar,
    required this.onMaker,
  });
  Widget _dropdown<T>(
    String label,
    T? value,
    Map<T, String> options,
    ValueChanged<T?> changed,
  ) => SizedBox(
    width: 210,
    child: DropdownButtonFormField<T>(
      key: ValueKey('$label:$value:${options.keys.join(',')}'),
      initialValue: options.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(child: Text('Все')),
        ...options.entries.map(
          (e) => DropdownMenuItem(value: e.key, child: Text(e.value)),
        ),
      ],
      onChanged: changed,
    ),
  );
  Widget _number(String label, num? value, ValueChanged<String> submit) =>
      SizedBox(
        width: 180,
        child: TextFormField(
          key: ValueKey('$label:$value'),
          initialValue: '${value ?? ''}',
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: label,
            helperText: 'Enter — применить',
          ),
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (v) => (v ?? '').isEmpty || double.tryParse(v!) != null
              ? null
              : 'Введите число',
          onFieldSubmitted: (v) {
            if (v.isEmpty || double.tryParse(v) != null) submit(v);
          },
        ),
      );
  @override
  Widget build(BuildContext context) {
    final store = context.watch<CatalogStore>();
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: manufacturers
            ? [
                _dropdown(
                  'Страна',
                  maker.country.isEmpty ? null : maker.country,
                  {
                    for (final m in store.all('manufacturers'))
                      '${m['country']}': '${m['country']}',
                  },
                  (v) => onMaker(maker.copyWith(country: v ?? '')),
                ),
                _dropdown<bool>(
                  'Связанные модели',
                  maker.hasModels,
                  {true: 'Есть модели', false: 'Нет моделей'},
                  (v) => onMaker(maker.copyWith(hasModels: v)),
                ),
                _number(
                  'Основан от',
                  maker.yearFrom,
                  (v) => onMaker(maker.copyWith(yearFrom: int.tryParse(v))),
                ),
                _number(
                  'Основан до',
                  maker.yearTo,
                  (v) => onMaker(maker.copyWith(yearTo: int.tryParse(v))),
                ),
              ]
            : [
                _dropdown<int>('Модель', car.modelId, {
                  for (final m in store.models.where(
                    (m) =>
                        car.manufacturerId == null ||
                        m.manufacturerId == car.manufacturerId,
                  ))
                    m.id: m.name,
                }, (v) => onCar(car.copyWith(modelId: v))),
                _number(
                  'Цена от, ₽',
                  car.priceFrom,
                  (v) => onCar(car.copyWith(priceFrom: double.tryParse(v))),
                ),
                _number(
                  'Цена до, ₽',
                  car.priceTo,
                  (v) => onCar(car.copyWith(priceTo: double.tryParse(v))),
                ),
              ],
      ),
    );
  }
}
