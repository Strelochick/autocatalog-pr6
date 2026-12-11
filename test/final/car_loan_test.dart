import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/services/car_loan_calculator.dart';

void main() {
  test('one month loan has exact principal and monthly interest', () {
    final loan = CarLoan.calculate(
      priceMinor: 10000000,
      downPaymentMinor: 2000000,
      annualRateBasisPoints: 1200,
      termMonths: 1,
    );
    expect(loan.principalMinor, 8000000);
    expect(loan.regularPaymentMinor, 8080000);
    expect(loan.totalInterestMinor, 80000);
    expect(loan.totalCostMinor, 10080000);
    expect(loan.payments.single.balanceMinor, 0);
  });
  test('zero interest spreads kopeks and adjusts the final payment', () {
    final loan = CarLoan.calculate(
      priceMinor: 1000000,
      downPaymentMinor: 0,
      annualRateBasisPoints: 0,
      termMonths: 3,
    );
    expect(loan.regularPaymentMinor, 333333);
    expect(loan.payments.last.paymentMinor, 333334);
    expect(loan.totalInterestMinor, 0);
    expect(loan.totalCostMinor, 1000000);
  });
  test('full down payment needs no loan or payments', () {
    final loan = CarLoan.calculate(
      priceMinor: 10000000,
      downPaymentMinor: 10000000,
      annualRateBasisPoints: 1800,
      termMonths: 60,
    );
    expect(loan.payments, isEmpty);
    expect(loan.regularPaymentMinor, 0);
    expect(loan.totalCostMinor, 10000000);
  });
  test('known annuity reference and schedule conserve every kopek', () {
    final loan = CarLoan.calculate(
      priceMinor: 15000000,
      downPaymentMinor: 3000000,
      annualRateBasisPoints: 1200,
      termMonths: 12,
    );
    expect(loan.regularPaymentMinor, 1066185);
    expect(loan.payments.length, 12);
    expect(
      loan.payments.fold<int>(0, (v, p) => v + p.principalMinor),
      loan.principalMinor,
    );
    expect(
      loan.totalPaymentsMinor,
      loan.principalMinor + loan.totalInterestMinor,
    );
    expect(loan.payments.last.balanceMinor, 0);
    expect(() => loan.payments.clear(), throwsUnsupportedError);
  });
  test(
    'extreme permitted terms and rates produce nonnegative balanced schedule',
    () {
      for (final rate in [0, 1, 1800, 10000]) {
        for (final months in [1, 12, 120]) {
          final loan = CarLoan.calculate(
            priceMinor: CarLoan.maxPriceMinor,
            downPaymentMinor: 0,
            annualRateBasisPoints: rate,
            termMonths: months,
          );
          expect(
            loan.payments.every(
              (p) => p.principalMinor >= 0 && p.balanceMinor >= 0,
            ),
            isTrue,
          );
          expect(loan.payments.last.balanceMinor, 0);
          expect(
            loan.payments.fold<int>(0, (v, p) => v + p.principalMinor),
            loan.principalMinor,
          );
        }
      }
    },
  );
  test('longer term reduces payment but increases total interest', () {
    CarLoan calculate(int months) => CarLoan.calculate(
      priceMinor: 300000000,
      downPaymentMinor: 60000000,
      annualRateBasisPoints: 1800,
      termMonths: months,
    );
    expect(
      calculate(60).regularPaymentMinor,
      lessThan(calculate(36).regularPaymentMinor),
    );
    expect(
      calculate(60).totalInterestMinor,
      greaterThan(calculate(36).totalInterestMinor),
    );
  });
  for (final values in [
    [0, 0, 1800, 12],
    [CarLoan.maxPriceMinor + 1, 0, 1800, 12],
    [10000, -1, 1800, 12],
    [10000, 10001, 1800, 12],
    [10000, 0, -1, 12],
    [10000, 0, 10001, 12],
    [10000, 0, 0, 0],
    [10000, 0, 0, 121],
  ]) {
    test(
      'invalid loan inputs $values are rejected',
      () => expect(
        () => CarLoan.calculate(
          priceMinor: values[0],
          downPaymentMinor: values[1],
          annualRateBasisPoints: values[2],
          termMonths: values[3],
        ),
        throwsArgumentError,
      ),
    );
  }
}
