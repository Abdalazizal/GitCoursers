import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course_progress_cloud.dart';

void main() {
  test(
      'filters use only matching formative actions and preserve source evidence',
      () {
    Map<String, dynamic> row(String id, int sequence, List<String> reasons,
            {String scope = 'student_formative_evidence'}) =>
        {
          'lessonId': id,
          'sequence': sequence,
          'scope': scope,
          'nextSteps': reasons.map((r) => {'reason': r}).toList()
        };
    final rows = [
      row('a', 1, ['not_started', 'not_started']),
      row('b', 2, ['needs_revision', 'not_started']),
      row('c', 3, ['needs_revision']),
      row('staff', 4, ['not_started'], scope: 'staff_published_workload_only')
    ];
    final revisions = AcademyCourseProgressCloud.recommendedLessons(rows,
        filter: 'needs_revision');
    expect(revisions.map((r) => (r['lesson'] as Map)['lessonId']), ['b', 'c']);
    expect(revisions.first['activityCount'], 1);
    expect(revisions.first['newCount'], 0);
    final pending = AcademyCourseProgressCloud.recommendedLessons(rows,
        filter: 'not_started');
    expect(pending.map((r) => (r['lesson'] as Map)['lessonId']), ['a', 'b']);
    expect(pending.first['newCount'], 2);
    expect(pending.last['revisionCount'], 0);
    expect((rows[1]['nextSteps'] as List).length, 2);
    expect(
        () => AcademyCourseProgressCloud.recommendedLessons(rows,
            filter: 'other'),
        throwsArgumentError);
  });
}
