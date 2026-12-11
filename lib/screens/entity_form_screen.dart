import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import '../data/seed_data.dart';
import '../repositories/catalog_repository.dart';
import '../state/catalog_store.dart';
import '../state/catalog_reference_notifier.dart';
import '../state/car_list_notifier.dart';
import '../state/manufacturer_list_notifier.dart';
import '../utils/entity_validation.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/forms/entity_form.dart';
import '../widgets/forms/form_section.dart';
import '../widgets/forms/multi_select_field.dart';

const entityTitles = {
  'cars': 'Автомобили',
  'manufacturers': 'Производители',
  'models': 'Модели',
  'categories': 'Категории',
  'customers': 'Клиенты',
};
const entityGenitives = {
  'cars': 'автомобиля',
  'manufacturers': 'производителя',
  'models': 'модели',
  'categories': 'категории',
  'customers': 'клиента',
};

class EntityFormScreen extends StatefulWidget {
  final String kind;
  final int? id;
  const EntityFormScreen({super.key, required this.kind, this.id});
  @override
  State<EntityFormScreen> createState() => _EntityFormScreenState();
}

class _EntityFormScreenState extends State<EntityFormScreen> {
  late final CatalogStore _store = context.read<CatalogStore>();
  late final Record _data;
  Map<String, String> _serverErrors = {};
  bool _missing = false, _licenseEnabled = false;
  @override
  void initState() {
    super.initState();
    final existing = widget.id == null
        ? null
        : _store.byId(widget.kind, widget.id!);
    _missing = widget.id != null && existing == null;
    _data = existing ?? <String, dynamic>{};
    if (widget.kind == 'cars' && existing == null) {
      _data.addAll({
        'year': DateTime.now().year,
        'mileage': 0,
        'fuelType': 'Бензин',
        'transmission': 'Автоматическая',
        'engine': 'Бензиновый',
      });
    }
    for (final k in ['birthDate']) {
      if (_data[k] != null) _data[k] = '${_data[k]}'.split('T').first;
    }
    _licenseEnabled = _data['driverLicense'] is Map;
    if (_licenseEnabled) {
      final l = _data['driverLicense'] as Map;
      for (final k in ['issueDate', 'expiryDate']) {
        if (l[k] != null) l[k] = '${l[k]}'.split('T').first;
      }
    }
  }

  String? _error(String k) =>
      _serverErrors[k] ?? _store.validate(widget.kind, _data)[k];
  dynamic _get(String k) {
    if (k.startsWith('license.')) {
      final license = _data['driverLicense'] as Map?;
      return license?[k.substring(8)];
    }
    return _data[k];
  }

  void _set(String k, dynamic value) {
    final hadServerError = _serverErrors.remove(k) != null;
    if (k.startsWith('license.')) {
      (_data['driverLicense'] as Map)[k.substring(8)] = value;
    } else {
      _data[k] = value;
    }
    if (hadServerError) setState(() {});
  }

