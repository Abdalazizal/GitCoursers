import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course_progress_cloud.dart';

void main() {
  test('full lesson metrics expose actions hidden behind four sample steps',
      () {
    final lesson = <String, dynamic>{
      'lessonId': 'l1',
      'sequence': 1,
      'title': 'Lesson',
      'scope': 'student_formative_evidence',
      'metrics': {
        'returnedAssignments': 6,
        'totalPublishedActivities': 20,
        'participatedActivities': 9
      },
      'nextSteps': [
        for (var i = 0; i < 4; i++) {'reason': 'needs_revision'}
      ]
    };
    final all = AcademyCourseProgressCloud.recommendedLessons([lesson]).single;
    expect(all['revisionCount'], 6);
    expect(all['newCount'], 11);
    expect(all['activityCount'], 17);
    final pending = AcademyCourseProgressCloud.recommendedLessons([lesson],
            filter: 'not_started')
        .single;
    expect(pending['activityCount'], 11);
    expect(pending['revisionCount'], 0);
  });
}
