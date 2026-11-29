import 'academy_duration.dart';
import 'academy_curriculum.dart';

/// Inspectable, local-only authoring diagnostics. Numbers in this report
/// never represent assessment mastery, certification or server approval.
class CurriculumQuality {
  const CurriculumQuality._();

  static List<String> nodeIssues(
    Map<String, dynamic> node,
    List<Map<String, dynamic>> all,
    List<Map<String, dynamic>> links,
  ) {
    final id = node['id'].toString();
    final type = node['type'].toString();
    final result = <String>[];
    if (node['archived'] == true) return ['العنصر مؤرشف، ولا يظهر للمتعلم'];
    final published = node['status'] == 'published';
    if (!published) {
      result.add(
          'غير منشور: ${AcademyCurriculum.stateLabels[node['status']] ?? 'حالة مجهولة'}');
    }
    if (node['sourceRef']?.toString().trim().isEmpty ?? true) {
      result.add('مرجع المصدر أو الترخيص غير محدد');
    }
    if (node['outcome']?.toString().trim().isEmpty ?? true) {
      result.add('مخرجات التعلم غير محددة');
    }
    if (type == 'lesson') {
      if (node['body']?.toString().trim().isEmpty ?? true) {
        result.add('الدرس بلا محتوى قابل للقراءة');
      }
    }
    if (type == 'course' ||
        type == 'program' ||
        type == 'track' ||
        type == 'unit' ||
        type == 'week') {
      final children =
          all.where((e) => e['parentId'] == id && e['archived'] != true);
      if (children.isEmpty) result.add('لا يحتوي على عناصر تعليمية فرعية');
      if (published &&
          children.isNotEmpty &&
          !children.any((e) => e['status'] == 'published')) {
        result.add('لا يوجد عنصر فرعي منشور');
      }
    }
    if (type == 'lesson' || type == 'skill') {
      final prereqs = links.where((e) => e['afterId'] == id);
      for (final link in prereqs) {
        final before =
            all.where((n) => n['id'] == link['beforeId']).firstOrNull;
        if (before == null ||
            before['archived'] == true ||
            before['status'] != 'published') {
          result.add('متطلب سابق غير منشور أو مؤرشف: ${link['beforeId']}');
        }
      }
    }
    return List.unmodifiable(result);
  }

  static Map<String, int> statusCounts(List<Map<String, dynamic>> nodes) {
    return <String, int>{
      for (final s in AcademyCurriculum.states)
        s: nodes.where((n) => n['status'] == s && n['archived'] != true).length,
      'archived': nodes.where((n) => n['archived'] == true).length,
    };
  }

  /// Counts each published, visibly reachable lesson once per ancestor.
  /// Building the index once is O(lessons * depth), rather than one full graph
  /// scan for every card in the authoring quality report.
  static Map<String, StudyCoverage> coverageIndex(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress) {
    final byId = {for (final n in nodes) n['id'].toString(): n};
    final complete = <String>{
      for (final p in progress)
        if (p['status'] == 2) p['id'].toString()
    };
    final active = <String>{
      for (final p in progress)
        if (p['status'] == 1) p['id'].toString()
    };
    final totals = <String, List<int>>{};
    for (final lesson in nodes) {
      if (lesson['type'] != 'lesson' ||
          lesson['status'] != 'published' ||
          lesson['archived'] == true) {
        continue;
      }
      var currentId = lesson['id'].toString();
      final path = <String>[];
      final visited = <String>{};
      var valid = true;
      while (visited.add(currentId)) {
        final node = byId[currentId];
        if (node == null ||
            node['status'] != 'published' ||
            node['archived'] == true) {
          valid = false;
          break;
        }
        path.add(currentId);
        final parent = node['parentId'];
        if (parent == null) break;
        currentId = parent.toString();
      }
      if (!valid || (byId[currentId]?['parentId'] != null)) continue;
      for (final id in path) {
        final values = totals.putIfAbsent(id, () => [0, 0, 0, 0]);
        values[0]++;
        if (complete.contains(lesson['id'])) {
          values[1]++;
        } else if (active.contains(lesson['id'])) {
          values[2]++;
        }
        values[3] += AcademyDuration.seconds(lesson);
      }
    }
    return Map.unmodifiable({
      for (final entry in totals.entries)
        entry.key: StudyCoverage(
            total: entry.value[0],
            completed: entry.value[1],
            active: entry.value[2],
            plannedMinutes: AcademyDuration.legacyMinutes(entry.value[3]),
            plannedSeconds: entry.value[3])
    });
  }

  /// Evidence of self-reported study only, never mastery or certification.
  static StudyCoverage coverage(String rootId, List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> progress) {
    if (!nodes.any((n) => n['id'] == rootId)) {
      throw StateError('معرّف مسار غير موجود');
    }
    return coverageIndex(nodes, progress)[rootId] ?? StudyCoverage.empty;
  }

  static Map<String, int> lessonCoverage(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress) {
    final ids = nodes
        .where((n) =>
            n['type'] == 'lesson' &&
            AcademyCurriculum.isVisible(n['id'].toString(), nodes))
        .map((n) => n['id'])
        .toSet();
    final validProgress = progress.where((p) => ids.contains(p['id'])).toList();
    return {
      'publishedLessons': ids.length,
      'completed': validProgress.where((p) => p['status'] == 2).length,
      'active': validProgress.where((p) => p['status'] == 1).length,
    };
  }
}

class StudyCoverage {
  const StudyCoverage(
      {required this.total,
      required this.completed,
      required this.active,
      required this.plannedMinutes,
      this.plannedSeconds = 0});
  static const empty =
      StudyCoverage(total: 0, completed: 0, active: 0, plannedMinutes: 0);
  final int total, completed, active, plannedMinutes, plannedSeconds;
  double get fraction => total == 0 ? 0 : completed / total;
}
