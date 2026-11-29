import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_intelligence.dart';

void main() {
  final today = DateTime(2026, 11, 13, 13);
  test('overdue tasks outrank today then active lessons', () {
    final rows = HomeIntelligence.rank(tasks: [
      {
        'id': 'today',
        'title': 'اليوم',
        'date': '2026-11-13',
        'minutes': 45,
        'done': false
      },
      {
        'id': 'old',
        'title': 'متأخر',
        'date': '2026-11-10',
        'minutes': 30,
        'done': false
      },
      {
        'id': 'finished',
        'title': 'مكتمل',
        'date': '2026-11-11',
        'minutes': 20,
        'done': true
      },
    ], nodes: [
      {'id': 'lesson1', 'title': 'درس'}
    ], progress: [
      {'id': 'lesson1', 'status': 1}
    ], subjects: [
      {'subject': 'الرياضيات', 'percent': 65}
    ], now: today);
    expect(rows.first['id'], 'old');
    expect(rows[1]['id'], 'today');
    expect(rows.any((r) => r['id'] == 'finished'), false);
    expect(rows.every((r) => (r['reason'] as String).isNotEmpty), true);
  });
  test('proposed blocks never exceed the available time', () {
    final ranked = [
      {'id': 'a', 'title': 'A', 'minutes': 60},
      {'id': 'b', 'title': 'B', 'minutes': 25},
    ];
    final blocks = HomeIntelligence.sessionPlan(ranked, availableMinutes: 45);
    expect(blocks.length, 1);
    expect(blocks.single['blockMinutes'], 45);
    expect(ranked.first['minutes'], 60, reason: 'original task is not mutated');
    expect(() => HomeIntelligence.sessionPlan(ranked, availableMinutes: 0),
        throwsFormatException);
  });
  test('time input supports Arabic and Western digits', () {
    expect(HomeIntelligence.availableMinutes('لدي ٤٥ دقيقة'), 45);
    expect(HomeIntelligence.availableMinutes('لدي 2 ساعة'), 120);
    expect(HomeIntelligence.availableMinutes('نصف ساعة'), 30);
    expect(HomeIntelligence.availableMinutes('اليوم'), 60);
  });
  test('habit hints need evidence before rendering', () {
    final records = [
      for (var i = 0; i < 5; i++)
        {
          'id': '$i',
          'date': '2026-11-09',
          'done': true,
          'completedAt': '2026-11-10T11:00:00'
        }
    ];
    expect(HomeIntelligence.habits(records).single, contains('الإثنين'));
    expect(HomeIntelligence.habits(records.take(4).toList()), isEmpty);
  });
  test('calendar suggestions are one-off and do not duplicate linked tasks',
      () {
    final start = DateTime(2026, 11, 13, 12);
    final blocks = [
      {'type': 'task', 'id': 'a', 'title': 'رياضيات', 'blockMinutes': 25},
      {'type': 'lesson', 'id': 'n', 'title': 'فيزياء', 'blockMinutes': 30},
    ];
    final scheduled = HomeIntelligence.calendarDraft([], blocks, start);
    expect(scheduled.length, 2);
    expect(scheduled[0]['startsAt'], '2026-11-13T12:00:00.000');
    expect(scheduled[1]['startsAt'], '2026-11-13T12:30:00.000');
    expect(scheduled.first['sourcePlanId'], 'a');
    expect(HomeIntelligence.calendarDraft(scheduled, blocks, start).length, 2);
    expect(
        HomeIntelligence.explainQuestion('لماذا', [
          {'title': 'رياضيات', 'reason': 'تأخرت يوم'}
        ]),
        contains('تأخرت'));
  });
  test('explicit question-to-lesson review link enters prioritized queue', () {
    final rows = HomeIntelligence.rank(
        tasks: const [],
        nodes: [
          {'id': 'lesson9', 'title': 'قوانين الحركة'}
        ],
        progress: const [],
        subjects: const [],
        now: today,
        reviewLessons: [
          {'nodeId': 'lesson9', 'title': 'قوانين الحركة', 'missedCount': 3},
        ]);
    expect(rows.single['id'], 'lesson9');
    expect(rows.single['reason'], contains('رابط صريح'));
    expect(rows.single['type'], 'lesson');
  });
}
