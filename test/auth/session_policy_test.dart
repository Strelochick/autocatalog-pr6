import 'package:flutter_test/flutter_test.dart';
import 'package:calc_web/auth/session_policy.dart';

void main() {
  const policy = SessionPolicy();
  final last = DateTime.utc(2026, 12, 9, 10);
  final expiry = last.add(const Duration(hours: 8));

  test('session remains active before the warning boundary', () {
    expect(
      policy.state(
        now: last.add(const Duration(seconds: 149)),
        lastActivityAt: last,
        sessionExpiresAt: expiry,
      ),
      SessionState.active,
    );
  });

  test('warning starts exactly 30 seconds before inactivity logout', () {
    expect(
      policy.state(
        now: last.add(const Duration(seconds: 150)),
        lastActivityAt: last,
        sessionExpiresAt: expiry,
      ),
      SessionState.inactivityWarning,
    );
  });

  test('inactivity expires the session at three minutes', () {
    expect(
      policy.state(
        now: last.add(const Duration(minutes: 3)),
        lastActivityAt: last,
        sessionExpiresAt: expiry,
      ),
      SessionState.expired,
    );
  });

  test('absolute session duration expires despite recent activity', () {
    expect(
      policy.state(
        now: expiry,
        lastActivityAt: expiry.subtract(const Duration(seconds: 1)),
        sessionExpiresAt: expiry,
      ),
      SessionState.expired,
    );
  });

  test('activity returns a warned session to active before timeout', () {
    final now = last.add(const Duration(seconds: 160));
    expect(
      policy.state(now: now, lastActivityAt: now, sessionExpiresAt: expiry),
      SessionState.active,
    );
  });
}
