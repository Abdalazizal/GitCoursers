import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_actions.dart';

void main() {
  // Noon UTC keeps the local calendar day the same in every time zone used by the app.
  final now = DateTime.utc(2026, 11, 16, 12);

  test('each suggestion type names its evidence', () {
    expect(
        HomeRecommendationActions.evidenceLabel('task'), 'موعد صريح في خطتك');
    expect(HomeRecommendationActions.evidenceLabel('assessment'),
        'تقدير ذاتي للتذكر، وليس درجة إتقان');
    expect(HomeRecommendationActions.evidenceLabel('other'), 'مصدر غير معروف');
  });

  test('lessons with unmet prerequisites are moved out of the visible list',
      () {
    final rows = <Map<String, dynamic>>[
      {'type': 'lesson', 'id': 'l2', 'title': 'المتقدم', 'minutes': 25},
      {'type': 'lesson', 'id': 'l1', 'title': 'الأساس', 'minutes': 25},
      {'type': 'task', 'id': 't1', 'title': 'مهمة', 'minutes': 20},
    ];
    final split = HomeRecommendationActions.splitBlocked(rows, {
      'l2': ['الأساس']
    });
    expect(split['visible']!.map((r) => r['id']), ['l1', 't1']);
    expect(split['blocked']!.single['id'], 'l2');
    expect(
        split['blocked']!.single['reason'], 'محجوب: يلزم إكمال الأساس أولاً');
  });

  test('remaining minutes come from the daily goal minus what is planned today',
      () {
    final plan = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'x',
        'title': 'a',
        'date': '2026-11-16',
        'minutes': 50,
        'done': false
      },
    ];
    expect(HomeRecommendationActions.remainingMinutes(plan, now, 180), 130);
    expect(HomeRecommendationActions.remainingMinutes(plan, now, 30), 0);
  });

  test('accepting a lesson adds one linked task for today with its source', () {
    final next = HomeRecommendationActions.acceptLesson(const [],
        row: {'type': 'lesson', 'id': 'l1', 'title': 'الحركة', 'minutes': 25},
        now: now);
    expect(next.length, 1);
    expect(next.single['nodeId'], 'l1');
    expect(next.single['date'], '2026-11-16');
    expect(next.single['source'], 'home_recommendation');
    expect(next.single['id'].toString().startsWith('rec-l1-'), isTrue);
  });

  test('accepting refuses a lesson that already has an unfinished task', () {
    final plan = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'الحركة',
        'date': '2026-11-15',
        'minutes': 25,
        'done': false
      },
    ];
    expect(
        () => HomeRecommendationActions.acceptLesson(plan,
            row: {
              'type': 'lesson',
              'id': 'l1',
              'title': 'الحركة',
              'minutes': 25
            },
            now: now),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('موجود'))));
    expect(plan.length, 1);
  });

  test('a finished earlier task does not block accepting the lesson again', () {
    final plan = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'الحركة',
        'date': '2026-11-10',
        'minutes': 25,
        'done': true
      },
    ];
    final next = HomeRecommendationActions.acceptLesson(plan,
        row: {'type': 'lesson', 'id': 'l1', 'title': 'الحركة', 'minutes': 25},
        now: now);
    expect(next.length, 2);
  });

  test('only lessons can be accepted, and minutes are bounded', () {
    expect(
        () => HomeRecommendationActions.acceptLesson(const [],
            row: {'type': 'task', 'id': 't1', 'title': 'مهمة', 'minutes': 20},
            now: now),
        throwsFormatException);
    final big = HomeRecommendationActions.acceptLesson(const [],
        row: {'type': 'lesson', 'id': 'l9', 'title': 'طويل', 'minutes': 500},
        now: now);
    expect(big.single['minutes'], 120);
    final missing = HomeRecommendationActions.acceptLesson(const [],
        row: {'type': 'lesson', 'id': 'l8', 'title': 'بلا مدة'}, now: now);
    expect(missing.single['minutes'], 25);
  });
}
