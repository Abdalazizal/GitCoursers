import 'academy_program.dart';
import 'academy_track.dart';

/// Unit (وحدة) rules: a stable order among siblings, a closing assessment
/// name, and a completion threshold. Reordering renumbers siblings only.
class AcademyUnits {
  static const maxAssessmentLength = 120;

  /// Orders items by their stored position; items without one come last, then by title.
  static int compareOrder(Map<String, dynamic> a, Map<String, dynamic> b) {
    final ap = a['sortOrder'] is int ? a['sortOrder'] as int : 1 << 30;
    final bp = b['sortOrder'] is int ? b['sortOrder'] as int : 1 << 30;
    if (ap != bp) return ap.compareTo(bp);
    return (a['title']?.toString() ?? '')
        .compareTo(b['title']?.toString() ?? '');
  }

  /// Curriculum order for a flat list: items with the same parent stay together
  /// (no parent first, then by parent id), and inside each group compareOrder applies.
  static int compareGrouped(Map<String, dynamic> a, Map<String, dynamic> b) {
    final ap = a['parentId']?.toString() ?? '';
    final bp = b['parentId']?.toString() ?? '';
    if (ap != bp) return ap.compareTo(bp);
    return compareOrder(a, b);
  }

  /// Moves one unit up (delta -1) or down (delta +1) among its siblings, renumbering them 0..n-1.
  static List<Map<String, dynamic>> shift(
      List<Map<String, dynamic>> nodes, String unitId, int delta) {
    final unit = nodes.where((n) => n['id'] == unitId).firstOrNull;
    if (unit == null || unit['type'] != 'unit') {
      throw const FormatException('هذا العنصر ليس وحدة');
    }
    final siblings = nodes
        .where((n) =>
            n['type'] == 'unit' &&
            n['archived'] != true &&
            n['parentId'] == unit['parentId'])
        .toList()
      ..sort(compareOrder);
    final index = siblings.indexWhere((n) => n['id'] == unitId);
    final target = index + delta;
    if (target < 0) {
      throw const FormatException('الوحدة في أعلى الترتيب بالفعل');
    }
    if (target >= siblings.length) {
      throw const FormatException('الوحدة في أسفل الترتيب بالفعل');
    }
    final order = [...siblings]
      ..removeAt(index)
      ..insert(target, unit);
    final positions = {
      for (var i = 0; i < order.length; i++) order[i]['id'].toString(): i
    };
    return [
      for (final n in nodes)
        if (positions.containsKey(n['id'].toString()))
          {...n, 'sortOrder': positions[n['id'].toString()]}
        else
          n
    ];
  }

  /// A unit must contain at least one lesson before publishing.
  static List<String> publishIssues(
      Map<String, dynamic> unit, List<Map<String, dynamic>> nodes) {
    if (unit['type'] != 'unit') return const [];
    final lessons =
        AcademyTrack.summary(unit['id'].toString(), nodes)['lessons'] ?? 0;
    return lessons == 0
        ? const ['أضف درساً واحداً على الأقل قبل نشر الوحدة']
        : const [];
  }

  static List<String> fieldIssues(Map<String, dynamic> node) {
    if (node['type'] != 'unit') return const [];
    final id = node['id'];
    final issues = <String>[];
    final order = node['sortOrder'];
    if (order != null && (order is! int || order < 0)) {
      issues.add('ترتيب الوحدة غير صالح: $id');
    }
    final assessment = node['finalAssessment'];
    if (assessment != null &&
        (assessment is! String || assessment.length > maxAssessmentLength)) {
      issues.add('اسم الاختبار الختامي غير صالح: $id');
    }
    final threshold = node['completionPercent'];
    if (threshold != null &&
        AcademyProgram.completionPercent(threshold) == null) {
      issues.add('نسبة إكمال الوحدة غير صالحة: $id');
    }
    return issues;
  }
}
