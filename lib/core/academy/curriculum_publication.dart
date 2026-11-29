import 'academy_curriculum.dart';
import 'academy_track.dart';
import 'academy_program.dart';
import 'academy_course.dart';
import 'academy_units.dart';
import 'academy_weeks.dart';
import 'academy_domains.dart';
import 'academy_lessons.dart';
import 'academy_skills.dart';

/// Local preflight only: it validates content and relationships before a
/// curriculum author publishes a revision on this device. It is not an
/// institution approval, license verification, or server-side authorization.
class CurriculumPublication {
  const CurriculumPublication._();

  /// A published lesson or skill cannot gain/lose prerequisite links without
  /// going through review again; otherwise learning access changes invisibly.
  static List<String> linkEditIssues({
    required String dependentId,
    required List<Map<String, dynamic>> nodes,
  }) {
    final dependent = nodes.where((e) => e['id'] == dependentId).firstOrNull;
    if (dependent == null) return const ['العنصر المعتمد غير موجود'];
    if (dependent['status'] == 'published' && dependent['archived'] != true) {
      return const [
        'اسحب نشر الدرس أو المهارة المعتمدة قبل تعديل متطلباتها السابقة'
      ];
    }
    return const [];
  }

  /// Archiving a published prerequisite would silently invalidate a live
  /// course/lesson/skill. Require explicit withdrawal of its active dependents
  /// first. This is a local integrity guard, not institutional authorization.
  static List<String> archiveIssues({
    required String nodeId,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) {
    final byId = {for (final row in nodes) row['id']?.toString(): row};
    final target = byId[nodeId];
    if (target == null) return const ['العنصر غير موجود في المنهج الحالي'];
    if (target['archived'] == true) return const [];
    final issues = <String>[];
    for (final link in links) {
      if (link['beforeId'] != nodeId) continue;
      final dependent = byId[link['afterId']?.toString()];
      if (dependent != null &&
          dependent['archived'] != true &&
          dependent['status'] == 'published') {
        issues.add('لا يمكن أرشفة المتطلب قبل سحب نشر العنصر المعتمد عليه: '
            '${dependent['title'] ?? dependent['id']}');
      }
    }
    // Parent/descendant invariants are checked separately by validateAll on
    // the proposed state. These messages focus on prerequisite dependencies.
    return List.unmodifiable(issues);
  }

  static List<String> issues({
    required Map<String, dynamic> node,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) {
    final result = <String>[];
    final id = node['id']?.toString() ?? '';
    final current = nodes.where((n) => n['id'] == id).firstOrNull;
    if (current == null) return const ['العنصر غير موجود في المنهج الحالي'];
    // Always inspect the current stored row rather than trusting a stale or
    // caller-constructed copy that could have different approval metadata.
    node = current;
    if (node['archived'] == true) result.add('لا يمكن نشر عنصر مؤرشف');
    if (current['status'] != 'approved') {
      result.add('يجب أن تمر المسودة بحالة المراجعة ثم الاعتماد المحلي أولاً');
    }
    if ((node['title']?.toString().trim() ?? '').isEmpty) {
      result.add('العنوان مطلوب');
    }
    final byId = {for (final row in nodes) row['id'].toString(): row};
    final parentId = node['parentId'];
    if (parentId != null) {
      final parent = byId[parentId.toString()];
      if (parent == null ||
          parent['status'] != 'published' ||
          parent['archived'] == true) {
        result.add(
            'انشر المستوى الأب أولاً؛ لا يُسمح بعنصر منشور داخل فرع غير منشور');
      }
    }
    final type = node['type']?.toString();
    if (const {'track', 'program', 'course', 'lesson', 'skill'}
            .contains(type) &&
        (node['outcome']?.toString().trim() ?? '').isEmpty) {
      result.add('حدد مخرجات التعلم أو معيار الإتقان قبل النشر');
    }
    if (type == 'track') result.addAll(AcademyTrack.publishIssues(node, nodes));
    if (type == 'program') {
      result.addAll(AcademyProgram.publishIssues(node, nodes));
    }
    if (type == 'course') {
      result.addAll(AcademyCourse.publishIssues(node, nodes));
    }
    if (type == 'unit') result.addAll(AcademyUnits.publishIssues(node, nodes));
    if (type == 'week') result.addAll(AcademyWeeks.publishIssues(node, nodes));
    result.addAll(AcademyDomains.publishIssues(node));
    result.addAll(AcademyLessons.publishIssues(node));
    result.addAll(AcademySkills.publishIssues(node));
    if (type == 'lesson') {
      if ((node['body']?.toString().trim() ?? '').isEmpty) {
        result.add('أضف محتوى حقيقياً للدرس قبل النشر');
      }
      if ((node['sourceRef']?.toString().trim() ?? '').isEmpty) {
        result.add('حدد مرجع المحتوى أو الترخيص قبل النشر');
      }
    }
    if (type == 'skill' &&
        (node['sourceRef']?.toString().trim() ?? '').isEmpty) {
      result.add('حدد مرجع معيار المهارة قبل النشر');
    }
    for (final link in links.where((link) => link['afterId'] == id)) {
      final prerequisite = byId[link['beforeId']?.toString()];
      if (prerequisite == null ||
          prerequisite['archived'] == true ||
          prerequisite['status'] != 'published') {
        result.add('المتطلب السابق ${link['beforeId']} غير منشور أو مؤرشف');
      }
    }
    if (result.isNotEmpty) return List.unmodifiable(result);
    final changed = <Map<String, dynamic>>[
      for (final row in nodes)
        if (row['id'] == id) {...row, 'status': 'published'} else row,
    ];
    return List.unmodifiable(AcademyCurriculum.validateAll(changed, links));
  }
}
