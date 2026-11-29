import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_report_schedule.dart';
import 'package:smart_horizons_academy/core/academy/academy_report_schedule_history.dart';
import 'package:smart_horizons_academy/core/academy/academy_report_scheduler_monitor.dart';

void main() {
  Map<String, dynamic> envelope(Map<String, dynamic> body) => {
        'scope': 'institution_report_schedule',
        'institutionId': 'instA',
        'days': 30,
        ...body
      };
  final policy = {
    'institutionId': 'instA',
    'days': 30,
    'revision': 1,
    'enabled': true,
    'intervalDays': 7,
    'retentionDays': 90,
    'failures': 0,
    'lastRunMs': null,
    'nextRunMs': 1800000000000,
    'lastStatus': 'never',
    'lastSnapshotId': null,
    'configuredBy': 'root',
    'reason': 'Approved schedule settings'
  };
  test('schedule parser validates policy scope and due state', () {
    final p =
        AcademyReportSchedule.parse(envelope({'policy': policy}), 'instA', 30);
    expect(p.enabled, true);
    expect(p.intervalDays, 7);
    expect(
        () => AcademyReportSchedule.parse(
            envelope({'policy': policy}), 'instB', 30),
        throwsFormatException);
    expect(
        () => AcademyReportSchedule.parse(
            envelope({
              'policy': {...policy, 'nextRunMs': null}
            }),
            'instA',
            30),
        throwsFormatException);
  });
  test('optional fixed UTC clock accepts legacy null and valid minute', () {
    expect(
        AcademyReportSchedule.parse(envelope({'policy': policy}), 'instA', 30)
            .minuteOfDayUtc,
        isNull);
    expect(
        AcademyReportSchedule.parse(
                envelope({
                  'policy': {...policy, 'minuteOfDayUtc': 1439}
                }),
                'instA',
                30)
            .minuteOfDayUtc,
        1439);
    expect(
        () => AcademyReportSchedule.parse(
            envelope({
              'policy': {...policy, 'minuteOfDayUtc': 1440}
            }),
            'instA',
            30),
        throwsFormatException);
  });
  test('history rejects duplicate and cross-scope records', () {
    final id = 'h_${List.filled(32, 'a').join()}';
    final row = {
      'id': id,
      'institutionId': 'instA',
      'days': 30,
      'revision': 1,
      'status': 'failed',
      'atMs': 1800000000000,
      'snapshotId': null
    };
    expect(
        AcademyReportScheduleHistory.parse(
                envelope({
                  'items': [row],
                  'nextCursor': null
                }),
                'instA',
                30)
            .items
            .length,
        1);
    expect(
        () => AcademyReportScheduleHistory.parse(
            envelope({
              'items': [row, row],
              'nextCursor': null
            }),
            'instA',
            30),
        throwsFormatException);
    expect(
        () => AcademyReportScheduleHistory.parse(
            envelope({
              'items': [
                {...row, 'institutionId': 'instB'}
              ],
              'nextCursor': null
            }),
            'instA',
            30),
        throwsFormatException);
  });
  test('monitor requires consistent totals', () {
    final counts = {for (final k in AcademyReportSchedulerMonitor.keys) k: 0};
    final good = {...counts, 'scanned': 2, 'saved': 1, 'failed': 1};
    expect(
        AcademyReportSchedulerMonitor.parse(
                envelope({
                  'monitor': {'lastTickMs': 1800000000000, 'stats': good}
                }),
                'instA',
                30)
            .stats['saved'],
        1);
    expect(
        () => AcademyReportSchedulerMonitor.parse(
            envelope({
              'monitor': {
                'lastTickMs': null,
                'stats': {...good, 'saved': 2}
              }
            }),
            'instA',
            30),
        throwsFormatException);
  });
}
