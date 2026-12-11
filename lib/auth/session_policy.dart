import 'package:flutter/foundation.dart';

enum SessionState { active, inactivityWarning, expired }

@immutable
class SessionPolicy {
  const SessionPolicy({
    this.inactivityLimit = const Duration(minutes: 3),
    this.warningLead = const Duration(seconds: 30),
  });

  final Duration inactivityLimit;
  final Duration warningLead;

  SessionState state({
    required DateTime now,
    required DateTime lastActivityAt,
    required DateTime sessionExpiresAt,
  }) {
    if (!now.isBefore(sessionExpiresAt) ||
        now.difference(lastActivityAt) >= inactivityLimit) {
      return SessionState.expired;
    }
    if (now.difference(lastActivityAt) >= inactivityLimit - warningLead) {
      return SessionState.inactivityWarning;
    }
    return SessionState.active;
  }
}
