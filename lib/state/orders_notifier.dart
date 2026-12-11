import 'package:flutter/foundation.dart';
import '../models/order_query.dart';
import '../models/page_result.dart';
import '../models/sales_order.dart';
import '../repositories/sales_repository.dart';
import 'list_notifier.dart';

class OrdersNotifier extends ChangeNotifier {
  OrdersNotifier(this.repository);
  final SalesRepository repository;
  LoadStatus status = LoadStatus.idle;
  PageResult<SalesOrder> result = PageResult.empty();
  String? error;
  final Set<String> selected = {};
  int _generation = 0;
  bool _disposed = false;
  Future<void> load(OrderQuery query) async {
    final ticket = ++_generation;
    selected.clear();
    status = LoadStatus.loading;
    error = null;
    notifyListeners();
    try {
      if (query.dateFrom.isNotEmpty &&
          query.dateTo.isNotEmpty &&
          query.dateFrom.compareTo(query.dateTo) > 0) {
        throw ArgumentError('Начальная дата не может быть позже конечной.');
      }
      final page = await repository.findOrders(query);
      if (_disposed || ticket != _generation) return;
      result = page;
      status = LoadStatus.success;
    } catch (e) {
      if (_disposed || ticket != _generation) return;
      error = e.toString();
      status = LoadStatus.error;
    }
    notifyListeners();
  }

  void toggle(String id, bool selectedValue) {
    selectedValue ? selected.add(id) : selected.remove(id);
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    selected.clear();
    super.dispose();
  }
}
