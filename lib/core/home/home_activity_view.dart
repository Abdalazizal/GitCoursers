import 'dart:convert';
import '../learning/recent_activity.dart';
import 'home_hub.dart';

/// Pure presentation rules for the activity log. They never change stored records.
class HomeActivityView {
  /// Period choices in days back from today, inclusive. Null means no limit.
  static const periods = <String, int?>{
    'all': null,
    'today': 0,
    'week': 6,
    'month': 29
  };
  static const hiddenDetail = 'مخفي بإعداد الخصوصية';

  /// Keeps events whose local day lies within the chosen period.
  static List<Map<String, dynamic>> inPeriod(
      List<Map<String, dynamic>> events, String period, DateTime now) {
    if (!periods.containsKey(period)) throw ArgumentError('Unknown period');
    final back = periods[period];
    if (back == null) return events;
    final today = DateTime(now.year, now.month, now.day);
    final earliest = today.subtract(Duration(days: back));
    return events.where((event) {
      final at = DateTime.tryParse(event['timestamp']?.toString() ?? '');
      if (at == null) return false;
      final local = at.toLocal();
      final day = DateTime(local.year, local.month, local.day);
      return !day.isBefore(earliest) && !day.isAfter(today);
    }).toList();
  }

  /// When [hideAssessments] is set, assessment titles and results are replaced
  /// on the copy shown to the user. The source event keeps its identifiers.
  static List<Map<String, dynamic>> privacy(List<Map<String, dynamic>> events,
      {required bool hideAssessments}) {
    return events.map((event) {
      final copy = Map<String, dynamic>.from(event);
      if (hideAssessments && copy['type'] == 'assessment') {
        copy['title'] = 'تقييم مخفي';
        copy['detail'] = hiddenDetail;
      }
      return copy;
    }).toList();
  }

  /// Plain-language label for the kind of source an event points to.
  static String sourceLabel(Map<String, dynamic> event) =>
      switch (event['type']) {
        'task' || 'action' => 'خطة الدراسة',
        'lesson' => 'عنصر تعليمي',
        'assessment' => 'تقييم',
        'focus' => 'جلسة تركيز',
        _ => 'مصدر غير معروف',
      };

  /// Subject title of an entry: a lesson's own subject, or the subject of the
  /// lesson behind a task. Returns null when the link is no longer stored.
  static String? subjectOf(Map<String, dynamic> event,
      {required List<Map<String, dynamic>> plan,
      required List<Map<String, dynamic>> nodes}) {
    final id = event['entityId']?.toString() ?? '';
    if (id.isEmpty) return null;
    if (event['type'] == 'lesson') return RecentActivity.subjectFor(id, nodes);
    if (event['type'] == 'task' || event['type'] == 'action') {
      for (final task in plan) {
        if (task['id']?.toString() == id) {
          return RecentActivity.subjectFor(
              task['nodeId']?.toString() ?? '', nodes);
        }
      }
    }
    return null;
  }

  static List<Map<String, dynamic>> inSubject(
          List<Map<String, dynamic>> events, String subject,
          {required List<Map<String, dynamic>> plan,
          required List<Map<String, dynamic>> nodes}) =>
      events
          .where((e) => subjectOf(e, plan: plan, nodes: nodes) == subject)
          .toList();