  Widget _text(
    String k,
    String label, {
    bool required = false,
    bool numeric = false,
    int lines = 1,
  }) => TextFormField(
    key: ValueKey(k),
    initialValue: _get(k)?.toString() ?? '',
    decoration: InputDecoration(
      labelText: '$label${required ? ' *' : ''}',
      alignLabelWithHint: lines > 1,
    ),
    maxLines: lines,
    keyboardType: numeric
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    validator: (_) => _error(k),
    autovalidateMode: AutovalidateMode.onUserInteraction,
    onChanged: (v) => _set(k, v),
  );
  Widget _dropdown<T>(
    String k,
    String label,
    Map<T, String> options, {
    VoidCallback? changed,
  }) {
    final current = _get(k);
    return DropdownButtonFormField<T>(
      key: ValueKey('$k:$current:${options.keys.join(',')}'),
      initialValue: options.containsKey(current) ? current as T : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: '$label *'),
      items: options.entries
          .map(
            (e) => DropdownMenuItem(
              value: e.key,
              child: Text(e.value, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      validator: (_) => _error(k),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      onChanged: (v) => setState(() {
        _set(k, v);
        changed?.call();
      }),
    );
  }

  Widget _section(String title, List<Widget> fields) =>
      FormSection(title: title, fields: fields);
  List<Widget> _car() {
    final models = _store.models
        .where((m) => m.manufacturerId == _data['manufacturerId'])
        .toList();
    final model = models.where((m) => m.id == _data['modelId']).firstOrNull;
    return [
      _section('Основная информация', [
        _text('vin', 'VIN', required: true),
        _text('year', 'Год выпуска', required: true, numeric: true),
        _dropdown('bodyTypeId', 'Тип кузова', bodyTypes),
        _text('color', 'Цвет', required: true),
      ]),
      _section('Производитель и модель', [
        _dropdown('manufacturerId', 'Производитель', {
          for (final m in _store.manufacturers) m.id: m.name,
        }, changed: () => _data['modelId'] = null),
        _dropdown('modelId', 'Модель', {for (final m in models) m.id: m.name}),
        if (model != null)
          Text(
            'Категории: ${_store.categories.where((c) => model.categoryIds.contains(c.id)).map((c) => c.name).join(', ')}',
          )
        else
          const Text('Сначала выберите производителя, затем его модель.'),
      ]),
      _section('Технические характеристики', [
        _text('engine', 'Двигатель', required: true),
        _dropdown('fuelType', 'Топливо', {for (final v in fuels) v: v}),
        _text(
          'engineVolume',
          'Объём двигателя, л',
          required: _data['fuelType'] != 'Электричество',
          numeric: true,
        ),
        _text('horsepower', 'Мощность, л.с.', required: true, numeric: true),
        _dropdown('transmission', 'Коробка передач', {
          for (final v in transmissions) v: v,
        }),
      ]),
      _section('Стоимость и пробег', [
        _text('price', 'Цена, ₽', required: true, numeric: true),
        _text('mileage', 'Пробег, км', required: true, numeric: true),
      ]),
      _section('Изображение и описание', [
        _text('imageUrl', 'URL изображения или путь assets/cars/'),
        _text('description', 'Описание', lines: 4),
      ]),
    ];
  }

  List<Widget> _manufacturer() => [
    _section('Производитель', [
      _text('name', 'Название', required: true),
      _text('country', 'Страна', required: true),
      _text('foundationYear', 'Год основания', required: true, numeric: true),
      _text('website', 'Официальный сайт'),
      _text('logo', 'Логотип или сокращение'),
      _text('description', 'Описание', lines: 4),
    ]),
  ];
  List<Widget> _model() => [
    _section('Модель автомобиля', [
      _text('name', 'Название', required: true),
      _dropdown('manufacturerId', 'Производитель', {
        for (final m in _store.manufacturers) m.id: m.name,
      }),
      _text(
        'productionStartYear',
        'Начало производства',
        required: true,
        numeric: true,
      ),
      _text('productionEndYear', 'Окончание производства', numeric: true),
    ]),
    _section('Категории и описание', [
      MultiSelectField<int>(
        label: 'Категории *',
        value: List<int>.from(_data['categoryIds'] as List? ?? []),
        options: {for (final c in _store.categories) c.id: c.name},
        validator: (_) => _error('categoryIds'),
        onChanged: (v) => _set('categoryIds', v),
      ),
      _text('description', 'Описание', lines: 4),
    ]),
  ];
  List<Widget> _customer() => [
    _section('Персональные данные', [
      _text('lastName', 'Фамилия', required: true),
      _text('firstName', 'Имя', required: true),
      _text('patronymic', 'Отчество'),
      _text('birthDate', 'Дата рождения', required: true),
    ]),
    _section('Контактные данные', [
      _text('email', 'Email', required: true),
      _text('phone', 'Телефон', required: true),
      _text('address', 'Адрес'),
    ]),
    _section('Водительское удостоверение', [
      FormField<bool>(
        initialValue: _licenseEnabled,
        builder: (field) => SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Добавить удостоверение'),
          subtitle: const Text('Отключите, чтобы удалить вложенную запись'),
          value: _licenseEnabled,
          onChanged: (v) {
            field.didChange(v);
            setState(() {
              _licenseEnabled = v;
              _data['driverLicense'] = v
                  ? <String, dynamic>{'categories': <String>[]}
                  : null;
            });
          },
        ),
      ),
      if (_licenseEnabled) ...[
        _text('license.number', 'Номер удостоверения', required: true),
        _text('license.issueDate', 'Дата выдачи', required: true),
        _text('license.expiryDate', 'Дата окончания', required: true),
        MultiSelectField<String>(
          label: 'Водительские категории *',
          value: List<String>.from(_get('license.categories') as List? ?? []),
          options: {for (final c in licenseCategories) c: c},
          validator: (_) => _error('license.categories'),
          onChanged: (v) => _set('license.categories', v),
        ),
        const Text(
          'Просроченные удостоверения сохраняются со статусом «Истекло».',
        ),
      ],
    ]),
  ];
  Future<String> _save() async {
    final refs = context.read<CatalogReferenceNotifier>();
    final cars = context.read<CarListNotifier>();
    final makers = context.read<ManufacturerListNotifier>();
    final data = <String, dynamic>{..._data};
    for (final k in ['engineVolume', 'price']) {
      if (data[k] is String) data[k] = (data[k] as String).replaceAll(',', '.');
    }
    for (final k in ['productionEndYear']) {
      if ('${data[k] ?? ''}'.trim().isEmpty) data[k] = null;
    }
    if (data['vin'] is String) {
      data['vin'] = (data['vin'] as String).trim().toUpperCase();
    }
    for (final k in data.keys.toList()) {
      if (data[k] is String) data[k] = (data[k] as String).trim();
    }
    final saved = await _store.save(widget.kind, data);
    await Future.wait([refs.load(), cars.load(), makers.load()]);
    return '/${widget.kind}/${saved['id']}';
  }

  @override
  Widget build(BuildContext context) {
    context.watch<CatalogStore>();
    if (_missing) {
      return AppSidebar(
        child: Column(
          children: [
            const Text('Запись не найдена'),
            TextButton(
              onPressed: () => context.go('/${widget.kind}'),
              child: const Text('В каталог'),
            ),
          ],
        ),
      );
    }
    final fields = switch (widget.kind) {
      'cars' => _car(),
      'manufacturers' => _manufacturer(),
      'models' => _model(),
      'customers' => _customer(),
      _ => [
        _section('Категория', [
          _text('name', 'Название', required: true),
          _text('description', 'Описание', lines: 4),
        ]),
      ],
    };
    return EntityForm(
      title:
          '${widget.id == null ? 'Добавление' : 'Редактирование'} ${entityGenitives[widget.kind]}',
      listPath: '/${widget.kind}',
      editing: widget.id != null,
      onSubmit: _save,
      onFieldErrors: (e) => _serverErrors = {...e},
      child: Column(children: fields),
    );
  }
}
