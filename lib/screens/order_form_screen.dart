import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_exceptions.dart';
import '../models/sales_order.dart';
import '../repositories/sales_repository.dart';
import '../services/order_pricing.dart';
import '../utils/validators.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/forms/form_section.dart';
import '../widgets/forms/sales_form.dart';
import '../widgets/forms/sales_choice_field.dart';
import '../state/auth_notifier.dart';
import 'dart:math';
import '../widgets/sales_widgets.dart';

enum OrderEditorKind { order, item, payment }

class OrderFormScreen extends StatefulWidget {
  const OrderFormScreen({
    super.key,
    this.orderId,
    this.recordId,
    this.kind = OrderEditorKind.order,
  });
  final String? orderId, recordId;
  final OrderEditorKind kind;
  @override
  State<OrderFormScreen> createState() => _OrderFormScreenState();
}

class _OrderFormScreenState extends State<OrderFormScreen> {
  late final SalesRepository _repo = context.read<SalesRepository>();
  late Future<void> _loading;
  SalesOptions _options = const SalesOptions();
  OrderBundle? _bundle;
  final Map<String, String> _data = {};
  Map<String, String> _errors = {};
  final List<_DraftCar> _draftCars = [];
  bool get _newOrder =>
      widget.kind == OrderEditorKind.order && widget.orderId == null;
  String get _back =>
      widget.orderId == null ? '/orders' : '/orders/${widget.orderId}';
  @override
  void initState() {
    super.initState();
    _loading = _load();
  }

  Future<void> _load() async {
    _data['date'] = DateTime.now().toIso8601String().split('T').first;
    _data['discount'] = '0';
    _data['method'] = PaymentMethod.bankTransfer.name;
    _data['status'] = PaymentStatus.pending.name;
    if (_newOrder) {
      _data['number'] ??=
          'AC-${DateTime.now().toIso8601String().split('T').first.replaceAll('-', '')}-${100000 + Random.secure().nextInt(900000)}';
    }
    if (!_repo.isConnected) return;
    _options = await _repo.loadOptions();
    if (!mounted) return;
    if (_newOrder) {
      final user = context.read<AuthNotifier?>()?.user;
      final ownId = user?.recordId.isNotEmpty == true
          ? user!.recordId
          : user?.id.toString();
      if (_options.managers.any((c) => c.id == ownId)) {
        _data['manager'] ??= ownId!;
      } else if (_options.managers.length == 1) {
        _data['manager'] ??= _options.managers.single.id;
      }
    }
    if (widget.orderId == null) return;
    _bundle = await _repo.loadOrder(widget.orderId!, mine: false);
    final bundle = _bundle;
    if (bundle == null) throw const NotFoundException('Заказ не найден.');
    if (bundle.order.isDeleted) {
      throw const ConflictException('Сначала восстановите заказ.');
    }
    if (widget.kind != OrderEditorKind.payment && !bundle.order.canEdit) {
      throw const ConflictException(
        'Изменять состав можно только у черновика.',
      );
    }
    if (widget.kind == OrderEditorKind.payment &&
        bundle.order.status != OrderStatus.agreed) {
      throw const ConflictException(
        'Оплаты учитываются у согласованного заказа.',
      );
    }
    if (widget.kind == OrderEditorKind.order) {
      final o = bundle.order;
      _data.addAll({
        'number': o.number,
        'customer': o.customerId,
        'manager': o.managerId,
        'date': o.date.toIso8601String().split('T').first,
        'comment': o.comment,
      });
    } else if (widget.recordId != null && widget.kind == OrderEditorKind.item) {
      final item = bundle.items
          .where((i) => i.id == widget.recordId)
          .firstOrNull;
      if (item == null || item.deletedAt != null) {
        throw const NotFoundException();
      }
      _data.addAll({
        'car': item.carId,
        'price': MoneyInput.editable(item.priceMinor),
        'discount': MoneyInput.editable(item.discountBasisPoints),
      });
    } else if (widget.recordId != null &&
        widget.kind == OrderEditorKind.payment) {
      final payment = bundle.payments
          .where((p) => p.id == widget.recordId)
          .firstOrNull;
      if (payment == null || payment.deletedAt != null) {
        throw const NotFoundException();
      }
      _data.addAll({
        'amount': MoneyInput.editable(payment.amountMinor),
        'date': payment.date.toIso8601String().split('T').first,
        'comment': payment.comment,
        'method': payment.method.name,
        'status': payment.status.name,
      });
    }
  }

