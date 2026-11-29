import '../learning/recent_activity.dart';
import 'home_activity_view.dart';
import '../learning/study_plan.dart';
import '../learning/study_duration.dart';
import '../learning/day_plan_schedule.dart';
import 'home_hub.dart';

/// Pure rules for acting on a learning suggestion. Nothing here writes data:
/// the caller saves the returned plan through the normal, journaled path.
class HomeRecommendationActions {
  /// Plain-language source of each suggestion, so the user can judge its strength.
  static String evidenceLabel(String type) => switch (type) {
        'task' => 'موعد صريح في خطتك',
        'lesson' => 'سجل حالة الدرس أو رابط صريح من سؤال',
        'assessment' => 'تقدير ذاتي للتذكر، وليس درجة إتقان',
        _ => 'مصدر غير معروف',
      };

  /// Moves lessons whose prerequisites are not complete out of the visible list.
  /// [unmetById] maps a lesson ID to the titles still required.
  static Map<String, List<Map<String, dynamic>>> splitBlocked(
      List<Map<String, dynamic>> rows, Map<String, List<String>> unmetById) {
    final visible = <Map<String, dynamic>>[];
    final blocked = <Map<String, dynamic>>[];
    for (final row in rows) {
      final unmet =
          row['type'] == 'lesson' ? unmetById[row['id']?.toString()] : null;
      if (unmet == null || unmet.isEmpty) {
        visible.add(row);
      } else {
        blocked.add(
            {...row, 'reason': 'محجوب: يلزم إكمال ${unmet.join('، ')} أولاً'});
      }
    }
    return {'visible': visible, 'blocked': blocked};
  }

  /// Minutes still free in the daily goal for [now]'s day; never negative.
  static int remainingMinutes(
      List<Map<String, dynamic>> plan, DateTime now, int dailyGoal) {
    final planned = HomeHub.dailyStats(plan, now)['plannedMinutes'] ?? 0;
    final left = dailyGoal - planned;
    return left < 0 ? 0 : left;
  }

