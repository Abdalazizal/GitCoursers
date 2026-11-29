import 'academy_report_archive.dart';

class AcademyReportRetentionItem {
  final String id, digest;
  final int createdAtMs;
  const AcademyReportRetentionItem._(this.id, this.digest, this.createdAtMs);
}

class AcademyReportRetentionPlan {
  final String digest;
  final String? protectedId;
  final int cutoffMs, revision;
  final bool more;
  final List<AcademyReportRetentionItem> items;
  const AcademyReportRetentionPlan._(this.digest, this.protectedId,
      this.cutoffMs, this.revision, this.more, this.items);
  static bool validDigest(Object? v) =>
      v is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(v);
  static AcademyReportRetentionPlan parse(Map data, String inst, int days) {
    final p = data['plan'];
    if (data['scope'] != 'institution_report_retention' ||
        data['institutionId'] != inst ||
        data['days'] != days ||
        p is! Map ||
        p['institutionId'] != inst ||
        p['days'] != days ||
        !validDigest(p['digest']) ||
        p['cutoffMs'] is! int ||
        p['cutoffMs'] < 0 ||
        p['revision'] is! int ||
        p['revision'] < 1 ||
        p['more'] is! bool ||
        p['items'] is! List ||
        p['protectedId'] != null &&
            !AcademyReportArchiveEntry.validId(p['protectedId'])) {
      throw const FormatException('retention plan');
    }
    final rows = <AcademyReportRetentionItem>[];
    for (final raw in p['items'] as List) {
      if (raw is! Map ||
          !AcademyReportArchiveEntry.validId(raw['id']) ||
          raw['id'] == p['protectedId'] ||
          !validDigest(raw['digest']) ||
          raw['createdAtMs'] is! int ||
          raw['createdAtMs'] < 0 ||
          raw['createdAtMs'] > p['cutoffMs']) {
        throw const FormatException('retention item');
      }
      rows.add(AcademyReportRetentionItem._(raw['id'] as String,
          raw['digest'] as String, raw['createdAtMs'] as int));
    }
    if (rows.length > 20 ||
        rows.map((r) => r.id).toSet().length != rows.length) {
      throw const FormatException('retention items');
    }
    return AcademyReportRetentionPlan._(
        p['digest'] as String,
        p['protectedId'] as String?,
        p['cutoffMs'] as int,
        p['revision'] as int,
        p['more'] as bool,
        List.unmodifiable(rows));
  }
}
