import 'package:flutter/foundation.dart';
import '../models/page_result.dart';
import '../core/api_exceptions.dart';

enum LoadStatus { idle, loading, success, error }

abstract class ListNotifier<T, Q> extends ChangeNotifier {
  ListNotifier(this.query);
  Q query;
  PageResult<T> result = PageResult.empty();
  LoadStatus status = LoadStatus.idle;
  String? error;
  final Set<int> _selected = {};
  Set<int> get selected => Set.unmodifiable(_selected);
  int _generation = 0;
  bool _disposed = false;
  bool _mutating = false;
  bool get isMutating => _mutating;
  void cancelPendingReads() {}
  void cancelLoad() {
    _generation++;
    cancelPendingReads();
  }

  Future<PageResult<T>> find(Q q);
  Future<int> removeMany(List<int> ids);
  Future<void> remove(int id, {bool permanently = false});
  Future<void> restore(int id);
  Future<T?> findById(int id);
  Future<T> create(T item);
  Future<T> update(T item);
  Future<void> applyQuery(Q next) async {
    query = next;
    _selected.clear();
    await load();
  }

  Future<void> load() async {
    if (_disposed) return;
    final ticket = ++_generation;
    status = LoadStatus.loading;
    error = null;
    notifyListeners();
    try {
      final next = await find(query);
      if (_disposed || ticket != _generation) return;
      result = next;
      status = LoadStatus.success;
    } on RequestCancelledException {
      return;
    } catch (e) {
      if (_disposed || ticket != _generation) return;
      error = 'Не удалось загрузить список: $e';
      status = LoadStatus.error;
    }
    notifyListeners();
  }

  void toggleSelection(int id) {
    _selected.contains(id) ? _selected.remove(id) : _selected.add(id);
    notifyListeners();
  }

  Future<bool> perform(Future<void> Function() action) async {
    if (_disposed || _mutating) return false;
    _mutating = true;
    notifyListeners();
    try {
      await action();
      if (_disposed) return false;
      _selected.clear();
      await load();
      return status == LoadStatus.success;
    } catch (e) {
      if (_disposed) return false;
      error =
          'Не удалось выполнить операцию: ${e is StateError ? e.message : e}';
      status = LoadStatus.error;
      notifyListeners();
      return false;
    } finally {
      _mutating = false;
      if (!_disposed) notifyListeners();
    }
  }

  Future<int> deleteSelected() async {
    var count = 0;
    final ok = await perform(() async {
      count = await removeMany(selected.toList());
    });
    return ok ? count : 0;
  }

  @override
  void dispose() {
    cancelPendingReads();
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
