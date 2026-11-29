import 'academy_cross_course_recommendation.dart';

class AcademySavedRecommendationItem {
  final String courseId, cohortId, lessonId, courseTitle, title, state;
  final int sequence, remaining, returned, observedAtMs;
  const AcademySavedRecommendationItem(
      this.courseId,
      this.cohortId,
      this.lessonId,
      this.courseTitle,
      this.title,
      this.state,
      this.sequence,
      this.remaining,
      this.returned,
      this.observedAtMs);
  static const states = ['open', 'later', 'done', 'ignored'];
  static String label(String s) =>
      const {
        'open': 'للمتابعة',
        'later': 'مؤجلة',
        'done': 'تمت مراجعتي',
        'ignored': 'مخفاة'
      }[s] ??
      'غير معروفة';
  String get key => '$courseId/$cohortId/$lessonId';
  Map<String, dynamic> get context =>
      {'courseId': courseId, 'cohortId': cohortId, 'lessonId': lessonId};
  factory AcademySavedRecommendationItem.parse(Map r) {
    final seq = r['sequence'],
        rem = r['remaining'],
        ret = r['returned'],
        at = r['observedAtMs'];
    if (!['courseId', 'cohortId', 'lessonId'].every((k) =>
            r[k] is String &&
            AcademyRecommendationCourse.validId(r[k] as String)) ||
        !['title', 'courseTitle'].every((k) =>
            r[k] is String &&
            (r[k] as String).trim().isNotEmpty &&
            (r[k] as String).length <= 240) ||
        !states.contains(r['state']) ||
        seq is! int ||
        seq < 1 ||
        rem is! int ||
        ret is! int ||
        rem < 0 ||
        ret < 0 ||
        rem + ret < 1 ||
        rem + ret > 65 ||
        at is! int ||
        at < 0) {
      throw const FormatException('saved recommendation');
    }
    return AcademySavedRecommendationItem(
        r['courseId'] as String,
        r['cohortId'] as String,
        r['lessonId'] as String,
        r['courseTitle'] as String,
        r['title'] as String,
        r['state'] as String,
        seq,
        rem,
        ret,
        at);
  }
}
