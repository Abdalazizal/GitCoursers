import 'academy_curriculum.dart';
import 'academy_track.dart';
import 'academy_duration.dart';
import 'academy_units.dart';

/// Week (أسبوع) rules: optional weeks, learning time derived from lessons,
/// a target and points set by the author, and redistribution of unfinished
/// lessons when a week falls behind. Lesson IDs never change, so progress holds.
class AcademyWeeks {
  static const maxTargetHours = 100;
  static const maxPoints = 1000;

  /// Learning minutes of a week, summed from its active lessons.
  static int minutes(String weekId, List<Map<String, dynamic>> nodes) =>
      AcademyDuration.legacyMinutes(seconds(weekId, nodes));

  static int seconds(String weekId, List<Map<String, dynamic>> nodes) =>
      AcademyTrack.summary(weekId, nodes)['seconds'] ?? 0;

  /// Next sibling week of the same unit, by stored order; null when there is none.
  static String? nextWeekId(String weekId, List<Map<String, dynamic>> nodes) {
    final week = nodes.where((n) => n['id'] == weekId).firstOrNull;
    if (week == null || week['type'] != 'week') return null;
    final siblings = nodes
        .where((n) =>
            n['type'] == 'week' &&
            n['archived'] != true &&
            n['parentId'] == week['parentId'])
        .toList()
      ..sort(AcademyUnits.compareOrder);
    final index = siblings.indexWhere((n) => n['id'] == weekId);
    if (index < 0 || index + 1 >= siblings.length) return null;
    return siblings[index + 1]['id'].toString();
  }

  /// Moves a delayed week's unfinished lessons into the next week. Published
  /// and archived lessons stay where they are; links and IDs are unchanged.
  static ({List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links})
      redistribute({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required String delayedWeekId,
    required String nextWeekId,
    DateTime? now,
  }) {
    if (delayedWeekId == nextWeekId) {
      throw const FormatException('اختر أسبوعاً آخر للتوزيع');
    }
    final byId = {for (final n in nodes) n['id'].toString(): n};
    final delayed = byId[delayedWeekId];
    final next = byId[nextWeekId];
    if (delayed?['type'] != 'week' || next?['type'] != 'week') {
      throw const FormatException('التوزيع يكون بين أسبوعين فقط');
    }
    if (delayed?['parentId'] != next?['parentId']) {
      throw const FormatException(
          'لا يُوزَّع الدرس بين أسبوعين لوحدتين مختلفتين');
    }
    final movable = nodes
        .where((n) =>
            n['type'] == 'lesson' &&
            n['parentId'] == delayedWeekId &&
            n['archived'] != true &&
            n['status'] != 'published')
        .map((n) => n['id'].toString())
        .toSet();
    if (movable.isEmpty) {
      throw const FormatException('لا توجد دروس غير منشورة للتوزيع');
    }
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    final nextNodes = [
      for (final n in nodes)
        if (movable.contains(n['id'].toString()))
          {...n, 'parentId': nextWeekId, 'updatedAt': time}
        else
          n
    ];
    final issues = AcademyCurriculum.validateAll(nextNodes, links);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return (nodes: nextNodes, links: links);
  }

  /// A week must contain at least one lesson before publishing.
  static List<String> publishIssues(
      Map<String, dynamic> week, List<Map<String, dynamic>> nodes) {
    if (week['type'] != 'week') return const [];
    final lessons =
        AcademyTrack.summary(week['id'].toString(), nodes)['lessons'] ?? 0;
    return lessons == 0
        ? const ['أضف درساً واحداً على الأقل قبل نشر الأسبوع']
        : const [];
  }

  static List<String> fieldIssues(Map<String, dynamic> node) {
    if (node['type'] != 'week') return const [];
    final id = node['id'];
    final issues = <String>[];
    final hours = node['targetHours'];
    if (hours != null &&
        (hours is! int || hours < 0 || hours > maxTargetHours)) {
      issues.add('الهدف الزمني للأسبوع غير صالح: $id');
    }
    final points = node['achievementPoints'];
    if (points != null &&
        (points is! int || points < 0 || points > maxPoints)) {
      issues.add('نقاط الأسبوع غير صالحة: $id');
    }
    return issues;
  }
}
