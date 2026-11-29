/// Strict client contract for the READ-ONLY, paged, course-level formative view.
/// An interim page summary must never be mistaken for official completion.
class AcademyCourseProgressCloud {
  static const scope =
      'course_formative_evidence_only_not_completion_attendance_grades_or_certificates';
  static const _studentMetricKeys = <String>[
    'publishedAssignments',
    'submittedAssignments',
    'returnedAssignments',
    'reviewedAssignments',
    'publishedQuizzes',
    'attemptedQuizzes',
    'totalPublishedActivities',
    'participatedActivities',
  ];
  static const _pageMetricKeys = <String>[
    'publishedActivities',
    'publishedAssignments',
    'publishedQuizzes',
    'participatedActivities',
    'lessonsWithParticipation',
    'lessonsAllActivitiesParticipated',
    'practiceBestPercentageSum',
    'practiceBestPercentageCount',
  ];
  static bool _count(Object? value, [int max = 500]) =>
      value is int && value >= 0 && value <= max;

  static Map<String, dynamic>? parse(
    dynamic value, {
    required String courseId,
    required String mode,
    String? cohortId,
    String? requestedCursor,
  }) {
    if (value is! Map || !{'student', 'staff'}.contains(mode)) return null;
    final v = Map<String, dynamic>.from(value);
    if (v['courseId'] != courseId ||
        v['mode'] != mode ||
        v['scope'] != scope ||
        v['courseTitle'] is! String ||
        v['paginationNotice'] != 'only_loaded_page_not_entire_course' ||
        (mode == 'student'
            ? v['cohortId'] != cohortId
            : v['cohortId'] != null) ||
        v['pageSize'] != 2 ||
        v['pageMetrics'] is! Map ||
        v['lessons'] is! List ||
        v['hasMore'] is! bool ||
        v['pageCount'] is! int) {
      return null;
    }
    final rows = v['lessons'] as List;
    if (rows.length != v['pageCount'] || rows.length > 2) return null;
    if (v['hasMore'] == true) {
      final next = v['nextCursor'];
      if (next is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(next) ||
          (requestedCursor != null && next.compareTo(requestedCursor) <= 0)) {
        return null;
      }
      if (v['cursorScope'] == 'scanned_catalog_page') {
        if (mode != 'student' ||
            rows.length >= 2 ||
            rows.any((r) =>
                r is! Map ||
                r['lessonId'] is! String ||
                (r['lessonId'] as String).compareTo(next) > 0)) {
          return null;
        }
      } else if (v.containsKey('cursorScope') ||
          rows.length != 2 ||
          rows.last is! Map ||
          next != rows.last['lessonId']) {
        return null;
      }
    } else if (v['nextCursor'] != null) {
      return null;
    }
    final seen = <String>{};
    if (requestedCursor != null) seen.add(requestedCursor);
    var total = 0,
        assignments = 0,
        quizzes = 0,
        participated = 0,
        lessonsWith = 0,
        lessonsAll = 0;
    for (final raw in rows) {
      if (raw is! Map) return null;
      final row = Map<String, dynamic>.from(raw);
      final id = row['lessonId'], title = row['title'];
      if (id is! String ||
          id.isEmpty ||
          !seen.add(id) ||
          (requestedCursor != null && id.compareTo(requestedCursor) <= 0) ||
          title is! String ||
          title.isEmpty ||
          row['unitId'] is! String ||
          !_count(row['sequence'], 100) ||
          !_count(row['durationSeconds'], 86400) ||
          row['metrics'] is! Map ||
          row['nextSteps'] is! List) {
        return null;
      }
      if (row.containsKey('studentUid') ||
          row.containsKey('answerText') ||
          row.containsKey('correctIndex') ||
          row.containsKey('choices')) {
        return null;
      }
      final m = Map<String, dynamic>.from(row['metrics'] as Map);
      if (mode == 'student') {
        if (row['scope'] != 'student_formative_evidence') return null;
        for (final key in _studentMetricKeys) {
          if (!_count(m[key], 65)) return null;
        }
        if (m['totalPublishedActivities'] !=
                m['publishedAssignments'] + m['publishedQuizzes'] ||
            m['participatedActivities'] > m['totalPublishedActivities'] ||
            m['attemptedQuizzes'] > m['publishedQuizzes'] ||
            m['submittedAssignments'] +
                    m['returnedAssignments'] +
                    m['reviewedAssignments'] >
                m['publishedAssignments'] ||
            m['participatedActivities'] !=
                m['submittedAssignments'] +
                    m['returnedAssignments'] +
                    m['reviewedAssignments'] +
                    m['attemptedQuizzes']) {
          return null;
        }
        final expected = m['totalPublishedActivities'] == 0
            ? null
            : (100 *
                    m['participatedActivities'] /
                    m['totalPublishedActivities'])
                .round();
        if (m['participationPercent'] != expected) return null;
        if (m['averageBestPracticePercent'] != null &&
            !_count(m['averageBestPracticePercent'], 100)) {
          return null;
        }
        if ((m['attemptedQuizzes'] == 0) !=
            (m['averageBestPracticePercent'] == null)) {
          return null;
        }
        if (row['nextSteps'].length > 4) return null;
        for (final rawNext in row['nextSteps'] as List) {
          if (rawNext is! Map ||
              rawNext['lessonId'] != id ||
              rawNext['id'] is! String ||
              rawNext['title'] is! String ||
              !{'quiz', 'assignment'}.contains(rawNext['kind']) ||
              !{'needs_revision', 'not_started'}.contains(rawNext['reason'])) {
            return null;
          }
        }
        participated += m['participatedActivities'] as int;
        if (m['participatedActivities'] > 0) lessonsWith++;
        if (m['totalPublishedActivities'] > 0 &&
            m['participatedActivities'] == m['totalPublishedActivities']) {
          lessonsAll++;
        }
      } else {
        if (row['scope'] != 'staff_published_workload_only' ||
            row['nextSteps'].isNotEmpty ||
            m.length != 3 ||
            m.containsKey('participatedActivities') ||
            !_count(m['totalPublishedActivities'], 65) ||
            !_count(m['publishedAssignments'], 40) ||
            !_count(m['publishedQuizzes'], 25)) {
          return null;
        }
      }
      if (m['totalPublishedActivities'] !=
          m['publishedAssignments'] + m['publishedQuizzes']) {
        return null;
      }
      total += m['totalPublishedActivities'] as int;
      assignments += m['publishedAssignments'] as int;
      quizzes += m['publishedQuizzes'] as int;
    }
    final page = Map<String, dynamic>.from(v['pageMetrics'] as Map);
    if (page.length != _pageMetricKeys.length) return null;
    for (final key in _pageMetricKeys) {
      if (!_count(page[key], 20000)) return null;
    }
    if (page['publishedActivities'] != total ||
        page['publishedAssignments'] != assignments ||
        page['publishedQuizzes'] != quizzes ||
        page['participatedActivities'] != participated ||
        page['lessonsWithParticipation'] != lessonsWith ||
        page['lessonsAllActivitiesParticipated'] != lessonsAll ||
        page['practiceBestPercentageCount'] >
            (mode == 'student' ? quizzes : 0) ||
        (mode == 'staff' &&
            (page['practiceBestPercentageSum'] != 0 ||
                page['practiceBestPercentageCount'] != 0)) ||
        page['practiceBestPercentageSum'] >
            100 * page['practiceBestPercentageCount']) {
      return null;
    }
    // Older servers can omit recognition. Never trust an inconsistent award.
    if (v.containsKey('recognition')) {
      final r = v['recognition'];
      if (mode != 'student' ||
          r is! Map ||
          r.length != 3 ||
          r['scope'] != 'private_formative_loaded_page_only' ||
          r['points'] != participated * 10 ||
          r['badges'] is! List) {
        return null;
      }
      final expected = recognitionBadges(total, participated, lessonsAll);
      final badges = r['badges'] as List;
      if (badges.length != expected.length ||
          !expected.every((b) => badges.contains(b))) {
        return null;
      }
    }
    if (v.containsKey('recognitionPolicy') ||
        v.containsKey('configuredRecognition')) {
      final policy = v['recognitionPolicy'], award = v['configuredRecognition'];
      if (mode != 'student' ||
          !validPolicy(policy) ||
          award is! Map ||
          award.length != 4) {
        return null;
      }
      final expected = configuredAward(total, participated, lessonsAll,
          Map<String, dynamic>.from(policy as Map));
      for (final key in ['points', 'level', 'pointsToNext']) {
        if (award[key] is! int || award[key] != expected[key]) return null;
      }
      final badges = award['badges'],
          expectedBadges = expected['badges'] as List;
      if (badges is! List ||
          badges.length != expectedBadges.length ||
          !expectedBadges.every(badges.contains)) {
        return null;
      }
    }
    return v;
  }

