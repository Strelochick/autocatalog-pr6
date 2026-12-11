typedef TextValidator = String? Function(String?);

class Validators {
  static String? required(String? v) =>
      v == null || v.trim().isEmpty ? 'Обязательное поле' : null;
  static TextValidator minLength(int n) =>
      (v) => (v ?? '').trim().length < n ? 'Не менее $n символов' : null;
  static TextValidator maxLength(int n) =>
      (v) => (v ?? '').length > n ? 'Не более $n символов' : null;
  static String? email(String? v) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((v ?? '').trim())
      ? null
      : 'Введите корректный email';
  static String? phone(String? v) =>
      RegExp(r'^\+?[\d\s()\-]{10,22}$').hasMatch((v ?? '').trim()) &&
          (v ?? '').replaceAll(RegExp(r'\D'), '').length >= 10 &&
          (v ?? '').replaceAll(RegExp(r'\D'), '').length <= 15
      ? null
      : 'Введите телефон из 10–15 цифр';
  static String? url(String? v) {
    if (v == null || v.trim().isEmpty) return null;
    final u = Uri.tryParse(v.trim());
    return u != null &&
            ['https', 'http'].contains(u.scheme) &&
            u.host.contains('.')
        ? null
        : 'Введите URL с http:// или https://';
  }

  static String? integer(String? v) =>
      int.tryParse((v ?? '').trim()) == null ? 'Введите целое число' : null;
  static String? positiveNumber(String? v) {
    final n = double.tryParse((v ?? '').replaceAll(',', '.'));
    return n != null && n.isFinite && n > 0
        ? null
        : 'Введите положительное число';
  }

  static TextValidator numberRange(num min, num max) => (v) {
    final n = double.tryParse((v ?? '').replaceAll(',', '.'));
    return n != null && n.isFinite && n >= min && n <= max
        ? null
        : 'Допустимый диапазон: $min–$max';
  };
  static String? vin(String? v) =>
      RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch((v ?? '').trim().toUpperCase())
      ? null
      : 'VIN: 17 символов, без I, O, Q';
  static DateTime? parseDate(String? v) {
    final s = (v ?? '').trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return null;
    final d = DateTime.tryParse(s);
    return d != null && d.toIso8601String().startsWith(s) ? d : null;
  }

  static String? date(String? v) =>
      parseDate(v) == null ? 'Дата в формате ГГГГ-ММ-ДД' : null;
  static TextValidator dateRange(DateTime min, DateTime max) => (v) {
    final d = parseDate(v);
    return d == null
        ? date(v)
        : d.isBefore(min) || d.isAfter(max)
        ? 'Дата вне допустимого диапазона'
        : null;
  };
  static int age(DateTime birth, [DateTime? at]) {
    final now = at ?? DateTime.now();
    return now.year -
        birth.year -
        ((now.month < birth.month ||
                now.month == birth.month && now.day < birth.day)
            ? 1
            : 0);
  }

  static TextValidator combine(List<TextValidator> rules) => (v) {
    for (final rule in rules) {
      final error = rule(v);
      if (error != null) return error;
    }
    return null;
  };
}
