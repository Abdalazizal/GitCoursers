/// Metadata-only, exact one-use grant. Never returns backed-up policy content.
class PolicyRestoreDelegation {
  const PolicyRestoreDelegation(this.revision, this.status, this.backupId,
      this.approval, this.expiresAtMs, this.resolvedAtMs);
  final int revision;
  final String status;
  final String? backupId, approval;
  final int? expiresAtMs, resolvedAtMs;
  static const statuses = {
    'missing',
    'active',
    'expired',
    'not_yet_active',
    'revoked',
    'consumed'
  };
  static bool _hash(Object? v) =>
      v is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(v);
  static bool _time(Object? v) => v is int && v > 0 && v < 9007199254740991;
  factory PolicyRestoreDelegation.parse(Map raw) {
    final r = raw['revision'],
        s = raw['status'],
        id = raw['backupId'],
        a = raw['approval'],
        e = raw['expiresAtMs'],
        x = raw['resolvedAtMs'];
    if (raw['scope'] != 'restore_exact_policy_bundle' ||
        r is! int ||
        r < 0 ||
        r >= 9007199254740991 ||
        s is! String ||
        !statuses.contains(s)) {
      throw const FormatException('Invalid restore grant');
    }
    if (s == 'missing'
        ? (r != 0 || id != null || a != null || e != null || x != null)
        : (r < 1 ||
            !_hash(id) ||
            !_hash(a) ||
            !_time(e) ||
            ((s == 'consumed' || s == 'revoked') ? !_time(x) : x != null))) {
      throw const FormatException('Invalid restore grant fields');
    }
    if (s == 'consumed' && (x as int) >= (e as int)) {
      throw const FormatException('Invalid restore grant time');
    }
    return PolicyRestoreDelegation(
        r, s, id as String?, a as String?, e as int?, x as int?);
  }
  String get label => switch (status) {
        'active' => 'نشط وقت الفحص',
        'consumed' => 'منفذ ومستهلك',
        'revoked' => 'ملغى',
        'expired' => 'منتهي',
        'not_yet_active' => 'لم يبدأ',
        _ => 'لا يوجد تفويض'
      };
  Map<String, dynamic> execution(String institution) {
    if (status != 'active' || approval == null) {
      throw StateError('Inactive restore delegation');
    }
    return {
      'institutionId': institution,
      'expectedRevision': revision,
      'approval': approval
    };
  }
}
