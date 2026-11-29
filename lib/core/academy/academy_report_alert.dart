import 'academy_report_schedule_history.dart';
import 'academy_report_trash.dart';

class AcademyReportAlert {
  final AcademyReportScheduleRun run;
  final String digest;
  final bool acknowledged;
  final String? actor, reason;
  const AcademyReportAlert._(
      this.run, this.digest, this.acknowledged, this.actor, this.reason);
  static AcademyReportAlert parse(Map r, String inst, int days) {
    final run = AcademyReportScheduleRun.parse(r, inst, days), ack = r['ack'];
    if (r['schema'] != 1 ||
        !['partial', 'failed'].contains(run.status) ||
        !AcademyReportTrashEntry.hash(r['digest']) ||
        r['acknowledged'] is! bool ||
        (r['acknowledged'] == true
            ? (ack is! Map ||
                ack['actor'] is! String ||
                ack['reason'] is! String ||
                ack['atMs'] is! int ||
                ack['atMs'] < run.atMs)
            : ack != null)) {
      throw const FormatException('schedule alert');
    }
    return AcademyReportAlert._(
        run,
        r['digest'] as String,
        r['acknowledged'] as bool,
        ack == null ? null : ack['actor'] as String,
        ack == null ? null : ack['reason'] as String);
  }
}

class AcademyReportAlertPage {
  final List<AcademyReportAlert> items;
  final String? next;
  const AcademyReportAlertPage._(this.items, this.next);
  static AcademyReportAlertPage parse(
      Map data, String inst, int days, bool unread) {
    if (data['scope'] != 'institution_report_alerts' ||
        data['institutionId'] != inst ||
        data['days'] != days ||
        data['items'] is! List ||
        data['nextCursor'] != null &&
            !AcademyReportScheduleRun.validId(data['nextCursor'])) {
      throw const FormatException('alert page');
    }
    final rows = (data['items'] as List)
        .map((r) => AcademyReportAlert.parse(r as Map, inst, days))
        .toList();
    if (rows.length > 20 ||
        rows.map((e) => e.run.id).toSet().length != rows.length ||
        unread && rows.any((e) => e.acknowledged) ||
        data['nextCursor'] != null &&
            (rows.isEmpty || rows.last.run.id != data['nextCursor'])) {
      throw const FormatException('alert page');
    }
    return AcademyReportAlertPage._(
        List.unmodifiable(rows), data['nextCursor'] as String?);
  }
}
