/// Bounded local audit of user-confirmed study-plan changes. Each event is a
/// record, so it can travel through the existing backup and optional sync.
/// This is an activity journal, not an unalterable forensic log.
library;

import '../learning/study_duration.dart';

class HomeEventLog {
  static const key = 'home_action_events_v1';
  static const limit = 800;
  static const kinds = <String>{
    'created',
    'completed',
    'reopened',
    'rescheduled',
    'edited'
  };

  static List<String> validate(List<Map<String, dynamic>> rows) {
    final issues = <String>[];
    final ids = <String>{};
    if (rows.length > limit) issues.add('عدد أحداث يزيد على الحد المسموح');
    for (final event in rows) {
      if (event['id'] is! String ||
          (event['id'] as String).isEmpty ||
          !ids.add(event['id'] as String)) {
        issues.add('حدث بلا معرف فريد');
      }
      if (!kinds.contains(event['kind']) ||
          event['entityId'] is! String ||
          (event['entityId'] as String).isEmpty ||
          event['title'] is! String ||
          (event['title'] as String).trim().isEmpty ||
          (event['title'] as String).length > 200) {
        issues.add('بيانات حدث غير صحيحة');
      }
      if (DateTime.tryParse(event['at']?.toString() ?? '') == null) {
        issues.add('وقت حدث غير صحيح');
      }
    }
    return issues;
  }

  static List<Map<String, dynamic>> forPlanChange({
    required List<Map<String, dynamic>> previous,
    required List<Map<String, dynamic>> updated,
    required List<Map<String, dynamic>> existing,
    required DateTime now,
    Map<String, String>? device,
  }) {
    final valid = validate(existing);
    if (valid.isNotEmpty) throw FormatException(valid.first);
    final old = {for (final row in previous) row['id']?.toString(): row};
    final next = existing.map((e) => Map<String, dynamic>.from(e)).toList();
    var sequence = 0;
    final usedIds = {for (final row in next) row['id']?.toString()};
    for (final current in updated) {
      final entityId = current['id']?.toString() ?? '';
      if (entityId.isEmpty) continue;
      final before = old[entityId];
      final changes = <String>[];
      if (before == null) {
        changes.add('created');
      } else {
        if (before['done'] != current['done']) {
          changes.add(current['done'] == true ? 'completed' : 'reopened');
        }
        if (before['date'] != current['date']) changes.add('rescheduled');
        if (before['title'] != current['title'] ||
            StudyDuration.seconds(before) != StudyDuration.seconds(current) ||
            before['notes'] != current['notes'] ||
            before['priority'] != current['priority'] ||
            before['startAt'] != current['startAt'] ||
            before['nodeId'] != current['nodeId']) {
          changes.add('edited');
        }
      }
      for (final kind in changes) {
        var id = 'action_${now.microsecondsSinceEpoch}_${sequence++}_$entityId';
        while (usedIds.contains(id)) {
          id = 'action_${now.microsecondsSinceEpoch}_${sequence++}_$entityId';
        }
        usedIds.add(id);
        next.add({
          'id': id,
          'kind': kind,
          'entityId': entityId,
          'title': current['title']?.toString() ?? 'مهمة',
          'at': now.toUtc().toIso8601String(),
          'date': current['date']?.toString() ?? '',
          if (before != null &&
              (kind == 'edited' ||
                  kind == 'rescheduled' ||
                  kind == 'completed' ||
                  kind == 'reopened'))
            'beforeTask': Map<String, dynamic>.from(before),
          if (before != null &&
              (kind == 'edited' ||
                  kind == 'rescheduled' ||
                  kind == 'completed' ||
                  kind == 'reopened'))
            'afterTask': Map<String, dynamic>.from(current),
          if (kind == 'rescheduled')
            'previousDate': before?['date']?.toString() ?? '',
          if (device != null) ...device
        });
      }
    }
    if (next.length > limit) next.removeRange(0, next.length - limit);
    final problems = validate(next);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    return next;
  }
}
