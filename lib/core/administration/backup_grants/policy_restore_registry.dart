import 'policy_restore_delegation.dart';

abstract final class PolicyRestoreRegistry {
  static bool exact(Map value, Set<String> keys) =>
      value.length == keys.length && keys.every(value.containsKey);
  static String identifier(Object? value) {
    if (value is! String ||
        !RegExp(r'^[A-Za-z0-9_-]{1,128}$').hasMatch(value) ||
        RegExp(r'^__.*__$').hasMatch(value)) {
      throw const FormatException('Invalid identifier');
    }
    return value;
  }

  static int time(Object? value) {
    if (value is! int || value <= 0 || value >= 9007199254740991) {
      throw const FormatException('Invalid time');
    }
    return value;
  }

  static int revision(Object? value) {
    if (value is! int || value < 1 || value >= 9007199254740991) {
      throw const FormatException('Invalid revision');
    }
    return value;
  }

  static String hash(Object? value) {
    if (value is! String || !RegExp(r'^[0-9a-f]{64}$').hasMatch(value)) {
      throw const FormatException('Invalid fingerprint');
    }
    return value;
  }

  static String? cursor(Object? value, List<String> ids) {
    if (value == null) return null;
    if (value is! String || ids.length != 20 || ids.last != value) {
      throw const FormatException('Invalid cursor');
    }
    return value;
  }
}

class PolicyRestoreDirectoryRow {
  const PolicyRestoreDirectoryRow(this.uid, this.backupId, this.status,
      this.revision, this.issuedAt, this.expiresAt, this.resolvedAt);
  final String uid, backupId, status;
  final int revision, issuedAt, expiresAt;
  final int? resolvedAt;
  String get label => PolicyRestoreDelegation(
          revision, status, backupId, null, expiresAt, resolvedAt)
      .label;
  factory PolicyRestoreDirectoryRow.parse(Map raw) {
    if (!PolicyRestoreRegistry.exact(raw, {
          'uid',
          'scope',
          'revision',
          'status',
          'backupId',
          'issuedAtMs',
          'expiresAtMs',
          'resolvedAtMs'
        }) ||
        raw['scope'] != 'restore_exact_policy_bundle') {
      throw const FormatException('Directory row');
    }
    final status = raw['status'];
    if (status is! String ||
        !PolicyRestoreDelegation.statuses.contains(status) ||
        status == 'missing') {
      throw const FormatException('Directory status');
    }
    final issued = PolicyRestoreRegistry.time(raw['issuedAtMs']),
        expires = PolicyRestoreRegistry.time(raw['expiresAtMs']),
        resolved = raw['resolvedAtMs'] == null
            ? null
            : PolicyRestoreRegistry.time(raw['resolvedAtMs']);
    if (expires <= issued ||
        expires - issued > 3600000 ||
        (resolved != null) != const {'consumed', 'revoked'}.contains(status) ||
        resolved != null && resolved < issued ||
        status == 'consumed' && resolved! >= expires) {
      throw const FormatException('Directory timing');
    }
    return PolicyRestoreDirectoryRow(
        PolicyRestoreRegistry.identifier(raw['uid']),
        PolicyRestoreRegistry.hash(raw['backupId']),
        status,
        PolicyRestoreRegistry.revision(raw['revision']),
        issued,
        expires,
        resolved);
  }
}

class PolicyRestoreDirectoryPage {
  const PolicyRestoreDirectoryPage(this.items, this.next, this.observedAt);
  final List<PolicyRestoreDirectoryRow> items;
  final String? next;
  final int observedAt;
  factory PolicyRestoreDirectoryPage.parse(
      Map raw, String institution, String? after) {
    if (!PolicyRestoreRegistry.exact(raw, {
          'scope',
          'institutionId',
          'observedAtMs',
          'items',
          'nextCursor'
        }) ||
        raw['scope'] != 'institution_policy_restore_directory_v1' ||
        raw['institutionId'] != institution ||
        raw['items'] is! List ||
        (raw['items'] as List).length > 20) {
      throw const FormatException('Directory page');
    }
    final items = <PolicyRestoreDirectoryRow>[];
    var last = after;
    final observed = PolicyRestoreRegistry.time(raw['observedAtMs']);
    for (final x in raw['items'] as List) {
      if (x is! Map) throw const FormatException('Directory row');
      final row = PolicyRestoreDirectoryRow.parse(x);
      if (last != null && row.uid.compareTo(last) <= 0) {
        throw const FormatException('Directory order');
      }
      if (row.resolvedAt == null) {
        final expected = observed < row.issuedAt
            ? 'not_yet_active'
            : observed >= row.expiresAt
                ? 'expired'
                : 'active';
        if (row.status != expected) {
          throw const FormatException('Directory status');
        }
      }
      last = row.uid;
      items.add(row);
    }
    return PolicyRestoreDirectoryPage(
        List.unmodifiable(items),
        PolicyRestoreRegistry.cursor(
            raw['nextCursor'], items.map((r) => r.uid).toList()),
        observed);
  }
}

