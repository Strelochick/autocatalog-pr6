// Optional values are tolerant; identity and relation keys must stay valid.
String textValue(Object? v) => v is String ? v : '';
int intValue(Object? v, [int fallback = 0]) =>
    v is num && v.isFinite ? v.toInt() : int.tryParse('$v') ?? fallback;
double doubleValue(Object? v) {
  final n = v is num ? v.toDouble() : double.tryParse('$v');
  return n != null && n.isFinite ? n : 0;
}

int requiredId(Object? v) {
  final n = intValue(v);
  if (n <= 0 || (v is num && v != n)) {
    throw const FormatException('Некорректный обязательный идентификатор');
  }
  return n;
}

DateTime? dateValue(Object? v) => v is String ? DateTime.tryParse(v) : null;
List<int> idList(Object? v) =>
    v is List ? v.map(requiredId).toSet().toList() : [];
List<String> stringList(Object? v) =>
    v is List ? v.whereType<String>().toSet().toList() : [];
