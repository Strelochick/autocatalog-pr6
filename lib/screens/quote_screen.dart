import '../widgets/car_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/car.dart';
import '../repositories/car_repository.dart';
import '../services/order_pricing.dart';
import '../state/quote_notifier.dart';
import '../widgets/app_sidebar.dart';
import '../widgets/forms/form_exit_guard.dart';
import '../widgets/forms/unload_guard.dart';
import '../widgets/sales_widgets.dart';
import '../services/quote_pdf_exporter.dart';

class QuoteScreen extends StatefulWidget {
  const QuoteScreen({super.key, this.initialCarId});
  final int? initialCarId;
  @override
  State<QuoteScreen> createState() => _QuoteScreenState();
}

class _QuoteScreenState extends State<QuoteScreen> {
  final _quote = QuoteNotifier();
  bool _pdfBusy = false, _initialLoading = false;
  String? _initialError;
  int _initialGeneration = 0;
  late final Future<bool> Function() _exit = _confirmExit;
  late final UnloadGuard _unload;
  @override
  void initState() {
    super.initState();
    FormExitGuard.active = _exit;
    _unload = UnloadGuard(() => _quote.dirty);
    if (widget.initialCarId != null) _loadInitialCar();
  }

  @override
  void didUpdateWidget(covariant QuoteScreen old) {
    super.didUpdateWidget(old);
    if (old.initialCarId != widget.initialCarId) _loadInitialCar();
  }

  Future<void> _loadInitialCar() async {
    final id = widget.initialCarId;
    final ticket = ++_initialGeneration;
    if (id == null || _quote.lines.any((line) => line.catalogCarId == id)) {
      setState(() {
        _initialLoading = false;
        _initialError = null;
      });
      return;
    }
    setState(() {
      _initialLoading = true;
      _initialError = null;
    });
    try {
      if (id <= 0 || id > 2147483647) {
        throw const FormatException('Некорректный идентификатор автомобиля.');
      }
      final car = await context.read<CarRepository>().findById(id);
      if (!mounted || ticket != _initialGeneration) return;
      if (car == null || car.isDeleted) {
        throw StateError('Автомобиль недоступен или удалён.');
      }
      _quote.add(car);
    } catch (e) {
      if (mounted && ticket == _initialGeneration) {
        setState(() => _initialError = '$e');
      }
    } finally {
      if (mounted && ticket == _initialGeneration) {
        setState(() => _initialLoading = false);
      }
    }
  }

