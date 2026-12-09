sealed class CalcResult {
  const CalcResult();
}

class CalcSuccess extends CalcResult {
  const CalcSuccess(this.value);
  final double value;
}

class CalcFailure extends CalcResult {
  const CalcFailure(this.message);
  final String message;
}

double? parseNumber(String? raw) {
  final value = double.tryParse(raw?.trim().replaceAll(',', '.') ?? '');
  return value != null && value.isFinite ? value : null;
}

String? numberValidator(String? raw) {
  if (raw == null || raw.trim().isEmpty) return 'Введите число';
  return parseNumber(raw) == null
      ? 'Введите конечное число, например -2,5'
      : null;
}

CalcResult calculate(String? rawA, String? rawOp, String? rawB) {
  if ([rawA, rawOp, rawB].any((v) => v == null || v.trim().isEmpty)) {
    return const CalcFailure(
      'В адресе отсутствуют обязательные параметры a, op или b.',
    );
  }
  final a = parseNumber(rawA);
  final b = parseNumber(rawB);
  if (a == null || b == null) {
    return const CalcFailure('Параметры a и b должны быть конечными числами.');
  }
  if (!['+', '-', '*', '/'].contains(rawOp)) {
    return const CalcFailure('Неизвестная арифметическая операция.');
  }
  if (rawOp == '/' && b == 0) {
    return const CalcFailure(
      'Деление на ноль невозможно. Измените второе число.',
    );
  }
  final value = switch (rawOp) {
    '+' => a + b,
    '-' => a - b,
    '*' => a * b,
    _ => a / b,
  };
  return value.isFinite
      ? CalcSuccess(value)
      : const CalcFailure('Результат слишком велик. Уменьшите исходные числа.');
}

/// Округляем только представление, а не промежуточные вычисления.
String formatNumber(double value, {int decimals = 6}) {
  if (value == 0) return '0';
  if (value.abs() >= 1e15 || value.abs() < 0.000001) {
    return value
        .toStringAsExponential(decimals)
        .replaceFirst(RegExp(r'\.?0+e'), 'e');
  }
  return value.toStringAsFixed(decimals).replaceFirst(RegExp(r'\.?0+$'), '');
}

String formatMoney(double value) =>
    value == 0 ? '0.00' : value.toStringAsFixed(2);
