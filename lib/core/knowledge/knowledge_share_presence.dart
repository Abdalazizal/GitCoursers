/// Approximate, opt-in foreground presence. A missing signal is not proof of absence.
class KnowledgeSharePresence {
  const KnowledgeSharePresence(
      this.role, this.active, this.mode, this.remainingMs,
      {this.sessionCount = 0});
  final String role;
  final bool active;
  final String? mode;
  final int remainingMs, sessionCount;
  factory KnowledgeSharePresence.parse(Object? raw) {
    if (raw is! Map || raw['ttlMs'] != 45000 || raw['peer'] is! Map) {
      throw const FormatException('Invalid presence');
    }
    final peer = raw['peer'] as Map;
    final role = peer['role'],
        active = peer['active'],
        mode = peer['mode'],
        remaining = peer['remainingMs'],
        count = peer['sessionCount'];
    if (!const ['owner', 'recipient'].contains(role) || active is! bool) {
      throw const FormatException('Invalid peer');
    }
    if (active) {
      if ((peer.length != 4 && peer.length != 5) ||
          (peer.length == 5 && (count is! int || count < 1 || count > 8)) ||
          !const ['viewing', 'editing'].contains(mode) ||
          remaining is! int ||
          remaining < 1 ||
          remaining > 45000) {
        throw const FormatException('Invalid signal');
      }
    } else if (peer.length != 2 || mode != null || remaining != null) {
      throw const FormatException('Invalid inactive signal');
    }
    return KnowledgeSharePresence(
        role as String, active, mode as String?, remaining as int? ?? 0,
        sessionCount: active ? (count as int? ?? 1) : 0);
  }
}
