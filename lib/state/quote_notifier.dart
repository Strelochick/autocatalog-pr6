import 'package:flutter/foundation.dart';
import '../models/car.dart';
import '../models/quote_document.dart';
import '../services/order_pricing.dart';

class QuoteLine {
  QuoteLine(Car car)
    : catalogCarId = car.id,
      label = '${car.brand} ${car.model}',
      vin = car.vin,
      snapshotMinor =
          MoneyInput.tryParse(car.price.toString()) ??
          (throw const FormatException('Недопустимая цена автомобиля.')) {
    priceText = MoneyInput.editable(snapshotMinor);
  }

  /// Legacy identifier only for the unsaved quote; never a PocketBase ID.
  final int catalogCarId, snapshotMinor;
  final String label, vin;
  late String priceText;
  String discountText = '0';
  int? get price => MoneyInput.tryParse(priceText);
  int? get discount => MoneyInput.discount(discountText);
  String? get priceError => price == null || price == 0
      ? 'Положительная сумма, максимум 2 знака после запятой'
      : null;
  String? get discountError => discount == null
      ? 'Скидка от 0 до 10%, максимум 2 знака после запятой'
      : null;
}

class QuoteNotifier extends ChangeNotifier {
  final List<QuoteLine> _lines = [];
  List<QuoteLine> get lines => List.unmodifiable(_lines);
  String paymentText = '0';
  bool get dirty => _lines.isNotEmpty || paymentText != '0';
  bool get validLines =>
      _lines.every((l) => l.priceError == null && l.discountError == null);
  OrderTotals? get totals {
    if (!validLines) return null;
    final payment = MoneyInput.tryParse(paymentText);
    return OrderPricing.calculate(
      _lines.map((l) => PricingLine(l.price!, l.discount!)),
      payment != null && payment > 0 ? [PricingPayment(payment)] : [],
    );
  }

  String? get paymentError {
    if (MoneyInput.tryParse(paymentText) == null) {
      return 'Сумма с точностью до копейки';
    }
    if ((totals?.overpaidMinor ?? 0) > 0) {
      return 'Оплата превышает стоимость расчёта';
    }
    return null;
  }

  bool get canExport => _lines.isNotEmpty && validLines && paymentError == null;
  void add(Car car) {
    if (car.isDeleted) throw ArgumentError('Удалённый автомобиль недоступен.');
    if (_lines.length >= 100) throw ArgumentError('Не более 100 автомобилей.');
    if (_lines.any((l) => l.catalogCarId == car.id)) {
      throw ArgumentError('Этот автомобиль уже добавлен в расчёт.');
    }
    _lines.add(QuoteLine(car));
    notifyListeners();
  }

  void edit(int index, {String? price, String? discount}) {
    if (price != null) _lines[index].priceText = price;
    if (discount != null) _lines[index].discountText = discount;
    notifyListeners();
  }

  void payment(String text) {
    paymentText = text;
    notifyListeners();
  }

  void remove(int index) {
    _lines.removeAt(index);
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    paymentText = '0';
    notifyListeners();
  }

  QuoteDocument snapshot({DateTime? at}) {
    if (!canExport) throw StateError('Проверьте поля расчёта.');
    return QuoteDocument(
      lines: [
        for (final line in _lines)
          QuoteDocumentLine(
            label: line.label,
            vin: line.vin,
            priceMinor: line.price!,
            discountBasisPoints: line.discount!,
          ),
      ],
      paymentMinor: MoneyInput.tryParse(paymentText)!,
      createdAt: at ?? DateTime.now(),
    );
  }

  String exportText() {
    if (!canExport) throw StateError('Проверьте поля расчёта.');
    final t = totals!;
    return [
      'AutoCatalog — предварительный расчёт',
      'Не является сохранённым заказом или подтверждением оплаты.',
      for (final l in _lines) ...[
        '${l.label} · VIN ${l.vin}',
        'Цена: ${MoneyInput.format(l.price!)}; скидка: ${MoneyInput.editable(l.discount!)}%',
        'После скидки: ${MoneyInput.format(OrderPricing.line(PricingLine(l.price!, l.discount!)).totalMinor)}',
      ],
      'До скидок: ${MoneyInput.format(t.originalMinor)}',
      'Скидка: ${MoneyInput.format(t.discountMinor)}',
      'Итого: ${MoneyInput.format(t.totalMinor)}',
      'Оплата в сценарии: ${MoneyInput.format(t.paidMinor)}',
      'Остаток: ${MoneyInput.format(t.balanceMinor)}',
    ].join('\n');
  }
}