class PolicyRestoreEvent {
  const PolicyRestoreEvent(
      this.id,
      this.revision,
      this.event,
      this.backupId,
      this.issuedAt,
      this.expiresAt,
      this.resolvedAt,
      this.issuedBy,
      this.resolvedBy,
      this.reason);
  final String id, event, backupId;
  final int revision, issuedAt, expiresAt;
  final int? resolvedAt;
  final String? issuedBy, resolvedBy, reason;
  String get label => switch (event) {
        'issued' => 'إصدار',
        'revoked' => 'إلغاء',
        _ => 'تنفيذ واستهلاك'
      };
  factory PolicyRestoreEvent.parse(Map raw, bool own) {
    if (!PolicyRestoreRegistry.exact(raw, {
      'id',
      'revision',
      'event',
      'backupId',
      'issuedAtMs',
      'expiresAtMs',
      'resolvedAtMs',
      if (!own) ...{'issuedBy', 'resolvedBy', 'reason'}
    })) {
      throw const FormatException('Event fields');
    }
    final event = raw['event'],
        r = PolicyRestoreRegistry.revision(raw['revision']);
    if (event is! String ||
        !const {'issued', 'revoked', 'consumed'}.contains(event) ||
        raw['id'] != '$r-$event') {
      throw const FormatException('Event identity');
    }
    final i = PolicyRestoreRegistry.time(raw['issuedAtMs']),
        e = PolicyRestoreRegistry.time(raw['expiresAtMs']),
        x = raw['resolvedAtMs'] == null
            ? null
            : PolicyRestoreRegistry.time(raw['resolvedAtMs']);
    if (e <= i ||
        e - i > 3600000 ||
        (event == 'issued') != (x == null) ||
        x != null && x < i ||
        event == 'consumed' && x! >= e) {
      throw const FormatException('Event timing');
    }
    final reason = own ? null : raw['reason'];
    if (!own &&
        (reason is! String ||
            reason.trim().length < 12 ||
            reason.length > 500)) {
      throw const FormatException('Event reason');
    }
    if (!own && (event == 'issued') != (raw['resolvedBy'] == null)) {
      throw const FormatException('Event actor');
    }
    return PolicyRestoreEvent(
        '$r-$event',
        r,
        event,
        PolicyRestoreRegistry.hash(raw['backupId']),
        i,
        e,
        x,
        own ? null : PolicyRestoreRegistry.identifier(raw['issuedBy']),
        own || raw['resolvedBy'] == null
            ? null
            : PolicyRestoreRegistry.identifier(raw['resolvedBy']),
        reason as String?);
  }
}

class PolicyRestoreHistoryPage {
  const PolicyRestoreHistoryPage(this.items, this.next);
  final List<PolicyRestoreEvent> items;
  final String? next;
  factory PolicyRestoreHistoryPage.parse(
      Map raw, String institution, String uid, bool own, String? after) {
    if (!PolicyRestoreRegistry.exact(raw, {
          'scope',
          'institutionId',
          'uid',
          'own',
          'observedAtMs',
          'items',
          'nextCursor'
        }) ||
        raw['scope'] != 'institution_policy_restore_history_v1' ||
        raw['institutionId'] != institution ||
        raw['uid'] != uid ||
        raw['own'] != own ||
        raw['items'] is! List ||
        (raw['items'] as List).length > 20) {
      throw const FormatException('History page');
    }
    PolicyRestoreRegistry.time(raw['observedAtMs']);
    final items = <PolicyRestoreEvent>[];
    var last = after;
    var revision = after == null ? null : int.tryParse(after.split('-').first);
    if (after != null && revision == null) {
      throw const FormatException('History cursor');
    }
    for (final x in raw['items'] as List) {
      if (x is! Map) throw const FormatException('Event');
      final row = PolicyRestoreEvent.parse(x, own);
      if (revision != null &&
          (row.revision > revision ||
              row.revision == revision && row.id.compareTo(last!) >= 0)) {
        throw const FormatException('History order');
      }
      revision = row.revision;
      last = row.id;
      items.add(row);
    }
    return PolicyRestoreHistoryPage(
        List.unmodifiable(items),
        PolicyRestoreRegistry.cursor(
            raw['nextCursor'], items.map((r) => r.id).toList()));
  }
}
