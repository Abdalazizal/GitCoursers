import 'academy_recommendation_walk_job.dart';
import 'academy_cross_course_recommendation.dart';

class AcademyRecommendationWalkResult {
  final AcademyRecommendationWalkJob? job;
  final String? stage, status;
  final List<Map<String, dynamic>> items;
  const AcademyRecommendationWalkResult._(
      this.job, this.stage, this.status, this.items);
  static AcademyRecommendationWalkResult parse(Map d, String inst) {
    final j = d['job'],
        stage = d['stage'],
        status = d['status'],
        rows = d['items'];
    if (d['scope'] != 'own_recommendation_walk' ||
        d['institutionId'] != inst ||
        (j != null && j is! Map) ||
        !(stage == null
            ? status == null
            : ['cohorts', 'programs', 'courses', 'progress', 'complete']
                    .contains(stage) &&
                ['advanced', 'unavailable', 'complete'].contains(status)) ||
        rows is! List ||
        rows.length > 2 ||
        stage != 'progress' && rows.isNotEmpty ||
        status == 'unavailable' && rows.isNotEmpty ||
        j == null && stage != null) {
      throw const FormatException('walk response');
    }
    final seen = <String>{}, items = <Map<String, dynamic>>[];
    for (final r in rows) {
      if (r is! Map ||
          !['courseId', 'cohortId', 'lessonId'].every((k) =>
              r[k] is String &&
              AcademyRecommendationCourse.validId(r[k] as String)) ||
          !seen.add('${r['courseId']}/${r['cohortId']}/${r['lessonId']}') ||
          r['courseTitle'] is! String ||
          r['title'] is! String ||
          !AcademyRecommendationWalkJob.number(r['sequence']) ||
          r['sequence'] == 0 ||
          !AcademyRecommendationWalkJob.number(r['remaining']) ||
          !AcademyRecommendationWalkJob.number(r['returned']) ||
          r['remaining'] + r['returned'] < 1 ||
          r['remaining'] + r['returned'] > 65) {
        throw const FormatException('walk recommendation');
      }
      items.add(Map<String, dynamic>.from(r));
    }
    return AcademyRecommendationWalkResult._(
        j == null ? null : AcademyRecommendationWalkJob.parse(j as Map),
        stage as String?,
        status as String?,
        List.unmodifiable(items));
  }
}
