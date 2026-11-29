import 'academy_report_schedule.dart';
import 'academy_report_trash.dart';

class AcademyReportPolicyRevision {
  final int revision, atMs, intervalDays, retentionDays;
  final int? sourceRevision, minuteOfDayUtc;
  final String actor, reason, action, digest;
  final bool enabled;
  const AcademyReportPolicyRevision._(
      this.revision,
      this.atMs,
      this.intervalDays,
      this.retentionDays,
      this.sourceRevision,
      this.minuteOfDayUtc,
      this.actor,
      this.reason,
      this.action,
      this.digest,
      this.enabled);
  static AcademyReportPolicyRevision parse(Map r, String inst, int days) {
    final c = r['config'], src = r['sourceRevision'];
    if (r['schema'] != 1 ||
        r['institutionId'] != inst ||
        r['days'] != days ||
        r['revision'] is! int ||
        r['revision'] < 1 ||
        r['atMs'] is! int ||
        r['atMs'] < 0 ||
        !['save', 'runNow', 'restorePolicy'].contains(r['action']) ||
        r['actor'] is! String ||
        r['reason'] is! String ||
        !AcademyReportTrashEntry.hash(r['digest']) ||
        (r['action'] == 'restorePolicy'
            ? (src is! int || src < 1 || src >= r['revision'])
            : src != null) ||
        c is! Map ||
        c['enabled'] is! bool ||
        !AcademyReportSchedule.intervals.contains(c['intervalDays']) ||
        !AcademyReportSchedule.retentionOptions.contains(c['retentionDays']) ||
        (c['minuteOfDayUtc'] != null &&
            (c['minuteOfDayUtc'] is! int ||
                c['minuteOfDayUtc'] < 0 ||
                c['minuteOfDayUtc'] >= 1440))) {
      throw const FormatException('report policy revision');
    }
    return AcademyReportPolicyRevision._(
        r['revision'] as int,
        r['atMs'] as int,
        c['intervalDays'] as int,
        c['retentionDays'] as int,
        src as int?,
        c['minuteOfDayUtc'] as int?,
        r['actor'] as String,
        r['reason'] as String,
        r['action'] as String,
        r['digest'] as String,
        c['enabled'] as bool);
  }
}

class AcademyReportPolicyRevisionPage {
  final List<AcademyReportPolicyRevision> items;
  final int? next;
  const AcademyReportPolicyRevisionPage._(this.items, this.next);
  static AcademyReportPolicyRevisionPage parse(Map d, String inst, int days) {
    if (d['scope'] != 'institution_report_schedule' ||
        d['institutionId'] != inst ||
        d['days'] != days ||
        d['items'] is! List ||
        (d['nextCursor'] != null &&
            (d['nextCursor'] is! int || d['nextCursor'] < 1))) {
      throw const FormatException('policy revision page');
    }
    final rows = (d['items'] as List)
        .map((r) => AcademyReportPolicyRevision.parse(r as Map, inst, days))
        .toList();
    if (rows.length > 20 ||
        rows.map((r) => r.revision).toSet().length != rows.length ||
        d['nextCursor'] != null &&
            (rows.isEmpty || rows.last.revision != d['nextCursor'])) {
      throw const FormatException('policy revision page');
    }
    for (var i = 1; i < rows.length; i++) {
      if (rows[i].revision >= rows[i - 1].revision) {
        throw const FormatException('policy revision order');
      }
    }
    return AcademyReportPolicyRevisionPage._(
        List.unmodifiable(rows), d['nextCursor'] as int?);
  }
}
