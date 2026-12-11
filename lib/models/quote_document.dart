import '../services/order_pricing.dart';

class QuoteDocumentLine {
  const QuoteDocumentLine({
    required this.label,
    required this.vin,
    required this.priceMinor,
    required this.discountBasisPoints,
  });
  final String label, vin;
  final int priceMinor, discountBasisPoints;
  LinePrice get price =>
      OrderPricing.line(PricingLine(priceMinor, discountBasisPoints));
}

/// Immutable snapshot taken at export time, independent of subsequent edits.
class QuoteDocument {
  factory QuoteDocument({
    required List<QuoteDocumentLine> lines,
    required int paymentMinor,
    required DateTime createdAt,
  }) {
    if (lines.isEmpty || lines.length > 100) {
      throw ArgumentError('В расчёте должно быть от 1 до 100 автомобилей.');
    }
    if (paymentMinor < 0 || paymentMinor > MoneyInput.maxMinor) {
      throw ArgumentError('Недопустимая сумма оплаты.');
    }
    for (final line in lines) {
      if (line.label.trim().isEmpty ||
          line.label.length > 240 ||
          !RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(line.vin)) {
        throw ArgumentError('Проверьте название и VIN автомобиля.');
      }
    }
    final totals = OrderPricing.calculate(
      lines.map((l) => PricingLine(l.priceMinor, l.discountBasisPoints)),
      paymentMinor > 0 ? [PricingPayment(paymentMinor)] : [],
    );
    if (totals.overpaidMinor > 0) {
      throw ArgumentError('Оплата превышает итоговую стоимость.');
    }
    return QuoteDocument._(
      List.unmodifiable(lines),
      paymentMinor,
      createdAt,
      totals,
    );
  }
  const QuoteDocument._(
    this.lines,
    this.paymentMinor,
    this.createdAt,
    this.totals,
  );
  final List<QuoteDocumentLine> lines;
  final int paymentMinor;
  final DateTime createdAt;
  final OrderTotals totals;
  String get filename =>
      'AutoCatalog-calculation-${createdAt.toIso8601String().split('T').first}.pdf';
}
