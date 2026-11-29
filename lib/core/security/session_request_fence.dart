import 'dart:async';

/// A captured authorization context. No bearer token is retained.
class SessionRequestIdentity {
  const SessionRequestIdentity(this.uid, this.authTime, this.claims);
  final String uid;
  final DateTime? authTime;
  final Map<String, dynamic>? claims;
  bool matches(SessionRequestIdentity other) =>
      uid == other.uid &&
      authTime == other.authTime &&
      sameAuthorizationClaims(claims, other.claims);
}

bool sameAuthorizationClaims(Map<String, dynamic>? a, Map<String, dynamic>? b) {
  if (a == null || b == null) return false;
  return const ['role', 'institutionId', 'platformRoot', 'email_verified']
      .every((k) => a[k] == b[k]);
}

/// Fences response handling; cannot undo a server mutation already committed.
Future<T> runSessionBound<T>(
    {required String uid,
    required String? Function() currentUid,
    required Stream<String?> changes,
    required Future<SessionRequestIdentity> Function() readIdentity,
    required Future<T> Function() invoke}) async {
  var changed = false;
  final subscription = changes.listen((current) {
    if (current != uid) changed = true;
  }, onError: (Object _) {
    changed = true;
  });
  void check() {
    if (changed || currentUid() != uid) {
      throw StateError('academy_session_changed');
    }
  }

  try {
    check();
    final initial = await readIdentity();
    check();
    if (initial.uid != uid) throw StateError('academy_session_changed');
    final result = await invoke();
    check();
    final current = await readIdentity();
    check();
    if (!initial.matches(current)) throw StateError('academy_session_changed');
    return result;
  } catch (_) {
    check();
    rethrow;
  } finally {
    await subscription.cancel();
  }
}