  String? _fieldError(String key, String? local) => _errors[key] ?? local;
  Widget _text(
    String key,
    String label, {
    String? Function(String?)? validator,
    bool money = false,
    int max = 200,
    int lines = 1,
  }) => TextFormField(
    key: ValueKey('order-field-$key'),
    initialValue: _data[key] ?? '',
    decoration: InputDecoration(labelText: label, errorMaxLines: 3),
    maxLength: max,
    maxLines: lines,
    keyboardType: money
        ? const TextInputType.numberWithOptions(decimal: true)
        : TextInputType.text,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: (v) => _fieldError(key, validator?.call(v)),
    onChanged: (v) {
      _data[key] = v;
      if (_errors.remove(key) != null) setState(() {});
    },
  );
  Widget _select(
    String key,
    String label,
    List<SalesChoice> choices, {
    ValueChanged<String>? changed,
  }) {
    if (['customer', 'manager', 'car'].contains(key)) {
      return SalesChoiceField(
        key: ValueKey('order-choice-$key:${_data[key]}'),
        label: '$label *',
        choices: choices,
        value: _data[key],
        error: _errors[key],
        onChanged: (v) => setState(() {
          _data[key] = v;
          _errors.remove(key);
          changed?.call(v);
        }),
      );
    }
    return DropdownButtonFormField<String>(
      key: ValueKey(
        'order-select-$key:${_data[key]}:${choices.map((c) => c.id).join(',')}',
      ),
      initialValue: choices.any((o) => o.id == _data[key]) ? _data[key] : null,
      decoration: InputDecoration(labelText: '$label *', errorMaxLines: 3),
      isExpanded: true,
      items: choices
          .map(
            (c) => DropdownMenuItem(
              value: c.id,
              child: Text(c.label, overflow: TextOverflow.ellipsis),
            ),
          )
          .toList(),
      onChanged: (v) => setState(() {
        _data[key] = v ?? '';
        _errors.remove(key);
        if (v != null) changed?.call(v);
      }),
      validator: (v) => _fieldError(
        key,
        v == null || !choices.any((c) => c.id == v)
            ? 'Выберите существующую запись'
            : null,
      ),
    );
  }

  String? _dateError(String? v) {
    final date = Validators.parseDate(v);
    if (date == null) return 'Введите дату в формате ГГГГ-ММ-ДД';
    final now = DateTime.now();
    return date.isAfter(DateTime(now.year, now.month, now.day))
        ? 'Дата не может быть в будущем'
        : null;
  }

