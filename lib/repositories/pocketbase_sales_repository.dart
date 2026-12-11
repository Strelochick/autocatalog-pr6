import 'dart:math';
import '../auth/role.dart';
import '../core/api_exceptions.dart';
import '../models/order_query.dart';
import '../models/page_result.dart';
import '../models/sales_order.dart';
import '../models/dealership_profile.dart';
import '../services/order_pricing.dart';
import '../state/auth_notifier.dart';
import 'sales_repository.dart';
import 'pocketbase_gateway.dart';

class PocketBaseSalesRepository extends SalesRepository {
  PocketBaseSalesRepository(this.pb, this.auth);
  final PocketBaseGateway pb;
  final AuthNotifier auth;
  @override
  bool get isConnected => true;
  Map<String, dynamic> _orderJson(Map<String, dynamic> row) {
    final expand = row['expand'] as Map? ?? {},
        customer = expand['customer'] as Map? ?? {},
        manager = expand['manager'] as Map? ?? {};
    return {
      ...row,
      'customerName':
          '${customer['lastName'] ?? ''} ${customer['firstName'] ?? ''}'.trim(),
      'managerName': manager['name'] ?? '',
    };
  }

  @override
  Future<PageResult<SalesOrder>> findOrders(OrderQuery q) async {
    final f = <String>[
      if (!q.includeDeleted) 'deletedAt=""',
      if (q.search.isNotEmpty) 'number ~ ${pbValue(q.search)}',
      if (q.status != null) 'status=${pbValue(q.status!.name)}',
      if (q.customerId.isNotEmpty) 'customer=${pbValue(q.customerId)}',
      if (q.managerId.isNotEmpty) 'manager=${pbValue(q.managerId)}',
      if (q.mine) 'customer.user=${pbValue(auth.user?.recordId ?? '')}',
      if (q.dateFrom.isNotEmpty) 'date>=${pbValue('${q.dateFrom} 00:00:00Z')}',
      if (q.dateTo.isNotEmpty) 'date<=${pbValue('${q.dateTo} 23:59:59Z')}',
    ];
    final data = await pb.list(
      'orders',
      filter: f.join(' && '),
      sort: '${q.sort},id',
      page: q.page,
      perPage: q.pageSize,
      expand: 'customer,manager',
    );
    return PageResult(
      items: (data['items'] as List)
          .cast<Map<String, dynamic>>()
          .map((r) => SalesOrder.fromJson(_orderJson(r)))
          .toList(),
      page: data['page'] as int,
      size: q.pageSize,
      total: data['totalItems'] as int,
    );
  }

  @override
  Future<OrderBundle?> loadOrder(String id, {required bool mine}) async {
    var row = await pb.get('orders', id, expand: 'customer,manager');
    if (row == null && id.length != 15) {
      final old = await pb.list(
        'orders',
        filter: 'legacyUuid=${pbValue(id)}',
        perPage: 1,
        expand: 'customer,manager',
      );
      row = (old['items'] as List).cast<Map<String, dynamic>>().firstOrNull;
    }
    if (row == null) return null;
    id = row['id'] as String;
    final items = await pb.all(
      'order_items',
      filter: 'order=${pbValue(id)}',
      expand: 'car',
    );
    final payments = await pb.all('payments', filter: 'order=${pbValue(id)}');
    return OrderBundle(
      order: SalesOrder.fromJson(_orderJson(row)),
      items: items.map((r) {
        final car = (r['expand'] as Map?)?['car'] as Map? ?? {};
        return OrderItem.fromJson({
          ...r,
          'carLabel': '${car['brand'] ?? ''} ${car['model'] ?? ''}'.trim(),
          'vin': car['vin'] ?? '',
        });
      }).toList(),
      payments: payments.map(OrderPayment.fromJson).toList(),
    );
  }

  @override
  Future<SalesOptions> loadOptions() async {
    final lists = await Future.wait([
      pb.all('customers', filter: 'deletedAt=""', sort: 'lastName,firstName'),
      pb.all(
        'users',
        filter: 'role="manager" && active=true && deletedAt=""',
        sort: 'name',
      ),
      pb.all('cars', filter: 'deletedAt=""', sort: 'brand,model'),
    ]);
    return SalesOptions(
      customers: lists[0]
          .map(
            (r) => SalesChoice(
              r['id'] as String,
              '${r['lastName']} ${r['firstName']} ${r['patronymic'] ?? ''}'
                  .trim(),
              detail: '${r['email']} · ${r['phone']}',
            ),
          )
          .toList(),
      managers: lists[1]
          .map(
            (r) => SalesChoice(
              r['id'] as String,
              r['name'] as String,
              detail: r['email'] as String? ?? '',
            ),
          )
          .toList(),
      cars: lists[2]
          .map(
            (r) => SalesChoice(
              r['id'] as String,
              '${r['brand']} ${r['model']}',
              detail: 'VIN: ${r['vin']}',
              priceMinor: ((r['price'] as num) * 100).round(),
            ),
          )
          .toList(),
    );
  }

