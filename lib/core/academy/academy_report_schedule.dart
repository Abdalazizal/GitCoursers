class AcademyReportSchedule {
  final int days, revision, intervalDays, retentionDays, failures;
  final bool enabled;
  final int? nextRunMs, lastRunMs, minuteOfDayUtc;
  final String lastStatus;
  final String? lastSnapshotId, configuredBy, reason;
  const AcademyReportSchedule._(
      this.days,
      this.revision,
      this.intervalDays,
      this.retentionDays,
      this.failures,
      this.enabled,
      this.nextRunMs,
      this.lastRunMs,
      this.lastStatus,
      this.lastSnapshotId,
      this.configuredBy,
      this.reason,
      this.minuteOfDayUtc);
  static const intervals = [1, 7, 30];
  static const retentionOptions = [0, 30, 90, 180, 365, 730, 3650];
  static AcademyReportSchedule parse(
      Map<String, dynamic> data, String institution, int days) {
    final p = data['policy'];
    if (data['scope'] != 'institution_report_schedule' ||
        data['institutionId'] != institution ||
        data['days'] != days ||
        p is! Map ||
        p['institutionId'] != institution ||
        p['days'] != days ||
        p['revision'] is! int ||
        p['revision'] < 0 ||
        !intervals.contains(p['intervalDays']) ||
        !retentionOptions.contains(p['retentionDays']) ||
        p['enabled'] is! bool ||
        p['failures'] is! int ||
        p['failures'] < 0 ||
        !['never', 'running', 'saved', 'partial', 'failed']
            .contains(p['lastStatus']) ||
        !_time(p['lastRunMs']) ||
        !_time(p['nextRunMs']) ||
        (p['enabled'] == true) != (p['nextRunMs'] != null) ||
        !_string(p['lastSnapshotId']) ||
        !_string(p['configuredBy']) ||
        !_string(p['reason']) ||
        (p['minuteOfDayUtc'] != null &&
            (p['minuteOfDayUtc'] is! int ||
                p['minuteOfDayUtc'] < 0 ||
                p['minuteOfDayUtc'] >= 1440))) {
      throw const FormatException('report schedule');
    }
    return AcademyReportSchedule._(
        days,
        p['revision'] as int,
        p['intervalDays'] as int,
        p['retentionDays'] as int,
        p['failures'] as int,
        p['enabled'] as bool,
        p['nextRunMs'] as int?,
        p['lastRunMs'] as int?,
        p['lastStatus'] as String,
        p['lastSnapshotId'] as String?,
        p['configuredBy'] as String?,
        p['reason'] as String?,
        p['minuteOfDayUtc'] as int?);
  }

  static bool _time(Object? v) => v == null || v is int && v >= 0;
  static bool _string(Object? v) => v == null || v is String;
  static String statusLabel(String status) =>
      const {
        'never': 'لم يعمل بعد',
        'running': 'محجوز للتشغيل',
        'saved': 'حُفظ التقرير',
        'partial': 'حُفظ تقرير جزئي',
        'failed': 'تعذر التشغيل'
      }[status] ??
      'غير معروف';
  static String timeLabel(int? ms) => ms == null
      ? '—'
      : DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true).toIso8601String();
}
