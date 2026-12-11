import '../data/seed_data.dart';
import '../repositories/catalog_repository.dart';
import 'validators.dart';

const fuels = ['Бензин', 'Дизель', 'Гибрид', 'Электричество'];
const transmissions = [
  'Автоматическая',
  'Механическая',
  'Роботизированная',
  'Вариатор',
  'Редуктор',
];
const licenseCategories = [
  'A',
  'A1',
  'B',
  'B1',
  'BE',
  'C',
  'C1',
  'CE',
  'D',
  'D1',
  'DE',
  'M',
];

Map<String, String> validateEntity(
  String kind,
  Record d,
  List<Record> Function(String) all,
) {
  final errors = <String, String>{};
  String s(String k) {
    final value = d[k]?.toString().trim() ?? '';
    return k == 'birthDate' ? value.split('T').first : value;
  }

  void check(String k, List<TextValidator> rules) {
    final e = Validators.combine(rules)(s(k));
    if (e != null) errors[k] = e;
  }

  void text(String k, {bool required = false, int min = 0, int max = 100}) =>
      check(k, [
        if (required) Validators.required,
        if (min > 0) Validators.minLength(min),
        Validators.maxLength(max),
      ]);
  void number(
    String k,
    num min,
    num max, {
    bool optional = false,
    bool integer = true,
  }) {
    if (optional && s(k).isEmpty) return;
    check(k, [
      Validators.required,
      if (integer) Validators.integer,
      Validators.numberRange(min, max),
    ]);
  }

  void unique(String k, {bool Function(Record)? where}) {
    if (all(kind).any(
      (r) =>
          r['id'] != d['id'] &&
          (where == null || where(r)) &&
          '${r[k]}'.trim().toLowerCase() == s(k).toLowerCase(),
    )) {
      errors[k] = 'Значение уже используется (включая удалённые записи)';
    }
  }

  Record? relation(String field, String target) {
    final id = int.tryParse(s(field));
    final matches = all(target).where((r) => r['id'] == id);
    final r = matches.firstOrNull;
    if (r == null || r['deletedAt'] != null) {
      errors[field] = 'Выберите существующую активную запись';
    }
    return r;
  }

  final year = DateTime.now().year;
  text('description', max: 4000);
  switch (kind) {
    case 'cars':
      relation('manufacturerId', 'manufacturers');
      final model = relation('modelId', 'models');
      if (model != null &&
          '${model['manufacturerId']}' != s('manufacturerId')) {
        errors['modelId'] = 'Модель не соответствует производителю';
      }
      check('vin', [Validators.required, Validators.vin]);
      unique('vin');
      number('year', 1886, year + 1);
      if (!bodyTypes.containsKey(int.tryParse(s('bodyTypeId')))) {
        errors['bodyTypeId'] = 'Выберите тип кузова';
      }
      text('engine', required: true, max: 100);
      number(
        'engineVolume',
        s('fuelType') == 'Электричество' ? 0 : 0.1,
        20,
        integer: false,
        optional: s('fuelType') == 'Электричество',
      );
      number('horsepower', 1, 3000);
      number('mileage', 0, 2000000);
      text('color', required: true, max: 60);
      if (!fuels.contains(s('fuelType'))) {
        errors['fuelType'] = 'Выберите тип топлива';
      }
      if (!transmissions.contains(s('transmission'))) {
        errors['transmission'] = 'Выберите коробку передач';
      }
      check('price', [
        Validators.positiveNumber,
        Validators.numberRange(0.01, 10000000000),
      ]);
      check('imageUrl', [
        Validators.maxLength(2000),
        if (!s('imageUrl').startsWith('assets/cars/')) Validators.url,
      ]);
    case 'manufacturers':
      text('name', required: true, min: 2);
      unique('name');
      text('country', required: true, min: 2);
      number('foundationYear', 1600, year);
      check('website', [Validators.maxLength(2000), Validators.url]);
      text('logo', max: 2000);
    case 'models':
      relation('manufacturerId', 'manufacturers');
      text('name', required: true, min: 1);
      unique(
        'name',
        where: (r) => '${r['manufacturerId']}' == s('manufacturerId'),
      );
      number('productionStartYear', 1886, year + 1);
      number(
        'productionEndYear',
        int.tryParse(s('productionStartYear')) ?? 1886,
        year + 1,
        optional: true,
      );
      final ids = d['categoryIds'];
      if (ids is! List || ids.isEmpty) {
        errors['categoryIds'] = 'Выберите хотя бы одну категорию';
      } else if (ids.any(
        (id) => !all(
          'categories',
        ).any((c) => c['id'] == id && c['deletedAt'] == null),
      )) {
        errors['categoryIds'] = 'Категория отсутствует или удалена';
      }
      if (all('cars').any(
        (c) =>
            c['modelId'] == d['id'] &&
            '${c['manufacturerId']}' != s('manufacturerId'),
      )) {
        errors['manufacturerId'] =
            'Нельзя менять производителя модели со связанными автомобилями';
      }
    case 'categories':
      text('name', required: true, min: 2);
      unique('name');
    case 'customers':
      text('firstName', required: true, min: 2, max: 60);
      text('lastName', required: true, min: 2, max: 60);
      text('patronymic', max: 60);
      text('address', max: 300);
      check('email', [
        Validators.required,
        Validators.maxLength(254),
        Validators.email,
      ]);
      unique('email');
      check('phone', [Validators.required, Validators.phone]);
      if (s('phone').replaceAll(RegExp(r'\D'), '').length > 15) {
        errors['phone'] = 'Телефон: не более 15 цифр';
      }
      check('birthDate', [
        Validators.required,
        Validators.dateRange(DateTime(1900), DateTime.now()),
      ]);
      final birth = Validators.parseDate(s('birthDate'));
      if (birth != null && Validators.age(birth) < 18) {
        errors['birthDate'] = 'Возраст клиента должен быть не менее 18 лет';
      }
      final license = d['driverLicense'];
      if (license is Map) {
        String ls(String k) =>
            license[k]?.toString().split('T').first.trim() ?? '';
        void lc(String k, List<TextValidator> rules) {
          final e = Validators.combine(rules)(ls(k));
          if (e != null) errors['license.$k'] = e;
        }

        lc('number', [
          Validators.required,
          Validators.minLength(6),
          Validators.maxLength(30),
        ]);
        if (all('customers').any(
          (c) =>
              c['id'] != d['id'] &&
              c['driverLicense'] is Map &&
              '${(c['driverLicense'] as Map)['number']}'.trim().toLowerCase() ==
                  ls('number').toLowerCase(),
        )) {
          errors['license.number'] = 'Номер удостоверения уже используется';
        }
        lc('issueDate', [
          Validators.required,
          Validators.dateRange(birth ?? DateTime(1900), DateTime.now()),
        ]);
        lc('expiryDate', [Validators.required, Validators.date]);
        final issue = Validators.parseDate(ls('issueDate')),
            expiry = Validators.parseDate(ls('expiryDate'));
        if (issue != null && expiry != null && !expiry.isAfter(issue)) {
          errors['license.expiryDate'] = 'Окончание должно быть позднее выдачи';
        }
        if (license['categories'] is! List ||
            (license['categories'] as List).isEmpty ||
            (license['categories'] as List).any(
              (c) => !licenseCategories.contains(c),
            )) {
          errors['license.categories'] = 'Выберите водительские категории';
        }
        if (d['id'] != null &&
            license['customerId'] != null &&
            license['customerId'] != d['id']) {
          errors['license.number'] =
              'Удостоверение принадлежит другому клиенту';
        }
      }
  }
  return errors;
}
