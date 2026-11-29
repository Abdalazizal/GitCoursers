class BackupGrantRevision {
  const BackupGrantRevision(this.revision, this.active, this.actor, this.reason,
      this.issuedAtMs, this.expiresAtMs);
  final int revision, issuedAtMs, expiresAtMs;
  final bool active;
  final String actor, reason;
  factory BackupGrantRevision.parse(Map row, String inst, String uid) {
    final rev = row['revision'],
        issued = row['issuedAtMs'],
        expires = row['expiresAtMs'],
        actor = row['actor'],
        reason = row['reason'],
        active = row['active'];
    if (row['schema'] != 1 ||
        row['scope'] != 'create_policy_backup' ||
        row['institutionId'] != inst ||
        row['uid'] != uid ||
        rev is! int ||
        rev < 1 ||
        rev > 9007199254740991 ||
        issued is! int ||
        issued < 1 ||
        expires is! int ||
        expires < issued ||
        expires - issued > 30 * 86400000 ||
        active is! bool ||
        active != (expires > issued) ||
        actor is! String ||
        actor.isEmpty ||
        actor.length > 128 ||
        reason is! String ||
        reason.trim().length < 12 ||
        reason.length > 500 ||
        row['digest'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(row['digest'] as String)) {
      throw const FormatException('grant history row');
    }
    return BackupGrantRevision(rev, active, actor, reason, issued, expires);
  }
}

class BackupGrantHistoryPage {
  const BackupGrantHistoryPage(this.rows, this.current, this.next);
  final List<BackupGrantRevision> rows;
  final int current;
  final int? next;
  factory BackupGrantHistoryPage.parse(Map data, String inst, String uid,
      {int? before, int? expectedCurrent}) {
    if (data['scope'] != 'backup_write_grant_history' ||
        data['institutionId'] != inst ||
        data['uid'] != uid ||
        data['items'] is! List) {
      throw const FormatException('grant history scope');
    }
    final current = data['currentRevision'],
        items = data['items'] as List,
        next = data['nextCursor'];
    if (current is! int ||
        current < 0 ||
        current > 9007199254740991 ||
        expectedCurrent != null && current != expectedCurrent ||
        items.length > 25 ||
        next != null && next is! int) {
      throw const FormatException('grant history page changed');
    }
    final rows = <BackupGrantRevision>[];
    var previous = before ?? current + 1;
    for (final item in items) {
      final row = BackupGrantRevision.parse(item as Map, inst, uid);
      if (row.revision >= previous || row.revision > current) {
        throw const FormatException('grant history order');
      }
      rows.add(row);
      previous = row.revision;
    }
    final first = before == null || before > current ? current : before - 1;
    final count = first > 25 ? 25 : first;
    if (count < 0 ||
        rows.length != count ||
        List.generate(rows.length, (i) => rows[i].revision == first - i)
            .contains(false) ||
        (next != null) != (first > 25)) {
      throw const FormatException('grant history gap');
    }
    if (next != null && (rows.length != 25 || next != rows.last.revision)) {
      throw const FormatException('grant history cursor');
    }
    return BackupGrantHistoryPage(
        List.unmodifiable(rows), current, next as int?);
  }
}
