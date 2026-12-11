import 'calculator.dart';

/// Учебная стоимость одной единицы валюты в рублях, не банковские курсы.
const ratesInRub = <String, double>{
  'RUB': 1,
  'USD': 90,
  'EUR': 100,
  'GBP': 120,
  'CNY': 12.5,
};
const currencyNames = <String, String>{
  'RUB': 'Российский рубль',
  'USD': 'Доллар США',
  'EUR': 'Евро',
  'GBP': 'Британский фунт',
  'CNY': 'Китайский юань',
};
String? amountValidator(String? raw) {
  final error = numberValidator(raw);
  if (error != null) return error;
  return parseNumber(raw)! < 0 ? 'Сумма не может быть отрицательной' : null;
}

CalcResult convertCurrency(String? from, String? to, String? rawAmount) {
  if ([from, to, rawAmount].any((v) => v == null || v.trim().isEmpty)) {
    return const CalcFailure(
      'В адресе отсутствуют параметры from, to или amount.',
    );
  }
  if (!ratesInRub.containsKey(from) || !ratesInRub.containsKey(to)) {
    return const CalcFailure(
      'Неизвестная валюта. Выберите RUB, USD, EUR, GBP или CNY.',
    );
  }
  final amount = parseNumber(rawAmount);
  if (amount == null || amount < 0) {
    return const CalcFailure(
      'Сумма должна быть конечным неотрицательным числом.',
    );
  }
  final value = amount * (ratesInRub[from]! / ratesInRub[to]!);
  return value.isFinite
      ? CalcSuccess(value)
      : const CalcFailure('Сумма слишком велика для конвертации.');
}
