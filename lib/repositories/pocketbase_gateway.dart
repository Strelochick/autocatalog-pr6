import 'dart:convert';
import 'dart:math';
import '../core/api_client.dart';
import '../core/api_exceptions.dart';

int newLegacyId() => 100000 + Random.secure().nextInt(2000000000);
String newPocketBaseId() {
  final random = Random.secure();
  return List.generate(
    15,
    (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[random.nextInt(36)],
  ).join();
}

String pbValue(Object value) => jsonEncode('$value');
String pbDate(DateTime date) => date.toUtc().toIso8601String();

class PocketBaseGateway {
  PocketBaseGateway(this.client, {this.token, this.refresh});
  final ApiClient client;
  final String? Function()? token;
  final Future<String?> Function()? refresh;
  Future<void> _ready() async {
    final jwt = token?.call();
    if (jwt == null) return;
    try {
      final claims = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(jwt.split('.')[1]))),
      );
      if ((claims['exp'] as num) * 1000 <
          DateTime.now().millisecondsSinceEpoch + 60000) {
        if (await refresh?.call() == null) throw const UnauthorizedException();
      }
    } on FormatException {
      throw const UnauthorizedException();
    }
  }

  Future<Map<String, dynamic>> list(
    String kind, {
    String filter = '',
    String sort = '',
    int page = 1,
    int perPage = 50,
    String expand = '',
  }) async {
    await _ready();
    final data = await client.read(
      'collections/$kind/records',
      query: {
        'page': page,
        'perPage': perPage,
        if (filter.isNotEmpty) 'filter': filter,
        if (sort.isNotEmpty) 'sort': sort,
        if (expand.isNotEmpty) 'expand': expand,
      },
    );
    if (data is! Map<String, dynamic> || data['items'] is! List) {
      throw const InvalidResponseException();
    }
    return data;
  }

  Future<List<Map<String, dynamic>>> all(
    String kind, {
    String filter = '',
    String expand = '',
    String sort = '',
  }) async {
    final rows = <Map<String, dynamic>>[];
    for (var page = 1; ; page++) {
      final result = await list(
        kind,
        filter: filter,
        expand: expand,
        sort: sort,
        page: page,
        perPage: 200,
      );
      rows.addAll((result['items'] as List).cast<Map<String, dynamic>>());
      if (page >= (result['totalPages'] as num)) break;
      if (page > 500) throw const InvalidResponseException();
    }
    return rows;
  }

  Future<Map<String, dynamic>?> get(
    String kind,
    String id, {
    String expand = '',
  }) async {
    await _ready();
    try {
      return Map<String, dynamic>.from(
        await client.read(
              'collections/$kind/records/$id',
              query: {if (expand.isNotEmpty) 'expand': expand},
            )
            as Map,
      );
    } on NotFoundException {
      return null;
    }
  }

  Future<Map<String, dynamic>> save(
    String kind,
    Map<String, dynamic> data, {
    String? id,
  }) async {
    await _ready();
    return Map<String, dynamic>.from(
      await client.request(
            id == null ? 'POST' : 'PATCH',
            'collections/$kind/records${id == null ? '' : '/$id'}',
            data: data,
          )
          as Map,
    );
  }

  Future<void> delete(String kind, String id) async {
    await _ready();
    await client.request('DELETE', 'collections/$kind/records/$id');
  }

  Future<List<Map<String, dynamic>>> batch(
    List<Map<String, dynamic>> requests,
  ) async {
    await _ready();
    final result = await client.request(
      'POST',
      'batch',
      data: {'requests': requests},
    );
    return (result as List).cast<Map<String, dynamic>>();
  }
}