  String? _moneyError(String? v) =>
      MoneyInput.tryParse(v ?? '') == null || MoneyInput.tryParse(v ?? '') == 0
      ? 'Положительная сумма с точностью до копейки'
      : null;
  Future<String> _save() async {
    switch (widget.kind) {
      case OrderEditorKind.order:
        final value = SalesOrder(
          id: widget.orderId ?? '',
          number: _data['number']!.trim(),
          customerId: _data['customer']!,
          managerId: _data['manager']!,
          date: Validators.parseDate(_data['date'])!,
          status: _bundle?.order.status ?? OrderStatus.draft,
          comment: (_data['comment'] ?? '').trim(),
        );
        final saved = _newOrder
            ? await _repo.createOrderWithItems(
                value,
                _draftCars
                    .map(
                      (d) => OrderItem(
                        id: '',
                        orderId: '',
                        carId: d.car.id,
                        priceMinor: MoneyInput.tryParse(d.price)!,
                        discountBasisPoints: MoneyInput.discount(d.discount)!,
                      ),
                    )
                    .toList(),
              )
            : await _repo.saveOrder(value);
        return '/orders/${saved.id}';
      case OrderEditorKind.item:
        final duplicate = _bundle!.items.any(
          (i) =>
              i.deletedAt == null &&
              i.id != widget.recordId &&
              i.carId == _data['car'],
        );
        if (duplicate) {
          throw ValidationException({'car': 'Автомобиль уже есть в заказе.'});
        }
        await _repo.saveItem(
          OrderItem(
            id: widget.recordId ?? '',
            orderId: widget.orderId!,
            carId: _data['car']!,
            priceMinor: MoneyInput.tryParse(_data['price']!)!,
            discountBasisPoints: MoneyInput.discount(_data['discount']!)!,
          ),
        );
        return _back;
      case OrderEditorKind.payment:
        final amount = MoneyInput.tryParse(_data['amount']!)!;
        final bundle = _bundle!;
        // Editing a confirmed payment frees its previous amount before checking.
        final others = OrderBundle(
          order: bundle.order,
          items: bundle.items,
          payments: bundle.payments
              .where((p) => p.id != widget.recordId)
              .toList(),
        );
        if (_data['status'] == PaymentStatus.confirmed.name &&
            amount > OrderPricing.bundle(others).balanceMinor) {
          throw ValidationException({
            'amount': 'Сумма превышает остаток к оплате.',
          });
        }
        await _repo.savePayment(
          OrderPayment(
            id: widget.recordId ?? '',
            orderId: widget.orderId!,
            amountMinor: amount,
            date: Validators.parseDate(_data['date'])!,
            method: PaymentMethod.values.byName(_data['method']!),
            status: PaymentStatus.values.byName(_data['status']!),
            comment: (_data['comment'] ?? '').trim(),
          ),
        );
        return _back;
    }
  }

  Widget _newOrderCars() => FormField<int>(
    key: const ValueKey('order-draft-items'),
    initialValue: _draftCars.length,
    validator: (_) =>
        _errors['items'] ??
        _errors['car'] ??
        (_draftCars.isEmpty ? 'Добавьте хотя бы один автомобиль' : null),
    builder: (field) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '2. Автомобили в заказе',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Выбирайте конкретный экземпляр по VIN. Цена и скидка сохраняются в заказе.',
                ),
                const SizedBox(height: 16),
                for (final draft in _draftCars)
                  Padding(
                    key: ValueKey('order-draft-${draft.car.id}'),
                    padding: const EdgeInsets.only(bottom: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    draft.car.label,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  Text(draft.car.detail),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Убрать автомобиль из заказа',
                              onPressed: () => setState(() {
                                _draftCars.remove(draft);
                                field.didChange(_draftCars.length);
                              }),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        LayoutBuilder(
                          builder: (_, box) {
                            final width = box.maxWidth >= 560
                                ? (box.maxWidth - 16) / 2
                                : box.maxWidth;
                            return Wrap(
                              spacing: 16,
                              runSpacing: 12,
                              children: [
                                SizedBox(
                                  width: width,
                                  child: TextFormField(
                                    key: ValueKey(
                                      'order-draft-price-${draft.car.id}',
                                    ),
                                    initialValue: draft.price,
                                    decoration: const InputDecoration(
                                      labelText: 'Цена, ₽ *',
                                      errorMaxLines: 3,
                                    ),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    maxLength: 15,
                                    validator: _moneyError,
                                    onChanged: (v) => setState(() {
                                      draft.price = v;
                                      _errors.remove('price');
                                    }),
                                  ),
                                ),
                                SizedBox(
                                  width: width,
                                  child: TextFormField(
                                    key: ValueKey(
                                      'order-draft-discount-${draft.car.id}',
                                    ),
                                    initialValue: draft.discount,
                                    decoration: const InputDecoration(
                                      labelText: 'Скидка, % *',
                                      helperText: 'От 0 до 10%',
                                      errorMaxLines: 3,
                                    ),
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                          decimal: true,
                                        ),
                                    maxLength: 5,
                                    validator: (v) =>
                                        MoneyInput.discount(v ?? '') == null
                                        ? 'Допустимо от 0 до 10%'
                                        : null,
                                    onChanged: (v) => setState(() {
                                      draft.discount = v;
                                      _errors.remove('discount');
                                    }),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const Divider(),
                      ],
                    ),
                  ),
                if (_draftCars.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Пока нет автомобилей. Добавьте первый, чтобы рассчитать стоимость заказа.',
                    ),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const ValueKey('order-add-car'),
                    onPressed: _options.cars.isEmpty || _draftCars.length >= 100
                        ? null
                        : () async {
                            final car = await showSalesChoice(
                              context,
                              'Добавить автомобиль в заказ',
                              _options.cars,
                              disabled: _draftCars.map((d) => d.car.id).toSet(),
                            );
                            if (car == null ||
                                !mounted ||
                                _draftCars.any((d) => d.car.id == car.id)) {
                              return;
                            }
                            if (car.priceMinor == null ||
                                car.priceMinor! <= 0) {
                              return;
                            }
                            setState(() {
                              _draftCars.add(_DraftCar(car));
                              _errors.remove('items');
                              _errors.remove('car');
                              field.didChange(_draftCars.length);
                            });
                          },
                    icon: const Icon(Icons.add),
                    label: const Text('Добавить автомобиль'),
                  ),
                ),
                if (field.errorText != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      field.errorText!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        _draftSummary(),
      ],
    ),
  );

