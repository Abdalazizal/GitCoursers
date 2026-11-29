import 'dart:math' as math;

/// Read-only progress evidence. A missing timestamp is not a zero-progress event.
class ProgressTrackingInsights {
  static Map<String, dynamic> analyze({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required DateTime start,
    required DateTime end,
    int buckets = 8,
  }) {
    if (end.isBefore(start) || buckets < 1 || buckets > 48) {
      throw const FormatException('Invalid progress analysis window');
    }
    final lessons = <String, Map<String, dynamic>>{
      for (final n in nodes)
        if (n['level'] == 5 && (n['id']?.toString() ?? '').isNotEmpty)
          n['id'].toString(): n,
    };
    final records = <String, Map<String, dynamic>>{};
    var duplicateRecords = 0;
    var orphanRecords = 0;
    var invalidTimestamps = 0;
    var missingTimestamps = 0;
    for (final record in progress) {
      final id = record['id']?.toString() ?? '';
      if (records.containsKey(id)) duplicateRecords++;
      records[id] = record;
      if (!lessons.containsKey(id)) orphanRecords++;
    }
    var done = 0, active = 0, notStarted = 0, verifiedCompletions = 0;
    final events = List<int>.filled(buckets, 0);
    final span =
        math.max(1, end.microsecondsSinceEpoch - start.microsecondsSinceEpoch);
    final recent = <Map<String, dynamic>>[];
    for (final entry in lessons.entries) {
      final record = records[entry.key];
      final state = record?['status'];
      if (state == 2) {
        done++;
        final raw = record?['completedAt'];
        if (raw == null || raw.toString().isEmpty) {
          missingTimestamps++;
        } else {
          final timestamp = DateTime.tryParse(raw.toString());
          if (timestamp == null) {
            invalidTimestamps++;
          } else if (!timestamp.isBefore(start) && !timestamp.isAfter(end)) {
            final offset =
                timestamp.microsecondsSinceEpoch - start.microsecondsSinceEpoch;
            final index = math.min(buckets - 1, (offset * buckets ~/ span));
            events[index]++;
            verifiedCompletions++;
            recent.add({
              'title': entry.value['title']?.toString() ?? 'درس',
              'at': timestamp.toIso8601String(),
              'id': entry.key
            });
          }
        }
      } else if (state == 1) {
        active++;
      } else {
        notStarted++;
      }
    }
    recent.sort((a, b) => (b['at'] as String).compareTo(a['at'] as String));
    return {
      'total': lessons.length,
      'done': done,
      'active': active,
      'notStarted': notStarted,
      'percent': lessons.isEmpty ? null : (done * 100 / lessons.length).round(),
      'verifiedCompletions': verifiedCompletions,
      'events': events,
      'duplicateRecords': duplicateRecords,
      'orphanRecords': orphanRecords,
      'invalidTimestamps': invalidTimestamps,
      'missingTimestamps': missingTimestamps,
      'recent': recent.take(20).toList(),
    };
  }
}
