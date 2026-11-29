import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_duration.dart';
import 'package:smart_horizons_academy/core/academy/academy_track.dart';
import 'package:smart_horizons_academy/core/academy/academy_course.dart';
import 'package:smart_horizons_academy/core/academy/academy_lessons.dart';
import 'package:smart_horizons_academy/core/academy/academy_weeks.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'track', 'type': 'track', 'archived': false},
    {'id': 'course', 'parentId': 'track', 'type': 'course', 'archived': false},
    {'id': 'week', 'parentId': 'course', 'type': 'week', 'archived': false},
    {
      'id': 'l1',
      'parentId': 'week',
      'type': 'lesson',
      'archived': false,
      'durationMinutes': 2,
      'durationSeconds': 75
    },
    {
      'id': 'l2',
      'parentId': 'week',
      'type': 'lesson',
      'archived': false,
      'durationMinutes': 1,
      'durationSeconds': 25
    },
  ];
  test('track/course/week aggregate exact seconds before rounding', () {
    expect(AcademyTrack.summary('track', nodes)['seconds'], 100);
    expect(AcademyTrack.summary('track', nodes)['minutes'], 2);
    expect(AcademyCourse.summary('course', nodes)['seconds'], 100);
    expect(AcademyWeeks.seconds('week', nodes), 100);
    expect(AcademyWeeks.minutes('week', nodes), 2);
  });
  test('duration band respects exact boundary and old records', () {
    expect(AcademyLessons.inDurationSecondsBand(901, 'short'), false);
    expect(AcademyLessons.inDurationSecondsBand(900, 'short'), true);
    expect(AcademyDuration.seconds({'durationMinutes': 3}), 180);
  });
}
