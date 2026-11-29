/// Trends of self-reported recall. Not a verified measure of mastery.
class AssessmentTrends {
  static List<Map<String, dynamic>> timeline(List<Map<String, dynamic>> history,
      {String? subject}) {
    final points = <Map<String, dynamic>>[];
    for (final attempt in history) {
      final date = DateTime.tryParse(attempt['completedAt']?.toString() ?? '');
      if (date == null) continue;
      int? total;
      int? recalled;
      if (subject == null) {
        final t = attempt['total'];
        final c = attempt['correct'];
        if (t is int && c is int) {
          total = t;
          recalled = c;
        }
      } else {
        final subjects = attempt['bySubject'];
        if (subjects is Map && subjects[subject] is Map) {
          final stats = subjects[subject] as Map;
          if (stats['total'] is int && stats['correct'] is int) {
            total = stats['total'] as int;
            recalled = stats['correct'] as int;
          }
        }
      }
      if (total == null ||
          recalled == null ||
          total <= 0 ||
          recalled < 0 ||
          recalled > total) {
        continue;
      }
      points.add({
        'date': date,
        'total': total,
        'recalled': recalled,
        'percent': (100 * recalled / total).round()
      });
    }
    points.sort(
        (a, b) => (a['date'] as DateTime).compareTo(b['date'] as DateTime));
    return points;
  }

  /// Compare the two most recent valid attempts, not averages over unequal samples.
  static int? latestChange(List<Map<String, dynamic>> points) {
    if (points.length < 2) return null;
    return (points.last['percent'] as int) -
        (points[points.length - 2]['percent'] as int);
  }

  /// Suggested review subjects are ordered by aggregated self-reported recall.
  static List<String> reviewPriorities(List<Map<String, dynamic>> subjects,
      {int threshold = 70}) {
    return subjects
        .where((item) =>
            item['percent'] is int &&
            (item['percent'] as int) < threshold &&
            item['subject'] is String)
        .map((item) => item['subject'] as String)
        .toList();
  }
}