  /// Adds a suggested lesson to today's plan. Refuses a lesson that already has
  /// an unfinished task, so accepting twice never duplicates it.
  static List<Map<String, dynamic>> acceptLesson(
      List<Map<String, dynamic>> plan,
      {required Map<String, dynamic> row,
      required DateTime now,
      DateTime? scheduledAt}) {
    if (row['type'] != 'lesson') {
      throw const FormatException('لا يُقبل هذا النوع من الاقتراح هنا');
    }
    final lessonId = row['id']?.toString() ?? '';
    if (lessonId.isEmpty) throw const FormatException('اقتراح بلا مرجع درس');
    final exists =
        plan.any((t) => t['nodeId'] == lessonId && t['done'] != true);
    if (exists) {
      throw const FormatException('هذا الدرس موجود في خطتك غير المكتملة');
    }
    final rawMinutes = row['minutes'];
    final rawSeconds = row['durationSeconds'];
    final seconds = rawSeconds is int && rawSeconds > 0
        ? rawSeconds.clamp(300, 7200).toInt()
        : (rawMinutes is int ? rawMinutes.clamp(5, 120).toInt() : 25) * 60;
    final minutes = StudyDuration.roundedMinutes(seconds);
    if (scheduledAt != null && !scheduledAt.isAfter(now)) {
      throw const FormatException('موعد التوصية يجب أن يكون في المستقبل');
    }
    final id = 'rec-$lessonId-${now.microsecondsSinceEpoch}';
    final record = <String, dynamic>{
      'id': id,
      'nodeId': lessonId,
      'title': row['title']?.toString() ?? 'درس مقترح',
      'date': HomeHub.day(scheduledAt ?? now),
      if (scheduledAt != null) 'startAt': DayPlanSchedule.encode(scheduledAt),
      'minutes': minutes,
      'durationSeconds': seconds,
      'done': false,
      'source': 'home_recommendation'
    };
    final next = [...plan.map((t) => Map<String, dynamic>.from(t)), record];
    if (scheduledAt != null &&
        DayPlanSchedule.conflicts(next).any((c) => c.contains(id))) {
      throw const FormatException('الموعد المختار يتعارض مع مهمة أخرى');
    }
    final issues = StudyPlan.validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  static const priorities = <String, String>{
    'all': 'كل الأولويات',
    'high': 'عالية',
    'medium': 'متوسطة',
    'low': 'منخفضة'
  };

  /// Subject of a suggestion: a lesson's own subject, a task's lesson subject, or the subject named by an assessment suggestion.
  static String? subjectOf(Map<String, dynamic> row,
      {required List<Map<String, dynamic>> plan,
      required List<Map<String, dynamic>> nodes}) {
    final id = row['id']?.toString() ?? '';
    switch (row['type']) {
      case 'assessment':
        return id.isEmpty ? null : id;
      case 'lesson':
        return RecentActivity.subjectFor(id, nodes);
      case 'task':
        for (final task in plan) {
          if (task['id']?.toString() == id) {
            return RecentActivity.subjectFor(
                task['nodeId']?.toString() ?? '', nodes);
          }
        }
        return null;
      default:
        return null;
    }
  }

  /// Filters suggestions by type, subject and priority. Priority bands: 90 and above is high, 60 to 89 is medium, below 60 is low.
  static List<Map<String, dynamic>> filter(List<Map<String, dynamic>> rows,
      {String type = 'all',
      String? subject,
      String priority = 'all',
      required List<Map<String, dynamic>> plan,
      required List<Map<String, dynamic>> nodes}) {
    if (!priorities.containsKey(priority)) {
      throw ArgumentError('Unknown priority');
    }
    return rows.where((row) {
      if (type != 'all' && row['type'] != type) return false;
      if (subject != null &&
          subjectOf(row, plan: plan, nodes: nodes) != subject) {
        return false;
      }
      if (priority == 'all') return true;
      final score = row['score'] is int ? row['score'] as int : 0;
      return switch (priority) {
        'high' => score >= 90,
        'medium' => score >= 60 && score < 90,
        _ => score < 60,
      };
    }).toList();
  }

  /// Quality of accepted suggestions, from records only: how many accepted
  /// tasks exist and how many of them were completed. Dismissals are counted as
  /// recorded; they are not a judgement of the suggestion.
  static Map<String, int> qualityStats(
      List<Map<String, dynamic>> plan, Object? dismissals) {
    final accepted =
        plan.where((t) => t['source'] == 'home_recommendation').toList();
    final completed = accepted.where((t) => t['done'] == true).length;
    final dismissed = dismissals is List ? dismissals.length : 0;
    return {
      'accepted': accepted.length,
      'completed': completed,
      'dismissed': dismissed
    };
  }

  /// Records behind the quality counts: accepted suggestions, optionally only completed ones.
  static List<Map<String, dynamic>> acceptedRecords(
      List<Map<String, dynamic>> plan,
      {bool completedOnly = false}) {
    return plan
        .where((t) =>
            t['source'] == 'home_recommendation' &&
            (!completedOnly || t['done'] == true))
        .map((t) => Map<String, dynamic>.from(t))
        .toList();
  }

  static const acceptedStatuses = <String, String>{
    'all': 'الكل',
    'completed': 'مكتملة',
    'open': 'غير مكتملة'
  };

  /// Accepted suggestions whose planned day falls in [period] (all, today, week, month), counted back from [now].
  /// [status] narrows them to completed or open records.
  static List<Map<String, dynamic>> acceptedInPeriod(
      List<Map<String, dynamic>> plan, String period, DateTime now,
      {String status = 'all'}) {
    if (!HomeActivityView.periods.containsKey(period)) {
      throw ArgumentError('Unknown period');
    }
    if (!acceptedStatuses.containsKey(status)) {
      throw ArgumentError('Unknown status');
    }
    final records = acceptedRecords(plan, completedOnly: status == 'completed')
        .where((r) => status != 'open' || r['done'] != true)
        .toList();
    final back = HomeActivityView.periods[period];
    if (back == null) return records;
    final today = DateTime(now.year, now.month, now.day);
    final earliest = today.subtract(Duration(days: back));
    return records.where((r) {
      final due = HomeHub.validDate(r['date']);
      if (due == null) return false;
      final day = DateTime(due.year, due.month, due.day);
      return !day.isBefore(earliest) && !day.isAfter(today);
    }).toList();
  }
}
