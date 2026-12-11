import '../models/sales_order.dart';

/// Bounds keep intermediate multiplication exact in JavaScript (under 2^53).
abstract final class MoneyInput {
  static const maxMinor = 999999999999;
  static int? tryParse(String text) {
    final value = text.trim().replaceAll(RegExp(r'[\s\u00a0\u202f]'), '');
    if (!RegExp(r'^\d{1,10}([.,]\d{1,2})?$').hasMatch(value)) return null;
    final parts = value.replaceAll(',', '.').split('.');
    final minor =
        int.parse(parts[0]) * 100 +
        (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
    return minor <= maxMinor ? minor : null;
  }

  static String editable(int minor) =>
      '${minor ~/ 100}.${(minor % 100).toString().padLeft(2, '0')}';
  static String format(int minor) {
    final sign = minor < 0 ? '−' : '';
    final digits = (minor.abs() ~/ 100).toString();
    final grouped = digits.replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]} ',
    );
    return '$sign$grouped,${(minor.abs() % 100).toString().padLeft(2, '0')} ₽';
  }

  static int? discount(String value) {
    final n = tryParse(value);
    return n != null && n <= 1000 ? n : null;
  }
}

class PricingLine {
  const PricingLine(
    this.priceMinor,
    this.discountBasisPoints, {
    this.deleted = false,
  });
  final int priceMinor, discountBasisPoints;
  final bool deleted;
}

class PricingPayment {
  const PricingPayment(
    this.amountMinor, {
    this.confirmed = true,
    this.deleted = false,
  });
  final int amountMinor;
  final bool confirmed, deleted;
}

class LinePrice {
  const LinePrice(this.originalMinor, this.discountMinor);
  final int originalMinor, discountMinor;
  int get totalMinor => originalMinor - discountMinor;
}

class OrderTotals {
  const OrderTotals({
    required this.originalMinor,
    required this.discountMinor,
    required this.paidMinor,
    required this.activeItems,
  });
  final int originalMinor, discountMinor, paidMinor, activeItems;
  int get totalMinor => originalMinor - discountMinor;
  int get balanceMinor => (totalMinor - paidMinor).clamp(0, totalMinor);
  int get overpaidMinor => (paidMinor - totalMinor).clamp(0, paidMinor);
}

abstract final class OrderPricing {
  static LinePrice line(PricingLine line) {
    if (line.priceMinor <= 0 || line.priceMinor > MoneyInput.maxMinor) {
      throw ArgumentError(
        'Цена должна быть положительной, в допустимом диапазоне.',
      );
    }
    if (line.discountBasisPoints < 0 || line.discountBasisPoints > 1000) {
      throw ArgumentError('Скидка от 0 до 10 процентов.');
    }
    // Round half up to a kopek separately for each position.
    return LinePrice(
      line.priceMinor,
      (line.priceMinor * line.discountBasisPoints + 5000) ~/ 10000,
    );
  }

  static OrderTotals calculate(
    Iterable<PricingLine> lines, [
    Iterable<PricingPayment> payments = const [],
  ]) {
    var original = 0, discount = 0, paid = 0, count = 0;
    for (final item in lines.where((i) => !i.deleted)) {
      if (++count > 100) throw ArgumentError('Не более 100 позиций в заказе.');
      final price = line(item);
      original += price.originalMinor;
      discount += price.discountMinor;
    }
    var paymentCount = 0;
    for (final p in payments.where((p) => !p.deleted && p.confirmed)) {
      if (++paymentCount > 1000 ||
          p.amountMinor <= 0 ||
          p.amountMinor > MoneyInput.maxMinor) {
        throw ArgumentError('Недопустимая сумма или количество оплат.');
      }
      paid += p.amountMinor;
    }
    return OrderTotals(
      originalMinor: original,
      discountMinor: discount,
      paidMinor: paid,
      activeItems: count,
    );
  }

  static OrderTotals bundle(OrderBundle bundle) => calculate(
    bundle.items.map(
      (i) => PricingLine(
        i.priceMinor,
        i.discountBasisPoints,
        deleted: i.deletedAt != null,
      ),
    ),
    bundle.payments.map(
      (p) => PricingPayment(
        p.amountMinor,
        confirmed: p.status == PaymentStatus.confirmed,
        deleted: p.deletedAt != null,
      ),
    ),
  );
  static String? transitionError(
    OrderStatus current,
    OrderStatus next,
    OrderTotals totals,
  ) {
    if (!current.next.contains(next)) return 'Этот переход статуса недоступен.';
    if (next == OrderStatus.agreed && totals.activeItems == 0) {
      return 'Добавьте хотя бы один автомобиль перед согласованием.';
    }
    if (next == OrderStatus.completed &&
        (totals.activeItems == 0 ||
            totals.balanceMinor > 0 ||
            totals.overpaidMinor > 0)) {
      return 'Завершение доступно после полной оплаты без переплаты.';
    }
    return null;
  }
}