  static const defaultPolicy = <String, dynamic>{
    'revision': 0,
    'pointsPerActivity': 10,
    'pointsPerLevel': 100,
    'firstBadge': true,
    'lessonBadge': true,
    'loadedBadge': true
  };
  static bool validPolicy(dynamic policy) =>
      policy is Map &&
      policy.length == defaultPolicy.length &&
      _count(policy['revision'], 9007199254740991) &&
      _count(policy['pointsPerActivity'], 100) &&
      _count(policy['pointsPerLevel'], 10000) &&
      (policy['pointsPerLevel'] as int) > 0 &&
      ['firstBadge', 'lessonBadge', 'loadedBadge']
          .every((k) => policy[k] is bool);
  static Map<String, dynamic> policyFor(Map<String, dynamic> page) =>
      page['recognitionPolicy'] is Map
          ? Map<String, dynamic>.from(page['recognitionPolicy'] as Map)
          : defaultPolicy;
  static bool samePolicy(
      Map<String, dynamic> first, Map<String, dynamic> next) {
    final a = policyFor(first), b = policyFor(next);
    return defaultPolicy.keys.every((k) => a[k] == b[k]);
  }

  static Map<String, dynamic> configuredAward(
      int total, int participated, int lessonsAll, Map<String, dynamic> p) {
    final points = participated * (p['pointsPerActivity'] as int),
        step = p['pointsPerLevel'] as int;
    return {
      'points': points,
      'level': 1 + points ~/ step,
      'pointsToNext': step - points % step,
      'badges': <String>[
        if (p['firstBadge'] == true && participated > 0) 'first_participation',
        if (p['lessonBadge'] == true && lessonsAll > 0)
          'all_activities_in_a_lesson',
        if (p['loadedBadge'] == true && total > 0 && participated == total)
          'all_loaded_activities',
      ]
    };
  }

