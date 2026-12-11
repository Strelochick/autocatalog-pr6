import 'dart:js_interop';
import 'package:web/web.dart' as web;

class UnloadGuard {
  late final JSFunction _listener;
  UnloadGuard(bool Function() dirty) {
    _listener = ((web.Event event) {
      if (dirty()) {
        event.preventDefault();
        (event as web.BeforeUnloadEvent).returnValue = '';
      }
    }).toJS;
    web.window.addEventListener('beforeunload', _listener);
  }
  void dispose() => web.window.removeEventListener('beforeunload', _listener);
}