  /// Reverses one action-journal entry on the plan, but only when nothing
  /// changed that task afterwards and the task still shows the state the entry
  /// produced. Otherwise throws a FormatException with the reason, which the
  /// screen shows to the user. Returns the new plan; the caller saves it, and the
  /// reversal is journaled as a new entry.
  static List<Map<String, dynamic>> undo({
    required List<Map<String, dynamic>> journal,
    required List<Map<String, dynamic>> plan,
    required String eventId,
    required DateTime now,
  }) {
    final index = journal.indexWhere((e) => e['id'] == eventId);
    if (index < 0) throw const FormatException('لم يُعثر على الحدث');
    final event = journal[index];
    final taskId = event['entityId']?.toString() ?? '';
    // Several event kinds can be emitted by ONE atomic plan edit. Those
    // siblings share the exact recorded timestamp and resulting snapshot.
    // They are not independent subsequent user actions.
    final later = journal.skip(index + 1).any((e) =>
        e['entityId'] == taskId &&
        !(e['at'] == event['at'] &&
            event['afterTask'] is Map &&
            e['afterTask'] is Map &&
            jsonEncode(e['afterTask']) == jsonEncode(event['afterTask'])));
    if (later) {
      throw const FormatException(
          'توجد تغييرات لاحقة على هذه المهمة؛ لا يمكن التراجع عنها هنا');
    }
    final matches = plan.where((t) => t['id']?.toString() == taskId).toList();
    if (matches.length != 1) {
      throw const FormatException('المهمة لم تعد موجودة في الخطة');
    }
    final task = matches.single;
    // New journal entries retain the exact before/after row for safe undo of
    // edits and reschedules, including time, duration and notes. Legacy
    // reschedules without snapshots retain the date-only compatibility path.
    if (event['kind'] == 'edited' ||
        event['kind'] == 'rescheduled' ||
        event['kind'] == 'completed' ||
        event['kind'] == 'reopened') {
      final before = event['beforeTask'];
      final after = event['afterTask'];
      if (before is Map && after is Map) {
        if (before['id'] != taskId ||
            after['id'] != taskId ||
            jsonEncode(after) != jsonEncode(task)) {
          throw const FormatException(
              'تغيّرت بيانات المهمة بعد الحدث؛ التراجع غير آمن');
        }
        return plan
            .map((row) => row['id'] == taskId
                ? Map<String, dynamic>.from(before)
                : Map<String, dynamic>.from(row))
            .toList();
      }
      if (event['kind'] == 'edited' || event['kind'] == 'reopened') {
        throw const FormatException('النسخة السابقة غير محفوظة لهذا التعديل');
      }
    }
    switch (event['kind']) {
      case 'completed':
        if (task['done'] != true) {
          throw const FormatException('المهمة لم تعد مكتملة');
        }
        return HomeHub.completeTask(plan, taskId, false, now);
      case 'reopened':
        throw const FormatException('النسخة السابقة غير محفوظة لإعادة الفتح');
      case 'rescheduled':
        if (task['date']?.toString() != event['date']?.toString()) {
          throw const FormatException('تغيّر موعد المهمة بعد هذا الحدث');
        }
        final previous = HomeHub.validDate(event['previousDate']);
        if (previous == null) {
          throw const FormatException('الموعد السابق غير محفوظ');
        }
        return HomeHub.rescheduleTask(plan, taskId, previous);
      default:
        throw const FormatException('لا يمكن التراجع عن هذا النوع من الأحداث');
    }
  }

  static const taskStatuses = <String>{'all', 'completed', 'open'};

  /// Filters task-related entries by task state. Lessons, assessments and focus
  /// sessions have no task state, so they are hidden while a status is chosen.
  /// Completion entries count as completed; creation, reopening, rescheduling
  /// and edits count as open work.
  static List<Map<String, dynamic>> byTaskStatus(
      List<Map<String, dynamic>> events, String status) {
    if (!taskStatuses.contains(status)) {
      throw ArgumentError('Unknown task status');
    }
    if (status == 'all') return events;
    return events.where((e) {
      if (e['type'] == 'task') return status == 'completed';
      if (e['type'] == 'action') {
        final completed = e['kind'] == 'completed';
        return status == 'completed' ? completed : !completed;
      }
      return false;
    }).toList();
  }

  /// Counts entries per type, for the summary chips. Each count comes from the
  /// records themselves, so tapping a count filters those same records.
  static Map<String, int> countByType(List<Map<String, dynamic>> events) {
    final counts = <String, int>{};
    for (final e in events) {
      final type = e['type']?.toString() ?? 'other';
      counts[type] = (counts[type] ?? 0) + 1;
    }
    return counts;
  }

  /// Minutes of focus recorded on [now]'s local day, from saved session seconds.
  /// Invalid rows are skipped rather than guessed.
  static int focusSecondsOn(List<Map<String, dynamic>> focus, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    var seconds = 0;
    for (final session in focus) {
      final ended = DateTime.tryParse(session['endedAt']?.toString() ?? '');
      final value = session['seconds'];
      if (ended == null || value is! int || value < 0) continue;
      final local = ended.toLocal();
      if (DateTime(local.year, local.month, local.day) == today) {
        seconds += value;
      }
    }
    return seconds;
  }

  /// Legacy whole-minute view; new consumers should use focusSecondsOn.
  static int focusMinutesOn(List<Map<String, dynamic>> focus, DateTime now) =>
      focusSecondsOn(focus, now) ~/ 60;
}
