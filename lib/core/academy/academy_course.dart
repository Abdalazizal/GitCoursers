import 'academy_curriculum.dart';
import 'academy_track.dart';
import 'academy_duration.dart';

/// Course (دورة) rules: copying a course as a fresh draft with new IDs, the
/// publish requirement, and a guard that progress rows still point at real items.
class AcademyCourse {
  /// Copies a course and its live subtree as drafts. New IDs keep progress separate;
  /// only prerequisite links that stay inside the copied subtree are carried over.
  static ({List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links})
      copyCourse({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required String courseId,
    required String idPrefix,
    DateTime? now,
  }) {
    final byId = {for (final n in nodes) n['id'].toString(): n};
    final course = byId[courseId];
    if (course == null || course['type'] != 'course') {
      throw const FormatException('هذا العنصر ليس دورة');
    }
    final children = <String, List<Map<String, dynamic>>>{};
    for (final n in nodes) {
      if (n['archived'] == true || n['parentId'] == null) continue;
      children.putIfAbsent(n['parentId'].toString(), () => []).add(n);
    }
    final subtree = <Map<String, dynamic>>[course];
    final queue = <String>[courseId];
    final seen = <String>{courseId};
    while (queue.isNotEmpty) {
      final id = queue.removeLast();
      for (final child in children[id] ?? const <Map<String, dynamic>>[]) {
        if (seen.add(child['id'].toString())) {
          subtree.add(child);
          queue.add(child['id'].toString());
        }
      }
    }
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    final map = {
      for (final n in subtree) n['id'].toString(): '$idPrefix-${n['id']}'
    };
    final copies = <Map<String, dynamic>>[];
    for (final old in subtree) {
      final oldId = old['id'].toString();
      final isRoot = oldId == courseId;
      final parent = old['parentId']?.toString();
      copies.add({
        ...old,
        'id': map[oldId],
        'parentId': isRoot ? old['parentId'] : map[parent],
        'title': isRoot ? 'نسخة من ${old['title']}' : old['title'],
        'status': 'draft',
        'archived': false,
        'createdAt': time,
        'updatedAt': time,
      });
    }
    final copiedLinks = <Map<String, dynamic>>[];
    for (final link in links) {
      final before = map[link['beforeId']?.toString()];
      final after = map[link['afterId']?.toString()];
      if (before == null || after == null) continue;
      copiedLinks.add({
        ...link,
        'id': '$idPrefix-${link['id']}',
        'beforeId': before,
        'afterId': after
      });
    }
    final nextNodes = [...nodes, ...copies];
    final nextLinks = [...links, ...copiedLinks];
    final issues = AcademyCurriculum.validateAll(nextNodes, nextLinks);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return (nodes: nextNodes, links: nextLinks);
  }

  /// Progress rows whose lesson no longer exists at all. Archiving keeps the item, so it is not reported.
  static List<String> orphanProgress(List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> progressRows) {
    final ids = {for (final n in nodes) n['id'].toString()};
    return [
      for (final row in progressRows)
        if (!ids.contains(row['id'].toString())) row['id'].toString()
    ];
  }

  /// Live counts under one course: units, lessons, total lesson minutes, and lessons that state an outcome.
  /// Archived items are skipped together with their subtree.
  static Map<String, int> summary(
      String courseId, List<Map<String, dynamic>> nodes) {
    final children = <String, List<Map<String, dynamic>>>{};
    for (final n in nodes) {
      if (n['archived'] == true || n['parentId'] == null) continue;
      children.putIfAbsent(n['parentId'].toString(), () => []).add(n);
    }
    var units = 0, lessons = 0, seconds = 0, withOutcome = 0;
    final queue = <String>[courseId];
    final seen = <String>{courseId};
    while (queue.isNotEmpty) {
      final id = queue.removeLast();
      for (final child in children[id] ?? const <Map<String, dynamic>>[]) {
        if (!seen.add(child['id'].toString())) continue;
        queue.add(child['id'].toString());
        if (child['type'] == 'unit') units++;
        if (child['type'] == 'lesson') {
          lessons++;
          seconds += AcademyDuration.seconds(child);
          if ((child['outcome']?.toString().trim() ?? '').isNotEmpty) {
            withOutcome++;
          }
        }
      }
    }
    return {
      'units': units,
      'lessons': lessons,
      'minutes': AcademyDuration.legacyMinutes(seconds),
      'seconds': seconds,
      'withOutcome': withOutcome
    };
  }

  /// Share of lessons that state a learning outcome, rounded down. Zero when the course has no lessons.
  static int outcomePercent(Map<String, int> summary) {
    final lessons = summary['lessons'] ?? 0;
    return lessons == 0 ? 0 : (summary['withOutcome'] ?? 0) * 100 ~/ lessons;
  }

  /// Readiness messages a reviewer sees before publishing; empty when the course is ready.
  static List<String> readinessIssues(
      String courseId, List<Map<String, dynamic>> nodes) {
    final s = summary(courseId, nodes);
    final lessons = s['lessons'] ?? 0;
    if (lessons == 0) return const ['أضف درساً واحداً على الأقل قبل المراجعة'];
    final missing = lessons - (s['withOutcome'] ?? 0);
    return missing == 0 ? const [] : ['عدد الدروس بلا مخرجات تعلم: $missing'];
  }

  /// A course must contain at least one lesson before it can be published.
  static List<String> publishIssues(
      Map<String, dynamic> course, List<Map<String, dynamic>> nodes) {
    if (course['type'] != 'course') return const [];
    final lessons =
        AcademyTrack.summary(course['id'].toString(), nodes)['lessons'] ?? 0;
    return lessons == 0
        ? const ['أضف درساً واحداً على الأقل قبل نشر الدورة']
        : const [];
  }
}
