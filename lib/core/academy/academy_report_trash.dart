import 'academy_report_archive.dart';

class AcademyReportTrashEntry {
  final String id, digest, snapshotDigest, reason, removedBy;
  final int days, removedAtMs, purgeEligibleAtMs, createdAtMs;
  final bool partial, purgePending;
  final String? requestedBy;
  final int? expiresAtMs;
  const AcademyReportTrashEntry._(
      this.id,
      this.digest,
      this.snapshotDigest,
      this.reason,
      this.removedBy,
      this.days,
      this.removedAtMs,
      this.purgeEligibleAtMs,
      this.createdAtMs,
      this.partial,
      this.purgePending,
      this.requestedBy,
      this.expiresAtMs);
  static bool hash(Object? v) =>
      v is String && RegExp(r'^[a-f0-9]{64}$').hasMatch(v);
  static AcademyReportTrashEntry parse(Map r, String inst, int days) {
    final p = r['purge'];
    if (r['schema'] != 1 ||
        r['institutionId'] != inst ||
        r['days'] != days ||
        !AcademyReportArchiveEntry.validId(r['id']) ||
        !hash(r['digest']) ||
        !hash(r['snapshotDigest']) ||
        r['reason'] is! String ||
        r['removedBy'] is! String ||
        r['removedAtMs'] is! int ||
        r['createdAtMs'] is! int ||
        r['createdAtMs'] < 0 ||
        r['removedAtMs'] < r['createdAtMs'] ||
        r['purgeEligibleAtMs'] is! int ||
        r['purgeEligibleAtMs'] != r['removedAtMs'] + 30 * 86400000 ||
        r['partial'] is! bool ||
        r['purgePending'] is! bool ||
        (p != null &&
            (p is! Map ||
                p['requestedBy'] is! String ||
                p['expiresAtMs'] is! int)) ||
        (r['purgePending'] == true && p == null)) {
      throw const FormatException('report trash');
    }
    return AcademyReportTrashEntry._(
        r['id'] as String,
        r['digest'] as String,
        r['snapshotDigest'] as String,
        r['reason'] as String,
        r['removedBy'] as String,
        days,
        r['removedAtMs'] as int,
        r['purgeEligibleAtMs'] as int,
        r['createdAtMs'] as int,
        r['partial'] as bool,
        r['purgePending'] as bool,
        p == null ? null : p['requestedBy'] as String,
        p == null ? null : p['expiresAtMs'] as int);
  }
}

class AcademyReportTrashPage {
  final List<AcademyReportTrashEntry> items;
  final String? next;
  const AcademyReportTrashPage._(this.items, this.next);
  static AcademyReportTrashPage parse(Map data, String inst, int days) {
    if (data['scope'] != 'institution_report_trash' ||
        data['institutionId'] != inst ||
        data['items'] is! List ||
        data['nextCursor'] != null &&
            !AcademyReportArchiveEntry.validId(data['nextCursor'])) {
      throw const FormatException('trash page');
    }
    final rows = (data['items'] as List)
        .map((r) => AcademyReportTrashEntry.parse(r as Map, inst, days))
        .toList();
    if (rows.length > 20 ||
        rows.map((e) => e.id).toSet().length != rows.length ||
        data['nextCursor'] != null &&
            (rows.isEmpty || rows.last.id != data['nextCursor'])) {
      throw const FormatException('trash page');
    }
    return AcademyReportTrashPage._(
        List.unmodifiable(rows), data['nextCursor'] as String?);
  }
}
