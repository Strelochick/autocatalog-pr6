sealed class ApiException implements Exception {
  final String message;
  const ApiException(this.message);
  @override
  String toString() => message;
}

class NetworkException extends ApiException {
  const NetworkException([
    super.message =
        'Сервер недоступен. Проверьте соединение и адрес API. '
        'Если сервер запущен, проверьте CORS в консоли браузера.',
  ]);
}

class UnauthorizedException extends ApiException {
  const UnauthorizedException([super.message = 'Требуется авторизация.']);
}

class ForbiddenException extends ApiException {
  const ForbiddenException([super.message = 'Недостаточно прав.']);
}

class NotFoundException extends ApiException {
  const NotFoundException([super.message = 'Запись не найдена.']);
}

class ConflictException extends ApiException {
  const ConflictException([
    super.message = 'Операция нарушает связи или состояние данных.',
  ]);
}

class ValidationException extends ApiException {
  final Map<String, String> errors;
  ValidationException(
    Map<String, String> errors, [
    super.message = 'Проверьте поля формы.',
  ]) : errors = Map.unmodifiable(errors);

  @override
  String toString() => errors.isEmpty ? message : errors.values.join('\n');
}

class ServerException extends ApiException {
  const ServerException([
    super.message = 'Ошибка на сервере. Попробуйте позже.',
  ]);
}

class InvalidResponseException extends ApiException {
  const InvalidResponseException([
    super.message = 'Сервер вернул данные в неожиданном формате.',
  ]);
}

/// Cancellation is a control-flow event, not a connection failure.
class RequestCancelledException extends ApiException {
  const RequestCancelledException() : super('Запрос отменён.');
}

class HttpException extends ApiException {
  final int statusCode;
  const HttpException(this.statusCode, super.message);
}

/// The message/errors envelope shown in the practice handout.
/// Resource-specific parsing still requires the actual API contract.
ApiException mapHttpError(int status, dynamic body) {
  final batch = body is Map && body['data'] is Map
      ? (body['data'] as Map)['requests']
      : null;
  if (batch is Map) {
    for (final failure in batch.values) {
      final nested = failure is Map ? failure['response'] : null;
      if (nested is Map && nested['status'] is num) {
        return mapHttpError((nested['status'] as num).toInt(), nested);
      }
    }
  }
  final message = body is Map && body['message'] is String
      ? body['message'] as String
      : null;
  final rawErrors = body is Map ? body['errors'] ?? body['data'] : null;
  final fieldErrors = <String, String>{};
  if (rawErrors is Map) {
    for (final entry in rawErrors.entries) {
      final value = entry.value;
      fieldErrors['${entry.key}'] = value is Map
          ? '${value['message'] ?? 'Проверьте значение'}'
          : value is List
          ? value.join('\n')
          : '$value';
    }
  }
  if ((status == 400 || status == 422) && fieldErrors.isNotEmpty) {
    const keys = {
      'manufacturer': 'manufacturerId',
      'carModel': 'modelId',
      'categories': 'categoryIds',
      'priceMinor': 'price',
      'discountBasisPoints': 'discount',
      'amountMinor': 'amount',
    };
    return ValidationException(
      fieldErrors.map((k, v) => MapEntry(keys[k] ?? k, v)),
      message ?? 'Проверьте поля формы.',
    );
  }
  return switch (status) {
    401 => UnauthorizedException(message ?? 'Требуется авторизация.'),
    403 => ForbiddenException(message ?? 'Недостаточно прав.'),
    404 => NotFoundException(message ?? 'Запись не найдена.'),
    409 => ConflictException(message ?? 'Операция нарушает связи данных.'),
    422 => ValidationException(
      body is Map && body['errors'] is Map
          ? (body['errors'] as Map).map(
              (key, value) =>
                  MapEntry('$key', value is List ? value.join('\n') : '$value'),
            )
          : {},
      message ?? 'Проверьте поля формы.',
    ),
    >= 500 => ServerException(
      message ?? 'Ошибка на сервере. Попробуйте позже.',
    ),
    _ => HttpException(status, message ?? 'Ошибка HTTP $status.'),
  };
}