  Map<String, dynamic> _payload(
    Map<String, dynamic> input, {
    bool creating = false,
  }) {
    final data = {...input}
      ..remove('id')
      ..remove('deletedAt');
    if (creating) data['legacyId'] = newLegacyId();
    return data;
  }

  @override
  Future<SalesOrder> saveOrder(SalesOrder order) async => SalesOrder.fromJson(
    _orderJson(
      await pb.save(
        'orders',
        _payload(order.toJson(), creating: order.id.isEmpty),
        id: order.id.isEmpty ? null : order.id,
      ),
    ),
  );
  @override
  Future<SalesOrder> createOrderWithItems(
    SalesOrder order,
    List<OrderItem> items,
  ) async {
    if (items.isEmpty) {
      throw ValidationException({'items': 'Добавьте хотя бы один автомобиль.'});
    }
    if (items.map((i) => i.carId).toSet().length != items.length) {
      throw ValidationException({
        'items': 'Один автомобиль нельзя добавить дважды.',
      });
    }
    final random = Random.secure();
    final id = List.generate(
      15,
      (_) => 'abcdefghijklmnopqrstuvwxyz0123456789'[random.nextInt(36)],
    ).join();
    final requests = <Map<String, dynamic>>[
      {
        'method': 'POST',
        'url': '/api/collections/orders/records',
        'body': {..._payload(order.toJson(), creating: true), 'id': id},
      },
      for (final item in items)
        {
          'method': 'POST',
          'url': '/api/collections/order_items/records',
          'body': {..._payload(item.toJson(), creating: true), 'order': id},
        },
    ];
    final response = await pb.client.request(
      'POST',
      'batch',
      data: {'requests': requests},
    );
    final results = response as List;
    final failed = results
        .cast<Map>()
        .where((r) => (r['status'] as num) >= 400)
        .firstOrNull;
    if (failed != null) {
      throw mapHttpError(failed['status'] as int, failed['body']);
    }
    return SalesOrder.fromJson(
      _orderJson(results.first['body'] as Map<String, dynamic>),
    );
  }

  @override
  Future<OrderItem> saveItem(OrderItem item) async {
    return OrderItem.fromJson(
      await pb.save(
        'order_items',
        _payload(item.toJson(), creating: item.id.isEmpty),
        id: item.id.isEmpty ? null : item.id,
      ),
    );
  }

  @override
  Future<OrderPayment> savePayment(OrderPayment payment) async {
    final bundle = await loadOrder(payment.orderId, mine: false);
    if (bundle == null) throw const NotFoundException();
    final others = OrderBundle(
      order: bundle.order,
      items: bundle.items,
      payments: bundle.payments.where((p) => p.id != payment.id).toList(),
    );
    if (payment.status == PaymentStatus.confirmed &&
        payment.amountMinor > OrderPricing.bundle(others).balanceMinor) {
      throw ValidationException({
        'amount': 'Сумма превышает остаток к оплате.',
      });
    }
    return OrderPayment.fromJson(
      await pb.save(
        'payments',
        _payload(payment.toJson(), creating: payment.id.isEmpty),
        id: payment.id.isEmpty ? null : payment.id,
      ),
    );
  }

  @override
  Future<void> changeStatus(String id, OrderStatus status) async {
    final bundle = await loadOrder(id, mine: false);
    if (bundle == null) throw const NotFoundException();
    if (!bundle.order.status.next.contains(status)) {
      throw const ConflictException('Этот переход статуса недоступен.');
    }
    if (status == OrderStatus.agreed &&
        bundle.items.where((i) => i.deletedAt == null).isEmpty) {
      throw const ConflictException('Сначала добавьте автомобиль.');
    }
    if (status == OrderStatus.completed &&
        OrderPricing.bundle(bundle).balanceMinor > 0) {
      throw const ConflictException('Для завершения требуется полная оплата.');
    }
    await pb.save('orders', {'status': status.name}, id: id);
  }