  Widget _draftSummary() {
    final valid = _draftCars.every(
      (d) =>
          MoneyInput.tryParse(d.price) != null &&
          MoneyInput.tryParse(d.price)! > 0 &&
          MoneyInput.discount(d.discount) != null,
    );
    final totals = valid
        ? OrderPricing.calculate(
            _draftCars.map(
              (d) => PricingLine(
                MoneyInput.tryParse(d.price)!,
                MoneyInput.discount(d.discount)!,
              ),
            ),
            [],
          )
        : null;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '3. Проверьте заказ',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text('Автомобилей: ${_draftCars.length}'),
            if (totals != null) ...[
              Text('До скидок: ${MoneyInput.format(totals.originalMinor)}'),
              Text('Скидка: ${MoneyInput.format(totals.discountMinor)}'),
              const Divider(),
              Text(
                'Итого: ${MoneyInput.format(totals.totalMinor)}',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ] else
              const Text('Исправьте цену и скидку, чтобы увидеть итог.'),
            const SizedBox(height: 12),
            const Text(
              'После сохранения откроется карточка заказа. '
              'Проверьте состав и согласуйте заказ, чтобы закрепить автомобили. '
              'Оплаты учитываются отдельным шагом после согласования.',
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: _loading,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const AppSidebar(
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (snapshot.hasError) {
        return AppSidebar(
          child: SalesNotice(
            'Не удалось открыть форму',
            '${snapshot.error}',
            action: TextButton(
              onPressed: () => setState(() {
                _loading = _load();
              }),
              child: const Text('Повторить'),
            ),
          ),
        );
      }
      final title = switch (widget.kind) {
        OrderEditorKind.order =>
          widget.orderId == null ? 'Новый заказ' : 'Редактирование заказа',
        OrderEditorKind.item =>
          widget.recordId == null
              ? 'Добавить автомобиль в заказ'
              : 'Изменить позицию',
        OrderEditorKind.payment =>
          widget.recordId == null
              ? 'Добавить запись об оплате'
              : 'Изменить оплату',
      };
      return SalesForm(
        title: title,
        subtitle: _newOrder
            ? 'Выберите клиента, добавьте автомобили и проверьте итог. Заказ сохранится черновиком.'
            : 'Поля со звёздочкой обязательны. Даты: ГГГГ-ММ-ДД.',
        backPath: _back,
        onFieldErrors: (errors) => setState(() => _errors = {...errors}),
        onSubmit: _repo.isConnected ? _save : null,
        child: Column(
          children: [
            if (widget.kind == OrderEditorKind.order) ...[
              FormSection(
                title: _newOrder
                    ? '1. Клиент и ответственный менеджер'
                    : 'Основные сведения',
                fields: [
                  _text(
                    'number',
                    'Номер заказа *',
                    max: 40,
                    validator: (v) =>
                        RegExp(
                          r'^[А-Яа-яA-Za-z0-9][А-Яа-яA-Za-z0-9 /-]{1,39}$',
                        ).hasMatch((v ?? '').trim())
                        ? null
                        : 'От 2 до 40 букв, цифр, пробелов, / или -',
                  ),
                  _text(
                    'date',
                    'Дата заказа *',
                    max: 10,
                    validator: _dateError,
                  ),
                  _select('customer', 'Клиент', _options.customers),
                  _select(
                    'manager',
                    'Ответственный менеджер',
                    _options.managers,
                  ),
                ],
              ),
              if (_newOrder) _newOrderCars(),
              if (!_newOrder)
                const SalesNotice(
                  'Новый заказ начинается с черновика',
                  'Добавьте автомобили в карточке заказа, затем согласуйте заказ. '
                      'Завершение доступно после полной оплаты.',
                ),
            ],
            if (widget.kind == OrderEditorKind.item)
              FormSection(
                title: 'Конкретный автомобиль',
                fields: [
                  _select(
                    'car',
                    'Автомобиль и VIN',
                    _options.cars,
                    changed: (id) {
                      final price = _options.cars
                          .firstWhere((c) => c.id == id)
                          .priceMinor;
                      if (price != null) {
                        _data['price'] = MoneyInput.editable(price);
                      }
                    },
                  ),
                  // Key includes selected car to refresh the snapshot field only when
                  // the user deliberately selects another car, never on catalog refresh.
                  KeyedSubtree(
                    key: ValueKey('snapshot:${_data['car']}'),
                    child: _text(
                      'price',
                      'Зафиксированная цена, ₽ *',
                      money: true,
                      max: 15,
                      validator: _moneyError,
                    ),
                  ),
                  _text(
                    'discount',
                    'Скидка, % *',
                    max: 5,
                    money: true,
                    validator: (v) => MoneyInput.discount(v ?? '') == null
                        ? 'Допустимо от 0 до 10%'
                        : null,
                  ),
                ],
              ),
            if (widget.kind == OrderEditorKind.payment) ...[
              const Padding(
                padding: EdgeInsets.only(bottom: 16),
                child: Text(
                  'Учёт оплаты для учебного заказа. Деньги с карты не списываются.',
                ),
              ),
              FormSection(
                title: 'Сведения об оплате',
                fields: [
                  _text(
                    'amount',
                    'Сумма, ₽ *',
                    money: true,
                    max: 15,
                    validator: _moneyError,
                  ),
                  _text(
                    'date',
                    'Дата оплаты *',
                    max: 10,
                    validator: _dateError,
                  ),
                  _select(
                    'method',
                    'Способ',
                    PaymentMethod.values
                        .map((m) => SalesChoice(m.name, m.label))
                        .toList(),
                  ),
                  _select(
                    'status',
                    'Статус',
                    PaymentStatus.values
                        .map((s) => SalesChoice(s.name, s.label))
                        .toList(),
                  ),
                ],
              ),
            ],
            if (widget.kind != OrderEditorKind.item) ...[
              const SizedBox(height: 16),
              _text('comment', 'Комментарий', max: 1000, lines: 3),
            ],
          ],
        ),
      );
    },
  );
}

class _DraftCar {
  _DraftCar(this.car) : price = MoneyInput.editable(car.priceMinor!);
  final SalesChoice car;
  String price, discount = '0';
}
