import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_urgency.dart';

Map<String, dynamic> exam(String title, DateTime startUtc) => {
      'id': 'exam-${title.hashCode}',
      'schemaVersion': 1,
      'title': title,
      'type': 'exam',
      'status': 'planned',
      'startUtc': startUtc.toIso8601String(),
      'endUtc': startUtc.add(const Duration(hours: 2)).toIso8601String(),
      'untilUtc': null,
      'repeat': 'none',
      'fixedOffsetMinutes': 0,
      'archived': false,
    };

void main() {
  // Times at 12:00 UTC keep local calendar days stable across time zones.
  final now = DateTime.utc(2026, 11, 16, 12);
  final tasks = <Map<String, dynamic>>[
    {
      'id': 'late',
      'nodeId': 'lesson-a',
      'title': 'متأخرة',
      'date': '2026-11-14',
      'minutes': 30,
      'done': false
    },
    {
      'id': 'before',
      'nodeId': 'lesson-b',
      'title': 'قبل الاختبار',
      'date': '2026-11-18',
      'minutes': 30,
      'done': false
    },
    {
      'id': 'after',
      'nodeId': 'lesson-c',
      'title': 'بعد الاختبار',
      'date': '2026-11-22',
      'minutes': 30,
      'done': false
    },
    {
      'id': 'finished',
      'nodeId': 'lesson-d',
      'title': 'منجزة',
      'date': '2026-11-17',
      'minutes': 30,
      'done': true
    },
  ];

  test('exams are found within seven days and finished exams are ignored', () {
    final events = [
      exam('اختبار الفيزياء', DateTime.utc(2026, 11, 18, 12)),
      exam('اختبار بعيد', DateTime.utc(2026, 12, 20, 12)),
    ];
    final found = HomeUrgency.upcomingExams(events, now);
    expect(found.map((e) => e['title']), ['اختبار الفيزياء']);
  });

  test('tasks due before a near exam are escalated and listed first', () {
    final events = [exam('اختبار الفيزياء', DateTime.utc(2026, 11, 18, 12))];
    final exams = HomeUrgency.upcomingExams(events, now);
    final escalated = HomeUrgency.escalate(tasks, exams, now);
    expect(escalated.map((t) => t['id']), ['late', 'before', 'after']);
    expect(escalated[0]['escalatedBy'], 'اختبار الفيزياء');
    expect(escalated[0]['daysToExam'], 2);
    expect(escalated[1]['escalatedBy'], 'اختبار الفيزياء');
    expect(escalated[2].containsKey('escalatedBy'), isFalse);
    expect(tasks.first.containsKey('escalatedBy'), isFalse);
  });

  test('no exam in the window leaves tasks unescalated and in date order', () {
    final escalated = HomeUrgency.escalate(tasks, const [], now);
    expect(escalated.map((t) => t['id']), ['late', 'before', 'after']);
    expect(escalated.every((t) => !t.containsKey('escalatedBy')), isTrue);
  });

  test('status and subject filters combine', () {
    final subjects = <String, String?>{
      'lesson-a': 'فيزياء',
      'lesson-b': 'فيزياء',
      'lesson-c': 'كيمياء'
    };
    final escalated = HomeUrgency.escalate(tasks, const [], now);
    final overdue = HomeUrgency.filter(escalated, now: now, status: 'overdue');
    expect(overdue.map((t) => t['id']), ['late']);
    final physics = HomeUrgency.filter(escalated,
        now: now, subject: 'فيزياء', subjects: subjects);
    expect(physics.map((t) => t['id']), ['late', 'before']);
    final upcoming =
        HomeUrgency.filter(escalated, now: now, status: 'upcoming');
    expect(upcoming.map((t) => t['id']), ['before']);
    expect(() => HomeUrgency.filter(escalated, now: now, status: 'bogus'),
        throwsArgumentError);
  });

  test('escalated filter returns only rows the rule marked', () {
    final events = [exam('اختبار الفيزياء', DateTime.utc(2026, 11, 18, 12))];
    final escalated = HomeUrgency.escalate(
        tasks, HomeUrgency.upcomingExams(events, now), now);
    final rows = HomeUrgency.filter(escalated, now: now, status: 'escalated');
    expect(rows.map((t) => t['id']), ['late', 'before']);
  });

  test('period and activity-kind filters narrow by due date and origin', () {
    final rows = <Map<String, dynamic>>[
      {
        'id': 'old',
        'nodeId': 'lesson-a',
        'date': '2026-09-01',
        'done': false,
        'minutes': 30
      },
      {
        'id': 'recent',
        'nodeId': 'manual:x',
        'date': '2026-11-12',
        'done': false,
        'minutes': 30
      },
      {
        'id': 'ahead',
        'nodeId': 'lesson-b',
        'date': '2026-11-20',
        'done': false,
        'minutes': 30
      },
    ];
    final week = HomeUrgency.filter(rows, now: now, period: 'week');
    expect(week.map((t) => t['id']), ['recent', 'ahead']);
    final month = HomeUrgency.filter(rows, now: now, period: 'month');
    expect(month.map((t) => t['id']), ['recent', 'ahead']);
    final all = HomeUrgency.filter(rows, now: now);
    expect(all.length, 3);
    expect(
        HomeUrgency.filter(rows, now: now, kind: 'manual').map((t) => t['id']),
        ['recent']);
    expect(
        HomeUrgency.filter(rows, now: now, kind: 'learning')
            .map((t) => t['id']),
        ['old', 'ahead']);
    expect(() => HomeUrgency.filter(rows, now: now, period: 'year'),
        throwsArgumentError);
    expect(() => HomeUrgency.filter(rows, now: now, kind: 'x'),
        throwsArgumentError);
  });

  test(
      'overdue digest is scheduled once for 18:00 local time and skipped when nothing is overdue',
      () {
    expect(HomeUrgency.overdueCount(tasks, now), 1);
    final at = HomeUrgency.digestTime(tasks, now);
    expect(at, isNotNull);
    expect(at!.hour, HomeUrgency.digestHour);
    expect(at.isAfter(now.toLocal()), isTrue);
    expect(HomeUrgency.digestTime(const [], now), isNull);
    final done = [
      {
        'id': 'x',
        'nodeId': 'lesson-a',
        'date': '2026-11-14',
        'done': true,
        'minutes': 30
      }
    ];
    expect(HomeUrgency.digestTime(done, now), isNull);
  });

  test('done-today counts only tasks completed on the local day of now', () {
    final today = [
      {
        'id': 'x',
        'nodeId': 'a',
        'date': '2026-11-16',
        'minutes': 30,
        'done': true,
        'completedAt': DateTime.utc(2026, 11, 16, 12).toIso8601String()
      },
      {
        'id': 'y',
        'nodeId': 'b',
        'date': '2026-11-14',
        'minutes': 30,
        'done': true,
        'completedAt': DateTime.utc(2026, 11, 14, 12).toIso8601String()
      },
      {
        'id': 'z',
        'nodeId': 'c',
        'date': '2026-11-16',
        'minutes': 30,
        'done': false
      },
    ];
    expect(HomeUrgency.doneToday(today, now), 1);
    expect(HomeUrgency.doneToday(const [], now), 0);
  });
}
