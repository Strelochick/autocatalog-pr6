import 'dart:convert';
import 'dart:io';
import 'package:calc_web/data/seed_data.dart';
import 'package:calc_web/data/pr3_seed_data.dart';

void main() {
  final cars = [
    ...seedCars,
    ...additionalCars,
  ].map((c) => c.copyWith(color: 'Серебристый').toJson()).toList();
  final models = <Map<String, dynamic>>[];
  for (final car in cars) {
    final existing = models
        .where(
          (m) =>
              m['manufacturerId'] == car['manufacturerId'] &&
              m['name'] == car['model'],
        )
        .firstOrNull;
    final model =
        existing ??
        {
          'id': models.length + 1,
          'manufacturerId': car['manufacturerId'],
          'name': car['model'],
          'productionStartYear': car['year'],
          'productionEndYear': null,
          'description': '',
          'deletedAt': null,
          'categoryIds': car['fuelType'] == 'Электричество'
              ? [3, 7]
              : car['bodyTypeId'] == 5
              ? [1, 4]
              : [2, 3],
        };
    if (existing == null) models.add(model);
    car['modelId'] = model['id'];
  }
  final categories = [
    'Спортивные',
    'Семейные',
    'Городские',
    'Премиальные',
    'Коммерческие',
    'Внедорожные',
    'Электромобили',
    'Для путешествий',
  ];
  final seed = {
    'cars': cars,
    'manufacturers': seedManufacturers.map((m) => m.toJson()).toList(),
    'models': models,
    'categories': [
      for (final (i, name) in categories.indexed)
        {'id': i + 1, 'name': name, 'description': '', 'deletedAt': null},
    ],
    'customers': demoCustomers.map((c) => c.toJson()).toList(),
  };
  Directory('api').createSync(recursive: true);
  File(
    'api/seed.json',
  ).writeAsStringSync(const JsonEncoder.withIndent('  ').convert(seed));
}
