/// Strict response parsing for the scoped backup delegation APIs.
const backupGrantStatuses = {
  'active',
  'revoked',
  'expired',
  'not_yet_active',
  'missing'
};
String backupGrantLabel(String value) => switch (value) {
      'active' => 'نشط وقت الفحص',
      'revoked' => 'مبطل',
      'expired' => 'منتهي',
      'not_yet_active' => 'لم يبدأ',
      'missing' => 'لا يوجد تفويض',
      _ => 'غير معروف',
    };
int _integer(Object? value, {int minimum = 0}) {
  if (value is! int || value < minimum || value > 9007199254740991) {
    throw const FormatException('grant integer');
  }
  return value;
}

String _uid(Object? value) {
  if (value is! String ||
      !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(value) ||
      RegExp(r'^__.*__$').hasMatch(value)) {
    throw const FormatException('grant uid');
  }
  return value;
}

String _status(Object? value, {bool own = false}) {
  if (value is! String ||
      !backupGrantStatuses.contains(value) ||
      (!own && value == 'missing')) {
    throw const FormatException('grant status');
  }
  return value;
}

class BackupGrantRow {
  const BackupGrantRow(
      this.uid, this.revision, this.status, this.issuedAtMs, this.expiresAtMs);
  final String uid, status;
  final int revision, issuedAtMs, expiresAtMs;
  factory BackupGrantRow.parse(Map data, int observed) {
    final row = BackupGrantRow(
        _uid(data['uid']),
        _integer(data['revision'], minimum: 1),
        _status(data['status']),
        _integer(data['issuedAtMs'], minimum: 1),
        _integer(data['expiresAtMs'], minimum: 1));
    if (row.expiresAtMs < row.issuedAtMs ||
        row.expiresAtMs - row.issuedAtMs > 30 * 86400000) {
      throw const FormatException('grant duration');
    }
    final expected = row.expiresAtMs == row.issuedAtMs
        ? 'revoked'
        : observed < row.issuedAtMs
            ? 'not_yet_active'
            : observed >= row.expiresAtMs
                ? 'expired'
                : 'active';
    if (row.status != expected) {
      throw const FormatException('grant inconsistent status');
    }
    return row;
  }
}

class BackupGrantPage {
  const BackupGrantPage(this.rows, this.next, this.observedAtMs);
  final List<BackupGrantRow> rows;
  final String? next;
  final int observedAtMs;
  factory BackupGrantPage.parse(Map data, String institution, String? after) {
    if (data['scope'] != 'backup_write_grant_directory' ||
        data['institutionId'] != institution ||
        data['items'] is! List) {
      throw const FormatException('grant scope');
    }
    final observed = _integer(data['observedAtMs'], minimum: 1),
        items = data['items'] as List;
    if (items.length > 25) throw const FormatException('grant page');
    final rows = <BackupGrantRow>[];
    var previous = after;
    for (final item in items) {
      final row = BackupGrantRow.parse(item as Map, observed);
      if (previous != null && row.uid.compareTo(previous) <= 0) {
        throw const FormatException('grant cursor');
      }
      rows.add(row);
      previous = row.uid;
    }
    final next = data['nextCursor'] == null ? null : _uid(data['nextCursor']);
    if (next != null && (rows.length != 25 || next != rows.last.uid)) {
      throw const FormatException('grant next cursor');
    }
    return BackupGrantPage(List.unmodifiable(rows), next, observed);
  }
}

class OwnBackupGrant {
  const OwnBackupGrant(
      this.status, this.revision, this.observedAtMs, this.expiresAtMs);
  final String status;
  final int revision, observedAtMs;
  final int? expiresAtMs;
  factory OwnBackupGrant.parse(Map data, String institution, String uid) {
    if (data['scope'] != 'own_backup_write_grant' ||
        data['institutionId'] != institution ||
        data['uid'] != uid) {
      throw const FormatException('grant scope');
    }
    final s = _status(data['status'], own: true),
        rev = _integer(data['revision']),
        observed = _integer(data['observedAtMs'], minimum: 1),
        expires = data['expiresAtMs'] == null
            ? null
            : _integer(data['expiresAtMs'], minimum: 1);
    if (s == 'missing'
        ? (rev != 0 || expires != null)
        : (rev < 1 || expires == null)) {
      throw const FormatException('grant missing');
    }
    if ((s == 'active' && expires! <= observed) ||
        (s == 'expired' && expires! > observed)) {
      throw const FormatException('grant expiry');
    }
    return OwnBackupGrant(s, rev, observed, expires);
  }
}
