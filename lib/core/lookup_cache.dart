/// Shared lookup cache. The loader must fetch all pages (or a lookup resource).
/// Failed or invalidated loads never become a cached empty lookup.
class LookupCache<K, V> {
  final _values = <K, V>{};
  final _pending = <K, Future<V>>{};

  Future<V> get(K key, Future<V> Function() load) {
    if (_values.containsKey(key)) return Future.value(_values[key] as V);
    if (_pending[key] case final Future<V> pending) return pending;
    late final Future<V> request;
    request = Future<V>.sync(load)
        .then((value) {
          if (identical(_pending[key], request)) _values[key] = value;
          return value;
        })
        .whenComplete(() {
          if (identical(_pending[key], request)) _pending.remove(key);
        });
    _pending[key] = request;
    return request;
  }

  void invalidate(K key) {
    _values.remove(key);
    _pending.remove(key);
  }

  void clear() {
    _values.clear();
    _pending.clear();
  }
}
