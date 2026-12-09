import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../state/auth_notifier.dart';
import 'session_policy.dart';

class SessionGuard extends StatefulWidget {
  const SessionGuard({super.key, required this.auth, required this.child});
  final AuthNotifier auth;
  final Widget child;

  @override
  State<SessionGuard> createState() => _SessionGuardState();
}

class _SessionGuardState extends State<SessionGuard> {
  static const _policy = SessionPolicy();
  Timer? _ticker;
  bool _warningShown = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _check());
  }

  @override
  void didUpdateWidget(covariant SessionGuard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.auth != widget.auth) {
      _warningShown = false;
      _check();
    }
  }

  bool _onKey(KeyEvent event) {
    if (event is KeyDownEvent || event is KeyRepeatEvent) _activity();
    return false;
  }

  void _activity() {
    if (!widget.auth.isAuthenticated) return;
    _warningShown = false;
    widget.auth.recordActivity();
    ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
  }

  void _check() {
    if (!mounted || !widget.auth.isAuthenticated) {
      _warningShown = false;
      return;
    }
    final now = DateTime.now();
    final last = widget.auth.lastActivityAt;
    final expiry = widget.auth.sessionExpiresAt;
    final state = expiry == null || last == null
        ? SessionState.expired
        : _policy.state(
            now: now,
            lastActivityAt: last,
            sessionExpiresAt: expiry,
          );
    if (state == SessionState.expired) {
      widget.auth.logout(
        reason: expiry != null && !now.isBefore(expiry) ? 'absolute' : 'idle',
      );
      return;
    }
    if (!_warningShown && state == SessionState.inactivityWarning) {
      _warningShown = true;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text('Сессия завершится через 30 секунд бездействия.'),
          duration: Duration(seconds: 30),
        ),
      );
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: (_) => _activity(),
    onPointerMove: (_) => _activity(),
    onPointerSignal: (_) => _activity(),
    child: widget.child,
  );
}
