class FormExitGuard {
  static Future<bool> Function()? active;
  static Future<bool>? _pending;
  static Future<bool> canLeave({bool force = false}) async {
    final callback = active;
    if (force || callback == null) return true;
    if (_pending != null) return _pending!;
    final pending = callback();
    _pending = pending;
    try {
      return await pending;
    } finally {
      if (identical(_pending, pending)) _pending = null;
    }
  }
}
