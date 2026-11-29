class AcademyRecommendationCourse {
  const AcademyRecommendationCourse(this.courseId, this.cohortId,
      {this.cursor});
  final String courseId, cohortId;
  final String? cursor;
  Map<String, dynamic> toJson() =>
      {'courseId': courseId, 'cohortId': cohortId, 'cursor': cursor};
  static bool validId(String v) =>
      RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(v) &&
      !RegExp(r'^__.*__$').hasMatch(v);
}

class AcademyCrossCourseRecommendation {
  static const scope = 'selected_course_pages_formative_recommendations';
  const AcademyCrossCourseRecommendation._(
      this.courses, this.items, this.partial);
  final List<Map<String, dynamic>> courses, items;
  final bool partial;
  static AcademyCrossCourseRecommendation parse(Map<String, dynamic> data,
      String institution, List<AcademyRecommendationCourse> requested) {
    Never fail() => throw const FormatException('بيانات التوصيات غير مطابقة');
    final raw = data['courses'], rows = data['items'];
    if (data['scope'] != scope ||
        data['institutionId'] != institution ||
        raw is! List ||
        raw.length != requested.length ||
        rows is! List ||
        rows.length > requested.length * 2 ||
        data['partial'] is! bool) {
      fail();
    }
    final courses = <Map<String, dynamic>>[],
        items = <Map<String, dynamic>>[],
        seen = <String>{};
    final byId = <String, Map<String, dynamic>>{};
    for (var i = 0; i < requested.length; i++) {
      final c = raw[i], req = requested[i];
      if (c is! Map ||
          c['courseId'] != req.courseId ||
          c['cohortId'] != req.cohortId ||
          !['available', 'unavailable'].contains(c['status']) ||
          c['scannedLessons'] is! int ||
          c['scannedLessons'] < 0 ||
          c['scannedLessons'] > 2 ||
          c['hasMore'] is! bool) {
        fail();
      }
      final next = c['nextCursor'];
      if (c['hasMore'] == true
          ? (next is! String ||
              !AcademyRecommendationCourse.validId(next) ||
              next.compareTo(req.cursor ?? '') <= 0)
          : next != null) {
        fail();
      }
      if (c['status'] == 'unavailable' &&
          (c['scannedLessons'] != 0 || c['hasMore'] == true)) {
        fail();
      }
      final m = Map<String, dynamic>.from(c);
      courses.add(m);
      byId[req.courseId] = m;
    }
    final found = <String, int>{};
    for (final r in rows) {
      if (r is! Map) fail();
      final id = r['courseId'], c = byId[id], lesson = r['lessonId'];
      if (c == null ||
          c['status'] != 'available' ||
          r['cohortId'] != c['cohortId'] ||
          lesson is! String ||
          !AcademyRecommendationCourse.validId(lesson) ||
          !seen.add('$id/$lesson') ||
          r['title'] is! String ||
          r['courseTitle'] is! String ||
          r['sequence'] is! int ||
          r['sequence'] < 1 ||
          r['remaining'] is! int ||
          r['returned'] is! int ||
          r['remaining'] < 0 ||
          r['returned'] < 0 ||
          r['remaining'] + r['returned'] > 65 ||
          r['remaining'] + r['returned'] == 0) {
        fail();
      }
      final req = requested.firstWhere((x) => x.courseId == id);
      if (lesson.compareTo(req.cursor ?? '') <= 0 ||
          (c['hasMore'] == true &&
              lesson.compareTo(c['nextCursor'] as String) > 0)) {
        fail();
      }
      found[id as String] = (found[id] ?? 0) + 1;
      if (found[id]! > c['scannedLessons']) fail();
      items.add(Map<String, dynamic>.from(r));
    }
    final partial =
        courses.any((c) => c['status'] != 'available' || c['hasMore'] == true);
    if (data['partial'] != partial) fail();
    return AcademyCrossCourseRecommendation._(
        List.unmodifiable(courses), List.unmodifiable(items), partial);
  }

  List<AcademyRecommendationCourse> get next => [
        for (final c in courses)
          if (c['hasMore'] == true)
            AcademyRecommendationCourse(
                c['courseId'] as String, c['cohortId'] as String,
                cursor: c['nextCursor'] as String)
      ];
}
