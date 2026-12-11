import 'sales_order.dart';
import '../utils/validators.dart';

/// The later adapter translates this query to actual PocketBase parameters.
class OrderQuery {
  const OrderQuery({
    this.mine = false,
    this.search = '',
    this.customerId = '',
    this.managerId = '',
    this.status,
    this.dateFrom = '',
    this.dateTo = '',
    this.sort = '-date',
    this.page = 1,
    this.pageSize = 10,
    this.includeDeleted = false,
  });
  final bool mine, includeDeleted;
  final String search, customerId, managerId, dateFrom, dateTo, sort;
  final OrderStatus? status;
  final int page, pageSize;
  String get path => mine ? '/my-orders' : '/orders';
  static const sortOptions = {
    '-date': 'Сначала новые',
    'date': 'Сначала старые',
    'number': 'Номер по возрастанию',
    '-number': 'Номер по убыванию',
  };
  factory OrderQuery.fromUri(Uri uri, {bool mine = false}) {
    final p = uri.queryParameters;
    final page = int.tryParse(p['page'] ?? '') ?? 1;
    final size = int.tryParse(p['pageSize'] ?? '') ?? 10;
    return OrderQuery(
      mine: mine,
      search: (p['search'] ?? '').trim(),
      customerId: mine ? '' : p['customer'] ?? '',
      managerId: p['manager'] ?? '',
      status: OrderStatus.values
          .where((s) => s.name == p['status'])
          .firstOrNull,
      dateFrom: Validators.parseDate(p['dateFrom']) != null
          ? p['dateFrom']!
          : '',
      dateTo: Validators.parseDate(p['dateTo']) != null ? p['dateTo']! : '',
      sort: sortOptions.containsKey(p['sort']) ? p['sort']! : '-date',
      page: page > 0 ? page : 1,
      pageSize: [10, 25, 50].contains(size) ? size : 10,
      includeDeleted: p['includeDeleted'] == 'true',
    );
  }
  OrderQuery withValues(Map<String, String> values) => OrderQuery.fromUri(
    Uri(path: path, queryParameters: {...toUri().queryParameters, ...values}),
    mine: mine,
  );
  Uri toUri() => Uri(
    path: path,
    queryParameters: {
      if (search.isNotEmpty) 'search': search,
      if (status != null) 'status': status!.name,
      if (customerId.isNotEmpty && !mine) 'customer': customerId,
      if (managerId.isNotEmpty) 'manager': managerId,
      if (dateFrom.isNotEmpty) 'dateFrom': dateFrom,
      if (dateTo.isNotEmpty) 'dateTo': dateTo,
      'sort': sort,
      'page': '$page',
      'pageSize': '$pageSize',
      if (includeDeleted) 'includeDeleted': 'true',
    },
  );
}