  Future<bool> _confirmExit() async {
    if (_pdfBusy) return false;
    return !_quote.dirty ||
        await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Покинуть расчёт?'),
                content: const Text(
                  'Расчёт не сохранён. Скачайте PDF или скопируйте его перед выходом, если хотите оставить результат.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(c, false),
                    child: const Text('Остаться'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('Покинуть страницу'),
                  ),
                ],
              ),
            ) ==
            true;
  }

  @override
  void dispose() {
    if (FormExitGuard.active == _exit) FormExitGuard.active = null;
    _unload.dispose();
    _initialGeneration++;
    _quote.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final car = await showDialog<Car>(
      context: context,
      builder: (_) => CarPicker(
        repository: context.read<CarRepository>(),
        selected: _quote.lines.map((l) => l.catalogCarId).toSet(),
      ),
    );
    if (car == null || !mounted) return;
    try {
      _quote.add(car);
      setState(() => _initialError = null);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _quote.exportText()));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Расчёт скопирован. Заказ и оплата не создавались.'),
        ),
      );
    }
  }

  Future<void> _savePdf() async {
    if (_pdfBusy || _initialLoading || !_quote.canExport) return;
    final document = _quote.snapshot();
    setState(() => _pdfBusy = true);
    try {
      await context.read<QuotePdfExporter>().save(document);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('PDF передан браузеру для скачивания')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось подготовить PDF: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _pdfBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _quote,
    builder: (context, _) => AppSidebar(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SalesHeading(
            'Расчёт заказа',
            'Выберите автомобили, настройте скидки и узнайте остаток к оплате.',
            actions: [
              FilledButton.icon(
                onPressed:
                    !_pdfBusy && !_initialLoading && _quote.lines.length < 100
                    ? _pick
                    : null,
                icon: const Icon(Icons.add),
                label: const Text('Выбрать автомобиль'),
              ),
              OutlinedButton.icon(
                onPressed: !_pdfBusy && !_initialLoading && _quote.canExport
                    ? _copy
                    : null,
                icon: const Icon(Icons.copy_outlined),
                label: const Text('Скопировать расчёт'),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('download-quote-pdf'),
                onPressed: !_pdfBusy && !_initialLoading && _quote.canExport
                    ? _savePdf
                    : null,
                icon: _pdfBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.picture_as_pdf_outlined),
                label: Text(_pdfBusy ? 'Подготовка PDF…' : 'Скачать PDF'),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 20),
            child: Text(
              'Предварительный расчёт не создаёт заказ и не проводит оплату. '
              'Цена фиксируется при добавлении автомобиля; результат можно скопировать или скачать в PDF.',
            ),
          ),
          if (_initialLoading)
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: LinearProgressIndicator(),
            ),
          if (_initialError != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SalesNotice(
                'Не удалось добавить выбранный автомобиль',
                _initialError!,
                action: TextButton(
                  onPressed: _loadInitialCar,
                  child: const Text('Повторить'),
                ),
              ),
            ),
          LayoutBuilder(
            builder: (context, box) {
              final positions = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_quote.lines.isEmpty)
                    const SalesNotice(
                      'Добавьте первый автомобиль',
                      'Выбирайте конкретный экземпляр с VIN. Один автомобиль можно добавить только один раз.',
                      icon: Icons.directions_car_outlined,
                    ),
                  for (var i = 0; i < _quote.lines.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: _line(i),
                    ),
                ],
              );
              final summary = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_quote.totals case final totals?)
                    OrderSummary(totals, preview: true)
                  else
                    const SalesNotice(
                      'Проверьте поля позиций',
                      'Исправьте цену или скидку, чтобы получить корректный итог.',
                    ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: TextFormField(
                        key: const ValueKey('quote-payment'),
                        readOnly: _pdfBusy,
                        initialValue: _quote.paymentText,
                        decoration: InputDecoration(
                          labelText: 'Оплата в сценарии, ₽',
                          helperText: 'Только для расчёта остатка',
                          errorText: _quote.paymentError,
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        onChanged: _quote.payment,
                      ),
                    ),
                  ),
                ],
              );
              return box.maxWidth >= 940
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: positions),
                        const SizedBox(width: 20),
                        SizedBox(width: 310, child: summary),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        positions,
                        const SizedBox(height: 16),
                        summary,
                      ],
                    );
            },
          ),
        ],
      ),
    ),
  );
  Widget _line(int index) {
    final l = _quote.lines[index];
    return Card(
      key: ValueKey('quote-line-${l.catalogCarId}'),
      child: Padding(
        padding: const EdgeInsets.all(20),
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
                        l.label,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text('VIN: ${l.vin}'),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _pdfBusy ? null : () => _quote.remove(index),
                  tooltip: 'Убрать из расчёта',
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (_, box) => Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: box.maxWidth >= 500
                        ? (box.maxWidth - 16) / 2
                        : box.maxWidth,
                    child: TextFormField(
                      key: ValueKey('quote-price-${l.catalogCarId}'),
                      readOnly: _pdfBusy,
                      initialValue: l.priceText,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Цена на момент расчёта, ₽',
                        errorText: l.priceError,
                        errorMaxLines: 2,
                      ),
                      onChanged: (v) => _quote.edit(index, price: v),
                    ),
                  ),
                  SizedBox(
                    width: box.maxWidth >= 500
                        ? (box.maxWidth - 16) / 2
                        : box.maxWidth,
                    child: TextFormField(
                      key: ValueKey('quote-discount-${l.catalogCarId}'),
                      readOnly: _pdfBusy,
                      initialValue: l.discountText,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Скидка, %',
                        helperText: 'От 0 до 10%',
                        errorText: l.discountError,
                        errorMaxLines: 2,
                      ),
                      onChanged: (v) => _quote.edit(index, discount: v),
                    ),
                  ),
                ],
              ),
            ),
            if (l.priceError == null && l.discountError == null) ...[
              const Divider(height: 28),
              Text(
                'Стоимость со скидкой: ${MoneyInput.format(OrderPricing.line(PricingLine(l.price!, l.discount!)).totalMinor)}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
