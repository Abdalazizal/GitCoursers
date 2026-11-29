import 'academy_enterprise_report.dart';

class AcademyReportArchiveEntry {
  final String id, reason, digest;
  final int days, createdAtMs, toMs;
  final bool partial;
  const AcademyReportArchiveEntry._(this.id, this.reason, this.digest,
      this.days, this.createdAtMs, this.toMs, this.partial);
  static bool validId(Object? id) =>
      id is String && RegExp(r'^r_[0-9a-f]{32}$').hasMatch(id);
  static AcademyReportArchiveEntry parse(Map raw, int days) {
    if (!validId(raw['id']) ||
        raw['reason'] is! String ||
        raw['digest'] is! String ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(raw['digest'] as String) ||
        raw['days'] != days ||
        raw['createdAtMs'] is! int ||
        raw['toMs'] is! int ||
        raw['toMs'] < 0 ||
        raw['createdAtMs'] < raw['toMs'] ||
        raw['partial'] is! bool) {
      throw const FormatException('archive entry');
    }
    return AcademyReportArchiveEntry._(
        raw['id'] as String,
        raw['reason'] as String,
        raw['digest'] as String,
        days,
        raw['createdAtMs'] as int,
        raw['toMs'] as int,
        raw['partial'] as bool);
  }
}

class AcademyReportArchiveSnapshot {
  final AcademyReportArchiveEntry entry;
  final AcademyEnterpriseReport report;
  const AcademyReportArchiveSnapshot._(this.entry, this.report);
  static AcademyReportArchiveSnapshot parse(
      Map<String, dynamic> data, String inst, int days,
      {bool delegated = false}) {
    final s = data['snapshot'];
    if (data['scope'] !=
            (delegated
                ? 'institution_delegated_report_archive'
                : 'institution_enterprise_report_archive') ||
        data['institutionId'] != inst ||
        s is! Map ||
        s['schema'] != 1 ||
        s['institutionId'] != inst ||
        s['report'] is! Map) {
      throw const FormatException('archive snapshot');
    }
    final report = AcademyEnterpriseReport.parse(
        Map<String, dynamic>.from(s['report'] as Map), inst, days);
    final entry = AcademyReportArchiveEntry.parse(
        {...s, 'partial': report.partial, 'toMs': report.toMs}, days);
    return AcademyReportArchiveSnapshot._(entry, report);
  }
}
