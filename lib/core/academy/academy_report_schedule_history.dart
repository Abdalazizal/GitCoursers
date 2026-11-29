import 'academy_report_archive.dart';

class AcademyReportScheduleRun {
  final String id, status;
  final int atMs, revision;
  final String? snapshotId;
  const AcademyReportScheduleRun._(
      this.id, this.status, this.atMs, this.revision, this.snapshotId);
  static bool validId(Object? id) =>
      id is String && RegExp(r'^h_[0-9a-f]{32}$').hasMatch(id);
  static AcademyReportScheduleRun parse(Map r, String inst, int days) {
    if (!validId(r['id']) ||
        r['institutionId'] != inst ||
        r['days'] != days ||
        !['saved', 'partial', 'failed'].contains(r['status']) ||
        r['atMs'] is! int ||
        r['atMs'] < 0 ||
        r['revision'] is! int ||
        r['revision'] < 1 ||
        (r['status'] == 'failed'
            ? r['snapshotId'] != null
            : !AcademyReportArchiveEntry.validId(r['snapshotId']))) {
      throw const FormatException('schedule history');
    }
    return AcademyReportScheduleRun._(r['id'] as String, r['status'] as String,
        r['atMs'] as int, r['revision'] as int, r['snapshotId'] as String?);
  }
}

class AcademyReportScheduleHistory {
  final List<AcademyReportScheduleRun> items;
  final String? next;
  const AcademyReportScheduleHistory._(this.items, this.next);
  static AcademyReportScheduleHistory parse(Map data, String inst, int days) {
    if (data['scope'] != 'institution_report_schedule' ||
        data['institutionId'] != inst ||
        data['days'] != days ||
        data['items'] is! List ||
        data['nextCursor'] != null &&
            !AcademyReportScheduleRun.validId(data['nextCursor'])) {
      throw const FormatException('schedule history page');
    }
    final rows = (data['items'] as List)
        .map((r) => AcademyReportScheduleRun.parse(r as Map, inst, days))
        .toList();
    if (rows.length > 20 ||
        rows.map((r) => r.id).toSet().length != rows.length ||
        data['nextCursor'] != null &&
            (rows.isEmpty || rows.last.id != data['nextCursor'])) {
      throw const FormatException('schedule history page');
    }
    return AcademyReportScheduleHistory._(
        List.unmodifiable(rows), data['nextCursor'] as String?);
  }
}
