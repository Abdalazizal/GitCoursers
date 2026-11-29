/// Read-only, linear-time audit of the curriculum and lesson progress.
/// Never changes stored data or fabricates historical events.
class ProgressIntegrityAudit {
  static Map<String, dynamic> inspect({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
  }) {
    final ids = <String>{};
    final lessonIds = <String>{};
    var duplicateNodes = 0;
    for (final node in nodes) {
      final id = node['id']?.toString() ?? '';
      if (id.isEmpty || !ids.add(id)) duplicateNodes++;
      if (node['level'] == 5 || node['level'] == 6) lessonIds.add(id);
    }
    final seen = <String>{};
    final affected = <String>{};
    var duplicateProgress = 0, orphanProgress = 0;
    var invalidStatus = 0, invalidHistory = 0, brokenChain = 0;
    var duplicateEvents = 0, futureEvents = 0;
    final now = DateTime.now().toUtc();
    for (final row in progress) {
      final id = row['id']?.toString() ?? '';
      if (id.isEmpty || !seen.add(id)) {
        duplicateProgress++;
        affected.add(id);
      }
      if (!lessonIds.contains(id)) {
        orphanProgress++;
        affected.add(id);
      }
      final status = row['status'];
      if (status is! int || status < 0 || status > 2) {
        invalidStatus++;
        affected.add(id);
      }
      final events = row['transitions'];
      if (events != null && events is! List) {
        invalidHistory++;
        affected.add(id);
        continue;
      }
      DateTime? last;
      int? previous;
      final signatures = <String>{};
      for (final event in events is List ? events : const []) {
        if (event is! Map) {
          invalidHistory++;
          affected.add(id);
          continue;
        }
        final from = event['from'], to = event['to'];
        final at = DateTime.tryParse(event['at']?.toString() ?? '');
        if (at == null ||
            from is! int ||
            to is! int ||
            from < 0 ||
            from > 2 ||
            to < 0 ||
            to > 2 ||
            from == to) {
          invalidHistory++;
          affected.add(id);
          continue;
        }
        final signature = '$from:$to:${at.toUtc().toIso8601String()}';
        if (!signatures.add(signature)) {
          duplicateEvents++;
          affected.add(id);
        }
        if (previous != null && previous != from ||
            last != null && at.isBefore(last)) {
          brokenChain++;
          affected.add(id);
        }
        if (at.isAfter(now)) {
          futureEvents++;
          affected.add(id);
        }
        last = at;
        previous = to;
      }
      if (previous != null && previous != status) {
        brokenChain++;
        affected.add(id);
      }
    }
    final affectedIds = affected.toList()..sort();
    return {
      'totalNodes': nodes.length,
      'totalProgress': progress.length,
      'duplicateNodes': duplicateNodes,
      'duplicateProgress': duplicateProgress,
      'orphanProgress': orphanProgress,
      'invalidStatus': invalidStatus,
      'invalidHistory': invalidHistory,
      'brokenChain': brokenChain,
      'duplicateEvents': duplicateEvents,
      'futureEvents': futureEvents,
      'affectedCount': affectedIds.length,
      'affectedIds': affectedIds.take(100).toList(),
      'truncated': affectedIds.length > 100,
    };
  }
}
