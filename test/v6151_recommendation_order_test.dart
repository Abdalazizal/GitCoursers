import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course_progress_cloud.dart';

void main() {
  test(
      'revision recommendations precede new work and staff evidence is excluded',
      () {
    Map<String, dynamic> lesson(String id, int sequence, List<String> reasons,
            {String scope = 'student_formative_evidence'}) =>
        {
          'lessonId': id,
          'sequence': sequence,
          'scope': scope,
          'nextSteps': reasons.map((reason) => {'reason': reason}).toList(),
        };
    final rows = [
      lesson('a', 1, ['not_started', 'not_started']),
      lesson('b', 2, ['not_started', 'needs_revision']),
      lesson('c', 3, ['needs_revision', 'needs_revision']),
      lesson('d', 4, []),
      lesson('staff', 1, ['needs_revision'],
          scope: 'staff_published_workload_only')
    ];
    final result = AcademyCourseProgressCloud.recommendedLessons(rows);
    expect(result.map((row) => (row['lesson'] as Map)['lessonId']).toList(),
        ['c', 'b', 'a']);
    expect(result.first['revisionCount'], 2);
    expect(rows.first['lessonId'], 'a');
  });
}