  String _collection(SalesRecordKind kind) => switch (kind) {
    SalesRecordKind.order => 'orders',
    SalesRecordKind.item => 'order_items',
    SalesRecordKind.payment => 'payments',
    SalesRecordKind.account => 'users',
  };
  @override
  Future<void> delete(
    SalesRecordKind kind,
    String id, {
    bool permanently = false,
  }) async {
    if (permanently) {
      await pb.delete(_collection(kind), id);
    } else {
      await pb.save(_collection(kind), {
        'deletedAt': pbDate(DateTime.now()),
        if (kind == SalesRecordKind.account) 'active': false,
      }, id: id);
    }
  }

  @override
  Future<void> restore(SalesRecordKind kind, String id) async {
    await pb.save(_collection(kind), {
      'deletedAt': '',
      if (kind == SalesRecordKind.account) 'active': true,
    }, id: id);
  }

  Future<BatchDeleteResult> _deleteMany(
    SalesRecordKind kind,
    List<String> ids,
  ) async {
    final processed = <String>[], rejected = <String, String>{};
    for (final id in ids.toSet()) {
      try {
        await delete(kind, id);
        processed.add(id);
      } catch (e) {
        rejected[id] = '$e';
      }
    }
    return BatchDeleteResult(processed, rejected);
  }

  @override
  Future<BatchDeleteResult> deleteOrders(List<String> ids) =>
      _deleteMany(SalesRecordKind.order, ids);
  @override
  Future<BatchDeleteResult> deleteAccounts(List<String> ids) =>
      _deleteMany(SalesRecordKind.account, ids);
  ManagedAccount _account(Map<String, dynamic> r) => ManagedAccount(
    id: r['id'] as String,
    name: r['name'] as String,
    email: r['email'] as String,
    role: AppRolePermissions.parseServerValue(r['role']),
    active: r['active'] as bool,
    deletedAt: r['deletedAt'] == ''
        ? null
        : DateTime.parse(r['deletedAt'] as String),
  );
  @override
  Future<ManagedAccount?> loadAccount(String id) async {
    final r = await pb.get('users', id);
    return r == null ? null : _account(r);
  }

  @override
  Future<void> saveAccount(AccountEdit edit) async {
    final a = edit.account;
    if (a.id == auth.user?.recordId &&
        (!a.active || a.role != AppRole.administrator)) {
      throw const ConflictException(
        'Нельзя отключить или понизить собственную учётную запись.',
      );
    }
    await pb.save('users', {
      'emailVisibility': true,
      'name': a.name,
      'email': a.email,
      'role': a.role.serverValue,
      'active': a.active,
      if (a.id.isEmpty) 'legacyId': newLegacyId(),
      if (edit.initialPassword != null) 'password': edit.initialPassword,
      if (edit.initialPassword != null) 'passwordConfirm': edit.initialPassword,
    }, id: a.id.isEmpty ? null : a.id);
    if (a.id == auth.user?.recordId) await auth.reloadProfile();
  }

  @override
  Future<PageResult<ManagedAccount>> findAccounts({
    required String search,
    required int page,
    required bool includeDeleted,
    AppRole? role,
    int pageSize = 10,
  }) async {
    final rows = await pb.list(
      'users',
      page: page,
      perPage: pageSize,
      sort: 'name,id',
      filter: [
        if (!includeDeleted) 'deletedAt=""',
        if (role != null) 'role=${pbValue(role.serverValue)}',
        if (search.isNotEmpty)
          '(name~${pbValue(search)} || email~${pbValue(search)})',
      ].join(' && '),
    );
    return PageResult(
      items: (rows['items'] as List)
          .cast<Map<String, dynamic>>()
          .map(_account)
          .toList(),
      page: rows['page'] as int,
      size: pageSize,
      total: rows['totalItems'] as int,
    );
  }

  @override
  Future<CustomerContact?> loadOwnContact() async {
    final rows = await pb.all(
      'customers',
      filter: 'user=${pbValue(auth.user?.recordId ?? '')} && deletedAt=""',
    );
    final r = rows.firstOrNull;
    if (r == null) return null;
    return CustomerContact(
      id: r['id'] as String,
      firstName: r['firstName'] as String,
      lastName: r['lastName'] as String,
      patronymic: r['patronymic'] as String,
      email: r['email'] as String,
      phone: r['phone'] as String,
      address: r['address'] as String,
    );
  }

  @override
  Future<void> saveOwnContact(CustomerContact c) async {
    await pb.save('customers', {
      'firstName': c.firstName,
      'lastName': c.lastName,
      'patronymic': c.patronymic,
      'email': c.email,
      'phone': c.phone,
      'address': c.address,
      if (c.id.isEmpty) 'legacyId': newLegacyId(),
      if (c.id.isEmpty) 'user': auth.user?.recordId,
    }, id: c.id.isEmpty ? null : c.id);
  }
}
