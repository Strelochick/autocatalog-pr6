import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/car.dart';
import '../repositories/car_repository.dart';
import '../services/car_loan_calculator.dart';
import '../services/order_pricing.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/car_picker.dart';
import '../widgets/forms/form_section.dart';
import '../widgets/sales_widgets.dart';

class CarLoanScreen extends StatefulWidget {
  const CarLoanScreen({super.key, this.initialCarId});
  final int? initialCarId;
  @override
  State<CarLoanScreen> createState() => _CarLoanScreenState();
}

class _CarLoanScreenState extends State<CarLoanScreen> {
  final _form = GlobalKey<FormState>();
  final _price = TextEditingController();
  final _down = TextEditingController(text: '0');
  final _rate = TextEditingController(text: '18');
  final _months = TextEditingController(text: '60');
  Car? _car;
  CarLoan? _result;
  bool _loading = false;
  String? _error;
  int _generation = 0, _schedulePage = 0;
  @override
  void initState() {
    super.initState();
    if (widget.initialCarId != null) _load();
  }

  @override
  void didUpdateWidget(covariant CarLoanScreen old) {
    super.didUpdateWidget(old);
    if (old.initialCarId != widget.initialCarId) _load();
  }

  Future<void> _load() async {
    final ticket = ++_generation, id = widget.initialCarId;
    if (id == null) return;
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      if (id <= 0 || id > 2147483647) {
        throw const FormatException('Некорректная ссылка на автомобиль.');
      }
      final car = await context.read<CarRepository>().findById(id);
      if (!mounted || ticket != _generation) return;
      if (car == null || car.isDeleted) {
        throw StateError('Автомобиль недоступен или удалён.');
      }
      _useCar(car);
    } catch (e) {
      if (mounted && ticket == _generation) setState(() => _error = '$e');
    } finally {
      if (mounted && ticket == _generation) setState(() => _loading = false);
    }
  }

  void _useCar(Car car) {
    setState(() {
      _car = car;
      final price = (car.price * 100).round();
      _price.text = MoneyInput.editable(price);
      _down.text = MoneyInput.editable((price / 5).round());
      _result = null;
      _error = null;
    });
  }

  Future<void> _pick() async {
    final car = await showDialog<Car>(
      context: context,
      builder: (_) => CarPicker(
        title: 'Выберите автомобиль для расчёта кредита',
        repository: context.read<CarRepository>(),
        selected: const {},
      ),
    );
    if (car != null && mounted) _useCar(car);
  }

  void _calculate() {
    if (!_form.currentState!.validate()) {
      setState(() => _result = null);
      return;
    }
    final loan = CarLoan.calculate(
      priceMinor: MoneyInput.tryParse(_price.text)!,
      downPaymentMinor: MoneyInput.tryParse(_down.text)!,
      annualRateBasisPoints: MoneyInput.tryParse(_rate.text)!,
      termMonths: int.parse(_months.text.trim()),
    );
    setState(() {
      _result = loan;
      _schedulePage = 0;
    });
    FocusManager.instance.primaryFocus?.unfocus();
  }

  Widget _field(
    String key,
    String label,
    TextEditingController controller,
    String? Function(String?) validator, {
    String? hint,
  }) => TextFormField(
    key: ValueKey('loan-$key'),
    controller: controller,
    decoration: InputDecoration(
      labelText: label,
      helperText: hint,
      helperMaxLines: 3,
      counterText: '',
      errorMaxLines: 3,
    ),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    maxLength: 15,
    autovalidateMode: AutovalidateMode.onUserInteraction,
    validator: validator,
    onChanged: (_) {
      if (_result != null) setState(() => _result = null);
    },
  );
  @override
  void dispose() {
    _generation++;
    for (final c in [_price, _down, _rate, _months]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppSidebar(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SalesHeading(
          'Калькулятор автокредита',
          'Сравните ежемесячный платёж и общую переплату при разных условиях.',
          actions: [
            OutlinedButton.icon(
              onPressed: _loading ? null : _pick,
              icon: const Icon(Icons.directions_car_outlined),
              label: Text(
                _car == null ? 'Выбрать автомобиль' : 'Изменить автомобиль',
              ),
            ),
          ],
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error != null)
          SalesNotice(
            'Не удалось загрузить автомобиль',
            _error!,
            action: TextButton(
              onPressed: _load,
              child: const Text('Повторить'),
            ),
          ),
        if (_car != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Text('${_car!.brand} ${_car!.model} · VIN: ${_car!.vin}'),
          ),
        Form(
          key: _form,
          child: FormSection(
            title: 'Условия расчёта',
            fields: [
              _field('price', 'Стоимость автомобиля, ₽', _price, (v) {
                final amount = MoneyInput.tryParse(v ?? '');
                return amount == null ||
                        amount < 10000 ||
                        amount > CarLoan.maxPriceMinor
                    ? 'Укажите стоимость от 100 до 100 000 000 ₽'
                    : null;
              }),
              _field('down', 'Первоначальный взнос, ₽', _down, (v) {
                final amount = MoneyInput.tryParse(v ?? ''),
                    price = MoneyInput.tryParse(_price.text);
                return amount == null || price == null || amount > price
                    ? 'Взнос должен быть от 0 до стоимости автомобиля'
                    : null;
              }),
              _field(
                'rate',
                'Годовая ставка, %',
                _rate,
                (v) {
                  final rate = MoneyInput.tryParse(v ?? '');
                  return rate == null || rate > 10000
                      ? 'Укажите ставку от 0 до 100%'
                      : null;
                },
                hint: '18% — пример. Введите ставку из условий банка.',
              ),
              _field('months', 'Срок кредита, месяцев', _months, (v) {
                final text = (v ?? '').trim(),
                    n = int.tryParse((v ?? '').trim());
                return !RegExp(r'^\d{1,3}$').hasMatch(text) ||
                        n == null ||
                        n < 1 ||
                        n > 120
                    ? 'Целое число от 1 до 120 месяцев'
                    : null;
              }),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            key: const ValueKey('loan-calculate'),
            onPressed: _loading ? null : _calculate,
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('Рассчитать кредит'),
          ),
        ),
        const SizedBox(height: 20),
        if (_result case final loan?) _results(loan),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 18),
          child: Text(
            'Предварительный расчёт при фиксированной ставке и ежемесячных аннуитетных платежах. '
            'Страховки, комиссии и дополнительные услуги не включены. '
            'Точные условия определяет банк; заявка на кредит не отправляется.',
          ),
        ),
      ],
    ),
  );
  Widget _results(CarLoan loan) {
    Widget row(String label, int value, {bool main = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: 20,
        runSpacing: 4,
        children: [
          Text(label),
          Text(
            MoneyInput.format(value),
            style: main ? Theme.of(context).textTheme.titleLarge : null,
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  loan.principalMinor == 0
                      ? 'Кредит не требуется'
                      : 'Результат расчёта',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                row('Сумма кредита', loan.principalMinor),
                row('Ежемесячный платёж', loan.regularPaymentMinor, main: true),
                if (loan.payments.isNotEmpty)
                  row('Последний платёж', loan.payments.last.paymentMinor),
                const Divider(),
                row('Переплата по процентам', loan.totalInterestMinor),
                row('Всего выплат банку', loan.totalPaymentsMinor),
                row(
                  'Общие расходы с первым взносом',
                  loan.totalCostMinor,
                  main: true,
                ),
              ],
            ),
          ),
        ),
        if (loan.payments.isNotEmpty)
          ExpansionTile(
            title: const Text('График платежей'),
            subtitle: Text(
              'Платежей: ${loan.payments.length} · суммы округлены до копеек',
            ),
            children: [
              for (final p in loan.payments.skip(_schedulePage * 12).take(12))
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 16,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Месяц ${p.month} — ${MoneyInput.format(p.paymentMinor)}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Основной долг: ${MoneyInput.format(p.principalMinor)}',
                      ),
                      Text('Проценты: ${MoneyInput.format(p.interestMinor)}'),
                      Text('Остаток: ${MoneyInput.format(p.balanceMinor)}'),
                    ],
                  ),
                ),
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Предыдущие платежи',
                    onPressed: _schedulePage > 0
                        ? () => setState(() => _schedulePage--)
                        : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Text(
                    'Страница ${_schedulePage + 1} из ${(loan.payments.length / 12).ceil()}',
                  ),
                  IconButton(
                    tooltip: 'Следующие платежи',
                    onPressed: (_schedulePage + 1) * 12 < loan.payments.length
                        ? () => setState(() => _schedulePage++)
                        : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  }
}
