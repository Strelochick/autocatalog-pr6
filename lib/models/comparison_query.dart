class ComparisonQuery {
  ComparisonQuery(Iterable<int> values) : ids = List.unmodifiable(values) {
    if (ids.length > 3 ||
        ids.toSet().length != ids.length ||
        ids.any((id) => id <= 0 || id > 2147483647)) {
      throw const FormatException('Выберите до трёх разных автомобилей.');
    }
  }
  final List<int> ids;
  factory ComparisonQuery.fromUri(Uri uri) {
    final text = uri.queryParameters['ids'];
    if (text == null || text.isEmpty) return ComparisonQuery([]);
    final parts = text.split(',');
    if (parts.length > 3 ||
        parts.any((s) => !RegExp(r'^[1-9]\d{0,9}$').hasMatch(s))) {
      throw const FormatException(
        'Некорректная ссылка на сравнение автомобилей.',
      );
    }
    return ComparisonQuery(parts.map(int.parse));
  }
  Uri toUri() => Uri(
    path: '/compare',
    queryParameters: ids.isEmpty ? null : {'ids': ids.join(',')},
  );
  Uri shareUri(Uri currentLocation) => currentLocation.fragment.startsWith('/')
      ? currentLocation.replace(query: '', fragment: toUri().toString())
      : currentLocation.replace(
          queryParameters: ids.isEmpty ? null : {'ids': ids.join(',')},
          fragment: '',
        );
}
