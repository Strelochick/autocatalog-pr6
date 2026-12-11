import 'dart:math' as math;

class LoanPayment {
  const LoanPayment(
    this.month,
    this.paymentMinor,
    this.principalMinor,
    this.interestMinor,
    this.balanceMinor,
  );
  final int month, paymentMinor, principalMinor, interestMinor, balanceMinor;
}

class CarLoan {
  CarLoan._(
    this.priceMinor,
    this.downPaymentMinor,
    this.annualRateBasisPoints,
    this.termMonths,
    this.regularPaymentMinor,
    List<LoanPayment> payments,
  ) : payments = List.unmodifiable(payments);
  static const maxPriceMinor = 10000000000; // 100 million rubles.
  final int priceMinor, downPaymentMinor, annualRateBasisPoints, termMonths;
  final int regularPaymentMinor;
  final List<LoanPayment> payments;
  int get principalMinor => priceMinor - downPaymentMinor;
  int get totalInterestMinor =>
      payments.fold(0, (sum, p) => sum + p.interestMinor);
  int get totalPaymentsMinor =>
      payments.fold(0, (sum, p) => sum + p.paymentMinor);
  int get totalCostMinor => totalPaymentsMinor + downPaymentMinor;

  /// Fixed nominal annual rate, monthly annuity, no fees or insurance.
  /// Monthly interest and each payment are rounded half up to kopeks;
  /// the last payment closes the remaining balance exactly.
  factory CarLoan.calculate({
    required int priceMinor,
    required int downPaymentMinor,
    required int annualRateBasisPoints,
    required int termMonths,
  }) {
    if (priceMinor < 10000 ||
        priceMinor > maxPriceMinor ||
        downPaymentMinor < 0 ||
        downPaymentMinor > priceMinor ||
        annualRateBasisPoints < 0 ||
        annualRateBasisPoints > 10000 ||
        termMonths < 1 ||
        termMonths > 120) {
      throw ArgumentError('Проверьте стоимость, взнос, ставку и срок кредита.');
    }
    final principal = priceMinor - downPaymentMinor;
    final monthlyRate = annualRateBasisPoints / 120000;
    final factor = math.pow(1 + monthlyRate, termMonths);
    final calculated = annualRateBasisPoints == 0
        ? principal / termMonths
        : principal * monthlyRate * factor / (factor - 1);
    final regular = principal == 0 ? 0 : math.max(1, (calculated + .5).floor());
    var balance = principal;
    final payments = <LoanPayment>[];
    for (var month = 1; month <= termMonths && balance > 0; month++) {
      final interest = (balance * annualRateBasisPoints + 60000) ~/ 120000;
      final due = balance + interest;
      final payment = month == termMonths ? due : math.min(regular, due);
      final repaid = payment - interest;
      balance -= repaid;
      payments.add(LoanPayment(month, payment, repaid, interest, balance));
    }
    return CarLoan._(
      priceMinor,
      downPaymentMinor,
      annualRateBasisPoints,
      termMonths,
      regular,
      payments,
    );
  }
}
