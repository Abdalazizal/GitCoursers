/// Validates read-only formative activity snapshots from the trusted callable.
/// Not a course-completion engine and not an official assessment.
class AcademyLearningActivityCloud {
  static const scope =
      'formative_activity_only_not_attendance_completion_grades_or_certificates';
  static const _metrics = <String>{
    'publishedAssignments',
    'submittedAssignments',
    'returnedAssignments',
    'reviewedAssignments',
    'publishedQuizzes',
    'attemptedQuizzes',
    'totalPublishedActivities',
    'participatedActivities',
  };
  static Map<String, dynamic>? parse(
    dynamic value, {
    required String lessonId,
    required String cohortId,
  }) {
    if (value is! Map) return null;
    final data = Map<String, dynamic>.from(value);
    if (data['scope'] != scope ||
        data['lessonId'] != lessonId ||
        data['cohortId'] != cohortId ||
        data['enrollmentVerified'] != true ||
        data['courseId'] is! String ||
        data['metrics'] is! Map ||
        data['assignments'] is! List ||
        data['quizzes'] is! List ||
        data['nextSteps'] is! List) {
      return null;
    }
    final metrics = Map<String, dynamic>.from(data['metrics'] as Map);
    for (final key in _metrics) {
      final count = metrics[key];
      if (count is! int || count < 0 || count > 100) return null;
    }
    if (metrics['totalPublishedActivities'] !=
            metrics['publishedAssignments'] + metrics['publishedQuizzes'] ||
        metrics['participatedActivities'] >
            metrics['totalPublishedActivities'] ||
        metrics['submittedAssignments'] +
                metrics['returnedAssignments'] +
                metrics['reviewedAssignments'] >
            metrics['publishedAssignments'] ||
        metrics['attemptedQuizzes'] > metrics['publishedQuizzes']) {
      return null;
    }
    final percent = metrics['participationPercent'];
    if (percent != null && (percent is! int || percent < 0 || percent > 100)) {
      return null;
    }
    final total = metrics['totalPublishedActivities'] as int;
    final participated = metrics['participatedActivities'] as int;
    if (percent != (total == 0 ? null : (100 * participated / total).round())) {
      return null;
    }
    final average = metrics['averageBestPracticePercent'];
    if (average != null && (average is! int || average < 0 || average > 100)) {
      return null;
    }
    if ((metrics['attemptedQuizzes'] == 0) != (average == null)) return null;
    if (data['assignments'].length != metrics['publishedAssignments'] ||
        data['quizzes'].length != metrics['publishedQuizzes']) {
      return null;
    }
    if (data['assignments'].length > 40 ||
        data['quizzes'].length > 25 ||
        data['nextSteps'].length > 4) {
      return null;
    }
    for (final kind in ['assignments', 'quizzes', 'nextSteps']) {
      for (final item in data[kind] as List) {
        if (item is! Map || item['id'] is! String || item['title'] is! String) {
          return null;
        }
        // No public progress response may include answer keys or answer bodies.
        if (item.containsKey('correctIndex') ||
            item.containsKey('answerText') ||
            item.containsKey('choices') ||
            item.containsKey('studentUid')) {
          return null;
        }
      }
    }
    return data;
  }
}
