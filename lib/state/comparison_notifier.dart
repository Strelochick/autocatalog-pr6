import 'package:flutter/foundation.dart';
import '../models/comparison_query.dart';

enum ComparisonToggle { added, removed, limitReached }

class ComparisonNotifier extends ChangeNotifier {
  List<int> _ids = [];
  List<int> get ids => List.unmodifiable(_ids);
  bool contains(int id) => _ids.contains(id);
  Uri get uri => ComparisonQuery(_ids).toUri();
  ComparisonToggle toggle(int id) {
    ComparisonQuery([id]);
    if (_ids.contains(id)) {
      _ids.remove(id);
      notifyListeners();
      return ComparisonToggle.removed;
    }
    if (_ids.length == 3) return ComparisonToggle.limitReached;
    _ids.add(id);
    notifyListeners();
    return ComparisonToggle.added;
  }

  void replace(Iterable<int> values) {
    final next = ComparisonQuery(values).ids;
    if (listEquals(next, _ids)) return;
    _ids = [...next];
    notifyListeners();
  }
}
