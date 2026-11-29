/// Local, deterministic spaced repetition. All grades are self-reported.
class SpacedReview {
  static const key = 'stage3_spaced_review';

  static String questionKey(Map<String, dynamic> question) {
    final id = question['id']?.toString().trim() ?? '';
    if (id.isNotEmpty) return 'id:$id';
    // Stable across sessions for legacy records without identifiers.
    return 'text:${question['field0'] ?? ''}|${question['field1'] ?? ''}|${question['field2'] ?? ''}';
  }

  static DateTime? parseDate(dynamic value) =>
      DateTime.tryParse(value?.toString() ?? '');

  static bool isDue(Map<String, dynamic>? state, DateTime now) {
    if (state == null) return true;
    final due = parseDate(state['nextDue']);
    return due == null || !due.isAfter(now);
  }

  /// 0 = forgotten, 1 = difficult, 2 = remembered. Intervals: 1, 3, 7, 14, 30, 60 days.
  static Map<String, dynamic> grade({
    required String questionId,
    required Map<String, dynamic>? previous,
    required int rating,
    required DateTime now,
    double intervalMultiplier = 1,
  }) {
    if (questionId.trim().isEmpty ||
        rating < 0 ||
        rating > 2 ||
        !intervalMultiplier.isFinite ||
        intervalMultiplier < .5 ||
        intervalMultiplier > 2) {
      throw ArgumentError('Invalid question identifier or rating');
    }
    final previousStreak = (previous?['streak'] as num?)?.toInt() ?? 0;
    final streak = rating == 0
        ? 0
        : rating == 1
            ? 1
            : previousStreak + 1;
    const intervals = [1, 3, 7, 14, 30, 60];
    final baseDays = rating == 0
        ? 1
        : rating == 1
            ? 2
            : intervals[(streak - 1).clamp(0, intervals.length - 1)];
    // Explicit reset remains tomorrow, irrespective of study intensity.
    final proposedDays = (baseDays * intervalMultiplier).round();
    final days = rating == 0
        ? 1
        : proposedDays < 1
            ? 1
            : proposedDays > 120
                ? 120
                : proposedDays;
    return {
      'id': questionId,
      'streak': streak,
      'attempts': ((previous?['attempts'] as num?)?.toInt() ?? 0) + 1,
      'lastRating': rating,
      'lastReviewed': now.toIso8601String(),
      'nextDue': now.add(Duration(days: days)).toIso8601String(),
      'intervalDays': days,
      'intervalMultiplier': intervalMultiplier,
      'grading': 'self_reported',
    };
  }

  static List<Map<String, dynamic>> dueQuestions({
    required List<Map<String, dynamic>> questions,
    required List<Map<String, dynamic>> states,
    required DateTime now,
    double intervalMultiplier = 1,
  }) {
    final byId = {for (final state in states) state['id']?.toString(): state};
    return questions.where((q) => isDue(byId[questionKey(q)], now)).toList();
  }

  static Map<String, int> progress(
      List<Map<String, dynamic>> states, DateTime now) {
    final due = states.where((s) => isDue(s, now)).length;
    return {
      'reviewed': states.length,
      'due': due,
      'scheduled': states.length - due
    };
  }
}
