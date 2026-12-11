import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/logic/calculator.dart';
import 'package:calc_web/logic/currency.dart';

void main() {
  group('Калькулятор', () {
    for (final example in [
      ('сложение', '10', '+', '5', 15.0),
      ('вычитание', '10', '-', '5', 5.0),
      ('умножение', '10', '*', '5', 50.0),
      ('деление', '10', '/', '5', 2.0),
      ('отрицательные числа', '-5', '+', '-2', -7.0),
      ('дробные числа', '1.25', '*', '4', 5.0),
      ('запятая и пробелы', ' 1,25 ', '+', '2,5', 3.75),
    ]) {
      test(example.$1, () {
        final result = calculate(example.$2, example.$3, example.$4);
        expect(result, isA<CalcSuccess>());
        expect((result as CalcSuccess).value, example.$5);
      });
    }
    test('деление на ноль и отрицательный ноль', () {
      for (final zero in ['0', '-0', '0.0']) {
        expect(calculate('10', '/', zero), isA<CalcFailure>());
      }
    });
    test(
      'нечисловой ввод',
      () => expect(calculate('abc', '+', '5'), isA<CalcFailure>()),
    );
    test(
      'неизвестная операция',
      () => expect(calculate('10', 'test', '5'), isA<CalcFailure>()),
    );
    test('каждый обязательный параметр', () {
      expect(calculate(null, '+', '5'), isA<CalcFailure>());
      expect(calculate('10', null, '5'), isA<CalcFailure>());
      expect(calculate('10', '+', null), isA<CalcFailure>());
      expect(calculate('', '+', '5'), isA<CalcFailure>());
    });
    test('NaN и Infinity не допускаются', () {
      for (final value in ['NaN', 'Infinity', '-Infinity', '1e999']) {
        expect(calculate(value, '+', '5'), isA<CalcFailure>());
        expect(calculate('5', '+', value), isA<CalcFailure>());
      }
    });
    test(
      'переполнение результата',
      () => expect(calculate('1e308', '*', '2'), isA<CalcFailure>()),
    );
    test('валидация пустого и ошибочного поля', () {
      expect(numberValidator(' '), isNotNull);
      expect(numberValidator('abc'), isNotNull);
      expect(numberValidator('NaN'), isNotNull);
      expect(numberValidator('-2,5'), isNull);
    });
    test('округление и целое без .0', () {
      expect(formatNumber(10 / 3), '3.333333');
      expect(formatNumber(15), '15');
      expect(formatNumber(100), '100');
      expect(formatNumber(-0.0), '0');
    });
    test('малые и большие числа не теряются', () {
      expect(formatNumber(1e-9), '1e-9');
      expect(formatNumber(1e20), '1e+20');
    });
    test('Uri кодирует плюс и восстанавливает параметры', () {
      final uri = Uri(
        path: '/calculator/result',
        queryParameters: {'a': '10', 'op': '+', 'b': '5'},
      );
      expect(uri.toString(), contains('op=%2B'));
      final q = Uri.parse(uri.toString()).queryParameters;
      expect((calculate(q['a'], q['op'], q['b']) as CalcSuccess).value, 15);
    });
  });
  group('Валюты', () {
    test(
      'USD в RUB',
      () => expect(
        (convertCurrency('USD', 'RUB', '100') as CalcSuccess).value,
        9000,
      ),
    );
    test(
      'кросс-курс EUR в CNY',
      () => expect(
        (convertCurrency('EUR', 'CNY', '10') as CalcSuccess).value,
        80,
      ),
    );
    test('все 25 пар: проверка обратной конвертации', () {
      for (final from in ratesInRub.keys) {
        for (final to in ratesInRub.keys) {
          final result = convertCurrency(from, to, '123.45') as CalcSuccess;
          final reverse =
              convertCurrency(to, from, result.value.toString()) as CalcSuccess;
          expect(reverse.value, closeTo(123.45, 1e-10), reason: '$from/$to');
        }
      }
    });
    test(
      'одинаковые валюты',
      () => expect(
        (convertCurrency('GBP', 'GBP', '12,34') as CalcSuccess).value,
        12.34,
      ),
    );
    test(
      'нулевая сумма',
      () =>
          expect((convertCurrency('USD', 'EUR', '0') as CalcSuccess).value, 0),
    );
    test('неизвестная валюта с каждой стороны', () {
      expect(convertCurrency('ABC', 'RUB', '100'), isA<CalcFailure>());
      expect(convertCurrency('USD', 'ABC', '100'), isA<CalcFailure>());
    });
    test('некорректные суммы', () {
      for (final amount in ['abc', '-1', 'NaN', 'Infinity', '']) {
        expect(convertCurrency('USD', 'RUB', amount), isA<CalcFailure>());
      }
    });
    test('пропущенные параметры', () {
      expect(convertCurrency(null, 'RUB', '100'), isA<CalcFailure>());
      expect(convertCurrency('USD', null, '100'), isA<CalcFailure>());
      expect(convertCurrency('USD', 'RUB', null), isA<CalcFailure>());
    });
    test(
      'переполнение валютного расчёта',
      () => expect(convertCurrency('USD', 'RUB', '1e308'), isA<CalcFailure>()),
    );
    test('денежное округление', () {
      expect(formatMoney(10 / 3), '3.33');
      expect(formatMoney(15), '15.00');
      expect(formatMoney(0), '0.00');
    });
    test('валидатор суммы', () {
      expect(amountValidator('-1'), isNotNull);
      expect(amountValidator(''), isNotNull);
      expect(amountValidator('0'), isNull);
      expect(amountValidator('2,5'), isNull);
    });
  });
}
