/// Client-side contract for independently verified INTERNAL completion.
/// This is neither an examination result nor an automatically issued certificate.
class AcademyLearningCompletionCloud {
  static const scope =
      'internal_verified_course_completion_not_official_grade_or_certificate';
  static const allowed = <String>{
    'not_requested',
    'requested',
    'verified',
    'approved',
    'rejected',
    'revoked',
    'stale'
  };

  static Map<String, dynamic>? parse(
    Object? value, {
    required String courseId,
    required String cohortId,
    required String studentUid,
    String? lessonId,
  }) {
    if (value is! Map) return null;
    final response = Map<String, dynamic>.from(value);
    if (response['scope'] != scope) return null;
    final status = response[lessonId == null ? 'status' : 'current'];
    if (status is! String || !allowed.contains(status)) return null;
    final rawRecord = response['record'];
    if (rawRecord != null) {
      if (rawRecord is! Map) return null;
      final record = Map<String, dynamic>.from(rawRecord);
      if ((status == 'stale' && record['status'] != 'approved') ||
          (status != 'stale' && record['status'] != status) ||
          record['courseId'] != courseId ||
          record['lessonId'] != lessonId ||
          record['studentUid'] != studentUid ||
          record['cohortId'] != cohortId ||
          record['kind'] != (lessonId == null ? 'course' : 'lesson') ||
          record['status'] is! String ||
          !allowed.contains(record['status']) ||
          record['revision'] is! int ||
          record['revision'] < 1 ||
          record['revision'] > 10000) {
        return null;
      }
      if (record.keys.any((key) => const {
            'answerText',
            'correctIndex',
            'officialGrade',
            'certificateId',
            'choices'
          }.contains(key))) {
        return null;
      }
    } else if (status != 'not_requested') {
      return null;
    }
    if (lessonId == null) {
      // For large courses the server intentionally returns no massive list of
      // individual lesson records. Approval is backed by an epoch-guarded batch.
      if (response['largeCourse'] == true) {
        if (response['allApproved'] is! bool ||
            response['lessons'] is! List ||
            (response['lessons'] as List).isNotEmpty ||
            (response['allApproved'] == true &&
                (status != 'approved' ||
                    response['lessonCount'] is! int ||
                    response['lessonCount'] <= 100 ||
                    response['lessonCount'] > 300)) ||
            (response['allApproved'] == false &&
                response['lessonCount'] != null) ||
            // The server pairs status 'approved' with allApproved == true only;
            // anything else must not be shown as an approved course (fail closed).
            (status == 'approved' && response['allApproved'] != true)) {
          return null;
        }
        return response;
      }
      if (response['allApproved'] is! bool ||
          response['lessonCount'] is! int ||
          response['lessonCount'] < 1 ||
          response['lessonCount'] > 100 ||
          response['lessons'] is! List) {
        return null;
      }
      final lessons = response['lessons'] as List;
      if (lessons.length != response['lessonCount']) return null;
      final seen = <String>{};
      var approved = 0;
      for (final raw in lessons) {
        if (raw is! Map) return null;
        final item = Map<String, dynamic>.from(raw);
        if (item['lessonId'] is! String ||
            !seen.add(item['lessonId'] as String) ||
            item['title'] is! String ||
            item['title'].isEmpty ||
            !allowed.contains(item['status'])) {
          return null;
        }
        if (item['status'] == 'approved') approved++;
      }
      if (response['allApproved'] != (approved == lessons.length) ||
          (status == 'approved' && approved != lessons.length)) {
        return null;
      }
    }
    return response;
  }
}