  static List<String> recognitionBadges(
          int total, int participated, int lessonsAll) =>
      [
        if (participated > 0) 'first_participation',
        if (lessonsAll > 0) 'all_activities_in_a_lesson',
        if (total > 0 && participated == total) 'all_loaded_activities',
      ];

  /// Only uses validated, loaded student evidence; no external AI or grade inference.
  static List<Map<String, dynamic>> recommendedLessons(
      List<Map<String, dynamic>> lessons,
      {String filter = 'all'}) {
    if (!{'all', 'needs_revision', 'not_started'}.contains(filter)) {
      throw ArgumentError.value(filter, 'filter');
    }
    final candidates = <Map<String, dynamic>>[];
    for (final lesson in lessons) {
      final steps = lesson['nextSteps'];
      if (lesson['scope'] != 'student_formative_evidence' || steps is! List) {
        continue;
      }
      final eligible = steps
          .whereType<Map>()
          .where((s) =>
              {'needs_revision', 'not_started'}.contains(s['reason']) &&
              (filter == 'all' || s['reason'] == filter))
          .toList();
      // The server returns at most four sample steps; validated metrics cover all published activities in this lesson.
      final m = lesson['metrics'];
      final hasMetrics = m is Map &&
          m['returnedAssignments'] is int &&
          m['totalPublishedActivities'] is int &&
          m['participatedActivities'] is int;
      final revision = filter == 'not_started'
          ? 0
          : hasMetrics
              ? (m['returnedAssignments'] as int)
              : eligible.where((s) => s['reason'] == 'needs_revision').length;
      final pending = filter == 'needs_revision'
          ? 0
          : hasMetrics
              ? (m['totalPublishedActivities'] as int) -
                  (m['participatedActivities'] as int)
              : eligible.where((s) => s['reason'] == 'not_started').length;
      if (revision + pending <= 0) continue;
      candidates.add({
        'lesson': lesson,
        'revisionCount': revision,
        'priority': revision > 0 ? 0 : 1,
        'activityCount': revision + pending,
        'newCount': pending
      });
    }
    candidates.sort((a, b) {
      final priority = (a['priority'] as int).compareTo(b['priority'] as int);
      if (priority != 0) return priority;
      final revision =
          (b['revisionCount'] as int).compareTo(a['revisionCount'] as int);
      if (revision != 0) return revision;
      final count =
          (b['activityCount'] as int).compareTo(a['activityCount'] as int);
      if (count != 0) return count;
      final first = a['lesson'] as Map, second = b['lesson'] as Map;
      final order =
          (first['sequence'] as int).compareTo(second['sequence'] as int);
      return order != 0
          ? order
          : (first['lessonId'] as String)
              .compareTo(second['lessonId'] as String);
    });
    return candidates;
  }

  static Map<String, int> summarize(List<Map<String, dynamic>> pages) {
    const keys = <String>[
      'publishedActivities',
      'publishedAssignments',
      'publishedQuizzes',
      'participatedActivities',
      'lessonsWithParticipation',
      'lessonsAllActivitiesParticipated',
      'practiceBestPercentageSum',
      'practiceBestPercentageCount'
    ];
    final values = {for (final key in keys) key: 0};
    for (final page in pages) {
      final m = Map<String, dynamic>.from(page['pageMetrics'] as Map);
      for (final key in keys) {
        values[key] = values[key]! + (m[key] as int);
      }
    }
    return values;
  }
}
