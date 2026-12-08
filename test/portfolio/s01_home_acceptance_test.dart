// Acceptance test for portfolio system section_01_item_06 «آخر نشاط».
// Acceptance line: «إظهار الفرق بين وقت تسجيل الإنجاز ووقت الممارسة الفعلي».
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_reference.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  group(
      'section_01_item_06 آخر نشاط: إظهار الفرق بين وقت تسجيل الإنجاز ووقت الممارسة الفعلي',
      () {
    final focus = <Map<String, dynamic>>[
      {
        'id': 'f1',
        'title': 'جلسة تركيز',
        'startedAt': '2026-12-08T08:00:00.000Z',
        'endedAt': '2026-12-08T08:45:00.000Z',
        'seconds': 2700,
      }
    ];
    final tasks = <Map<String, dynamic>>[
      {
        'id': 't1',
        'title': 'مراجعة',
        'done': true,
        'completedAt': '2026-12-08T10:00:00.000Z',
        'date': '2026-12-08',
      }
    ];

    List<Map<String, dynamic>> events() => HomeHub.activity(
        tasks: tasks,
        progress: const [],
        nodes: const [],
        assessments: const [],
        focus: focus);

    test('a focus session carries both its practice start and its record time',
        () {
      final event = events().firstWhere((e) => e['type'] == 'focus');
      expect(event['timestamp'], '2026-12-08T08:45:00.000Z');
      expect(event['practiceAt'], '2026-12-08T08:00:00.000Z');
      expect(HomeHub.recordingGap(event), 'سُجّل بعد بدء الممارسة بـ 45 دقيقة');
    });

    test('an event without a known practice time does not invent one', () {
      final event = events().firstWhere((e) => e['type'] == 'task');
      expect(event.containsKey('practiceAt'), isFalse);
      expect(HomeHub.recordingGap(event), isNull);
    });

    test('a practice time after the record time is dropped as invalid', () {
      final odd = HomeHub.activity(
          tasks: const [],
          progress: const [],
          nodes: const [],
          assessments: const [],
          focus: [
            {...focus.single, 'startedAt': '2026-12-08T09:00:00.000Z'}
          ]).single;
      expect(odd.containsKey('practiceAt'), isFalse);
    });

    test('long gaps are stated in hours and days', () {
      expect(
          HomeHub.recordingGap({
            'timestamp': '2026-12-08T12:00:00.000Z',
            'practiceAt': '2026-12-08T08:00:00.000Z'
          }),
          'سُجّل بعد بدء الممارسة بـ 4 ساعة');
      expect(
          HomeHub.recordingGap({
            'timestamp': '2026-12-11T08:00:00.000Z',
            'practiceAt': '2026-12-08T08:00:00.000Z'
          }),
          'سُجّل بعد بدء الممارسة بـ 3 يوم');
    });

    test('the focus event opens its original session through the practice time',
        () {
      final event = events().firstWhere((e) => e['type'] == 'focus');
      final target = HomeActivityReference.resolve(
          event: event,
          tasks: tasks,
          nodes: const [],
          progress: const [],
          assessments: const [],
          focus: focus);
      expect(target, isNotNull);
    });
  });
}
