/// Per-node learning progress; stored separately from the curriculum graph.
class LessonProgress {
  static const key = 'stage3_lesson_progress';
  static const statuses = ['لم يبدأ', 'قيد الدراسة', 'مكتمل'];

  static List<String> validate(List<Map<String, dynamic>> records) {
    final errors = <String>[];
    final seen = <String>{};
    for (final r in records) {
      final id = r['id'];
      final status = r['status'];
      if (id is! String || id.trim().isEmpty || !seen.add(id)) {
        errors.add('معرّف تقدم مفقود أو مكرر');
      }
      if (status is! int || status < 0 || status > 2) {
        errors.add('حالة تقدم غير صالحة: $id');
      }
      final completedAt = r['completedAt'];
      if (completedAt != null &&
          DateTime.tryParse(completedAt.toString()) == null) {
        errors.add('تاريخ إكمال غير صالح: $id');
      }
      final transitions = r['transitions'];
      final eventIds = <String>{};
      DateTime? lastEvent;
      int? previousTo;
      if (transitions != null && transitions is! List) {
        errors.add('سجل انتقالات غير صالح: $id');
      } else if (transitions is List) {
        for (final event in transitions) {
          if (event is Map &&
              event['at'] is String &&
              event['from'] is int &&
              event['to'] is int) {
            final signature = '${event['from']}:${event['to']}:${event['at']}';
            if (!eventIds.add(signature)) errors.add('حدث تقدم مكرر: $id');
            final timestamp = DateTime.tryParse(event['at'] as String);
            if (timestamp != null &&
                lastEvent != null &&
                timestamp.isBefore(lastEvent)) {
              errors.add('ترتيب زمني غير صالح: $id');
            }
            if (timestamp != null) lastEvent = timestamp;
            if (previousTo != null && event['from'] != previousTo) {
              errors.add('سلسلة انتقالات غير متصلة: $id');
            }
            if (event['from'] == event['to']) {
              errors.add('انتقال بلا تغيير: $id');
            }
            previousTo = event['to'] as int;
          }
          if (event is! Map ||
              event['from'] is! int ||
              event['to'] is! int ||
              (event['from'] as int) < 0 ||
              (event['from'] as int) > 2 ||
              (event['to'] as int) < 0 ||
              (event['to'] as int) > 2 ||
              DateTime.tryParse(event['at']?.toString() ?? '') == null) {
            errors.add('انتقال حالة غير صالح: $id');
            break;
          }
        }
      }
      if (previousTo != null && previousTo != status) {
        errors.add('آخر انتقال لا يطابق الحالة الحالية: $id');
      }
      final position = r['position'];
      if (position != null &&
          (position is! int || position < 0 || position > 100)) {
        errors.add('موضع داخل الدرس غير صالح: $id');
      }
    }
    return errors;
  }

  /// Position inside a lesson, as a percentage 0-100. Only a lesson in progress keeps one.
  /// Saving it does not change updatedAt, so browsing a lesson never counts as new activity.
  static List<Map<String, dynamic>> setPosition(
      List<Map<String, dynamic>> records, String id, int percent) {
    if (percent < 0 || percent > 100) {
      throw const FormatException('Position must be 0-100');
    }
    final index = records.indexWhere((r) => r['id'] == id);
    if (index < 0 || records[index]['status'] != 1) {
      throw const FormatException(
          'Position applies to lessons in progress only');
    }
    final next = records.map((r) => Map<String, dynamic>.from(r)).toList();
    next[index]['position'] = percent;
    return next;
  }

  static List<Map<String, dynamic>> update(
      List<Map<String, dynamic>> records, String id, int status,
      {DateTime? now}) {
    if (id.trim().isEmpty || status < 0 || status > 2) {
      throw const FormatException('Invalid progress update');
    }
    final at = (now ?? DateTime.now()).toUtc().toIso8601String();
    if (validate(records).isNotEmpty) {
      throw const FormatException('Invalid existing progress');
    }
    final next = records.map((r) => Map<String, dynamic>.from(r)).toList();
    final index = next.indexWhere((r) => r['id'] == id);
    // Repeated status writes are idempotent: they do not fabricate activity.
    if (index >= 0 && next[index]['status'] == status) return next;
    final record = <String, dynamic>{
      'id': id,
      'status': status,
      'updatedAt': at,
      'completedAt': status == 2 ? at : null,
    };
    // Append-only transitions are persisted atomically in the existing progress record.
    // Never reconstruct historical transitions from the latest status.
    final previous = index < 0 ? 0 : (next[index]['status'] as int? ?? 0);
    final rawHistory = index < 0 ? null : next[index]['transitions'];
    final transitions = <Map<String, dynamic>>[
      if (rawHistory is List)
        for (final event in rawHistory)
          if (event is Map) Map<String, dynamic>.from(event),
    ];
    if (transitions.isNotEmpty) {
      final last = DateTime.tryParse(transitions.last['at']?.toString() ?? '');
      if (last != null && DateTime.parse(at).isBefore(last)) {
        throw const FormatException(
            'Transition timestamp precedes recorded history');
      }
    }
    if (previous != status) {
      transitions.add({'from': previous, 'to': status, 'at': at});
    }
    record['transitions'] = transitions;
    if (index >= 0) {
      if (status == 2 && next[index]['status'] == 2) {
        record['completedAt'] = next[index]['completedAt'] ?? at;
      }
      // Keep the position only while the lesson stays in progress; completing it or resetting it drops it.
      if (status == 1 &&
          next[index]['status'] == 1 &&
          next[index]['position'] != null) {
        record['position'] = next[index]['position'];
      }
      // The position reached before completion is kept separately, so a completion rule can still check it.
      if (status == 2) {
        final carried = next[index]['status'] == 1
            ? next[index]['position']
            : next[index]['positionAtCompletion'];
        if (carried is int) record['positionAtCompletion'] = carried;
      }
      next[index] = record;
    } else {
      next.add(record);
    }
    return next;
  }

  static Map<String, int> counts(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> records,
      {int? level}) {
    final states = {for (final r in records) r['id'].toString(): r['status']};
    final selected = nodes.where((n) => level == null || n['level'] == level);
    var completed = 0;
    var active = 0;
    var total = 0;
    for (final node in selected) {
      total++;
      final state = states[node['id']?.toString()];
      if (state == 2) completed++;
      if (state == 1) active++;
    }
    return {
      'total': total,
      'completed': completed,
      'active': active,
      'notStarted': total - completed - active
    };
  }
}
