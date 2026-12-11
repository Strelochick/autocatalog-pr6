import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/core/config.dart';

void main() {
  test('PR6 missing API config fails with an actionable diagnostic', () {
    expect(
      () => normalizeApiBaseUrl(''),
      throwsA(
        isA<ArgumentError>().having(
          (e) => e.message,
          'diagnostic',
          contains('API_BASE_URL'),
        ),
      ),
    );
  });
  test('PR6 trailing slashes retain exactly one api prefix', () {
    expect(
      normalizeApiBaseUrl('https://api.example.test/api///'),
      'https://api.example.test/api/',
    );
    expect(
      Uri.parse(
        normalizeApiBaseUrl('https://api.example.test/api'),
      ).resolve('cars').path,
      '/api/cars',
    );
  });
  test('PR6 rejects credentials query fragments and non HTTP schemes', () {
    for (final value in [
      'file:///api',
      'https://user:password@example.test/api',
      'https://example.test/api?token=secret',
      'https://example.test/api#fragment',
    ]) {
      expect(() => normalizeApiBaseUrl(value), throwsArgumentError);
    }
  });
}
