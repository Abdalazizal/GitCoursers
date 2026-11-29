/// Aggregates self-reported assessment history; never interprets it as verified mastery.
class AssessmentInsights {
  static List<Map<String, dynamic>> bySubject(
      List<Map<String, dynamic>> history) {
    final totals = <String, List<int>>{};
    for (final attempt in history) {
      final raw = attempt['bySubject'];
      if (raw is! Map) continue;
      for (final entry in raw.entries) {
        if (entry.value is! Map) continue;
        final values = entry.value as Map;
        final total = values['total'];
        final correct = values['correct'];
        if (total is! int ||
            correct is! int ||
            total <= 0 ||
            correct < 0 ||
            correct > total) {
          continue;
        }
        final subject = entry.key.toString().trim().isEmpty
            ? 'غير مصنف'
            : entry.key.toString().trim();
        final counts = totals.putIfAbsent(subject, () => [0, 0, 0]);
        counts[0] += total;
        counts[1] += correct;
        counts[2]++;
      }
    }
    final results = [
      for (final entry in totals.entries)
        {
          'subject': entry.key,
          'questions': entry.value[0],
          'recalled': entry.value[1],
          'attempts': entry.value[2],
          'percent': (100 * entry.value[1] / entry.value[0]).round(),
        }
    ];
    results.sort((a, b) {
      final rate = (a['percent'] as int).compareTo(b['percent'] as int);
      return rate != 0
          ? rate
          : (a['subject'] as String).compareTo(b['subject'] as String);
    });
    return results;
  }
}
