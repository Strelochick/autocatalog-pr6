const apiBaseUrl = String.fromEnvironment('API_BASE_URL');

/// Keep the API prefix when resolving relative resource paths.
String normalizeApiBaseUrl(String value) {
  if (value.isEmpty) {
    throw ArgumentError(
      'Не задан API_BASE_URL. Пересоберите приложение с адресом REST API.',
    );
  }
  final uri = Uri.tryParse(value);
  if (uri == null ||
      !['http', 'https'].contains(uri.scheme) ||
      uri.host.isEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      uri.userInfo.isNotEmpty) {
    throw ArgumentError.value(value, 'API_BASE_URL', 'Ожидается URL HTTP(S)');
  }
  return '${value.replaceFirst(RegExp(r'/+$'), '')}/';
}
