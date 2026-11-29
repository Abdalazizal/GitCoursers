import 'academy_cross_course_recommendation.dart';

class AcademyLearningDirectoryPage {
  final List<Map<String, dynamic>> items;
  final int scanned;
  final String? nextCursor;
  const AcademyLearningDirectoryPage._(
      this.items, this.scanned, this.nextCursor);
  static AcademyLearningDirectoryPage parse(Map<String, dynamic> data,
      String institution, String action, String? cursor) {
    Never fail() => throw const FormatException('learning directory contract');
    final raw = data['items'],
        scanned = data['scanned'],
        next = data['nextCursor'];
    if (data['scope'] != 'own_verified_learning_directory' ||
        data['institutionId'] != institution ||
        data['action'] != action ||
        raw is! List ||
        scanned is! int ||
        scanned < 0 ||
        scanned > 10 ||
        raw.length > scanned ||
        next != null &&
            (next is! String ||
                !AcademyRecommendationCourse.validId(next) ||
                next.compareTo(cursor ?? '') <= 0 ||
                scanned != 10)) {
      fail();
    }
    final ids = switch (action) {
      'cohorts' => ['cohortId', 'departmentId', 'trackId', 'disciplineId'],
      'programs' => ['programId'],
      'courses' => ['courseId', 'cohortId'],
      _ => throw const FormatException('action')
    };
    final rows = <Map<String, dynamic>>[], seen = <String>{};
    for (final row in raw) {
      if (row is! Map ||
          row['title'] is! String ||
          (row['title'] as String).trim().isEmpty ||
          ids.any((k) =>
              row[k] is! String ||
              !AcademyRecommendationCourse.validId(row[k] as String)) ||
          !seen.add(row[ids.first] as String)) {
        fail();
      }
      rows.add(Map.unmodifiable(Map<String, dynamic>.from(row)));
    }
    return AcademyLearningDirectoryPage._(
        List.unmodifiable(rows), scanned, next as String?);
  }
}
