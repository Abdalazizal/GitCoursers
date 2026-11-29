import 'dart:convert';

import 'academy_curriculum.dart';
import 'lesson_summary_bridge.dart';

/// A read-only preview of restoring a local curriculum revision. This guard
/// protects existing learner evidence against silent orphaning; it does not
/// grant institutional permission to edit a curriculum.
class CurriculumRestorePreview {
  const CurriculumRestorePreview({
    required this.addedIds,
    required this.removedIds,
    required this.changedIds,
    required this.addedLinkIds,
    required this.removedLinkIds,
    required this.changedLinkIds,
    required this.blockers,
    required this.warnings,
  });

  final List<String> addedIds;
  final List<String> removedIds;
  final List<String> changedIds;
  final List<String> addedLinkIds;
  final List<String> removedLinkIds;
  final List<String> changedLinkIds;
  final List<String> blockers;
  final List<String> warnings;

  bool get canRestore => blockers.isEmpty;
  bool get hasChanges =>
      addedIds.isNotEmpty ||
      removedIds.isNotEmpty ||
      changedIds.isNotEmpty ||
      addedLinkIds.isNotEmpty ||
      removedLinkIds.isNotEmpty ||
      changedLinkIds.isNotEmpty;
}

class CurriculumRestoreGuard {
  const CurriculumRestoreGuard._();

  /// Compare a candidate revision against the current published and draft
  /// curriculum, including all relevant locally stored learner references.
  /// No data is mutated here. All lists should be freshly read and validated
  /// by the caller before the confirmation/guarded storage transaction.
  static CurriculumRestorePreview preview({
    required List<Map<String, dynamic>> currentNodes,
    required List<Map<String, dynamic>> currentLinks,
    required AcademyImport target,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> reading,
    required List<Map<String, dynamic>> attachments,
    required List<Map<String, dynamic>> summaries,
    required List<Map<String, dynamic>> questions,
    List<Map<String, dynamic>> attempts = const [],
  }) {
    final currentIssues =
        AcademyCurriculum.validateAll(currentNodes, currentLinks);
    final targetIssues =
        AcademyCurriculum.validateAll(target.nodes, target.links);
    if (currentIssues.isNotEmpty) throw FormatException(currentIssues.first);
    if (targetIssues.isNotEmpty) throw FormatException(targetIssues.first);

    final before = {for (final row in currentNodes) row['id'] as String: row};
    final after = {for (final row in target.nodes) row['id'] as String: row};
    final beforeLinks = {
      for (final row in currentLinks) row['id'] as String: row
    };
    final afterLinks = {
      for (final row in target.links) row['id'] as String: row
    };

    List<String> removed(Map<String, dynamic> a, Map<String, dynamic> b) =>
        (a.keys.toSet().difference(b.keys.toSet()).toList()..sort());
    List<String> changed(Map<String, dynamic> a, Map<String, dynamic> b) =>
        (a.keys
            .toSet()
            .intersection(b.keys.toSet())
            .where((id) => _canonical(a[id]) != _canonical(b[id]))
            .toList()
          ..sort());

    final removedIds = removed(before, after);
    final addedIds = removed(after, before);
    final changedIds = changed(before, after);
    final blockers = <String>[];
    final warnings = <String>[];

    final refs = <String, Set<String>>{};
    void reference(String id, String reason) {
      if (id.isNotEmpty) refs.putIfAbsent(id, () => <String>{}).add(reason);
    }

    for (final row in progress) {
      if (row['id'] is String) reference(row['id'] as String, 'تقدم الدراسة');
    }
    for (final row in reading) {
      if (row['id'] is String) {
        reference(row['id'] as String, 'القراءة والملاحظات');
      }
    }
    for (final row in attachments) {
      if (row['lessonId'] is String) {
        reference(row['lessonId'] as String, 'مرفقات الدروس');
      }
    }
    for (final row in summaries) {
      final source = row['sourceRef'];
      if (source is String) {
        final link = LessonSummaryReference.tryParse(source);
        if (link != null) reference(link.lessonId, 'ملخصات مرتبطة بمصدر');
      }
    }
    for (final attempt in attempts) {
      final evidence = attempt['questionEvidence'];
      if (evidence is List) {
        for (final item in evidence) {
          if (item is Map && item['skillId'] is String) {
            reference(item['skillId'] as String, 'محاولات الاختبارات المحفوظة');
          }
        }
      }
    }
    for (final row in questions) {
      final skill = row['skillId'];
      if (skill is String && skill.isNotEmpty) {
        reference(skill, 'أسئلة مرتبطة بمهارة');
      }
    }

    String label(String id) => before[id]?['title']?.toString() ?? id;
    for (final id in removedIds) {
      final reasons = refs[id];
      if (reasons != null && reasons.isNotEmpty) {
        blockers
            .add('لا يمكن إسقاط «${label(id)}»: مرتبط بـ${reasons.join('، ')}');
      }
    }

    for (final id in changedIds) {
      final current = before[id]!;
      final candidate = after[id]!;
      if (current['type'] != candidate['type']) {
        blockers
            .add('لا يمكن تغيير نوع معرّف ثابت عند الاستعادة: ${label(id)}');
        continue;
      }
      final reasons = refs[id];
      if (reasons == null || reasons.isEmpty) continue;
      // An ancestor may be withdrawn even if the lesson row itself is unchanged.
      final wasVisible = AcademyCurriculum.isVisible(id, currentNodes);
      final willBeVisible = AcademyCurriculum.isVisible(id, target.nodes);
      if (wasVisible && !willBeVisible) {
        blockers
            .add('ستتوقف إتاحة «${label(id)}» المرتبط بـ${reasons.join('، ')}');
      } else if (current['updatedAt'] != candidate['updatedAt'] &&
          (current['type'] == 'lesson' || current['type'] == 'skill')) {
        warnings
            .add('نسخة «${label(id)}» ستتغير؛ الملاحظات أو الاختبارات القديمة '
                'تظل مرتبطة بنسختها الأصلية.');
      }
    }
    // Visibility may change because an ancestor is removed/withdrawn, not
    // because the referenced child itself is in changedIds.
    for (final id in refs.keys) {
      if (removedIds.contains(id) ||
          changedIds.contains(id) ||
          !before.containsKey(id) ||
          !after.containsKey(id)) {
        continue;
      }
      if (AcademyCurriculum.isVisible(id, currentNodes) &&
          !AcademyCurriculum.isVisible(id, target.nodes)) {
        blockers.add('استعادة الفرع ستخفي «${label(id)}» المرتبط ببيانات طالب');
      }
    }

    return CurriculumRestorePreview(
      addedIds: List.unmodifiable(addedIds),
      removedIds: List.unmodifiable(removedIds),
      changedIds: List.unmodifiable(changedIds),
      addedLinkIds: List.unmodifiable(removed(afterLinks, beforeLinks)),
      removedLinkIds: List.unmodifiable(removed(beforeLinks, afterLinks)),
      changedLinkIds: List.unmodifiable(changed(beforeLinks, afterLinks)),
      blockers: List.unmodifiable(blockers.toSet().toList()),
      warnings: List.unmodifiable(warnings.toSet().toList()),
    );
  }

  /// Compare maps semantically, regardless of JSON property insertion order.
  static String _canonical(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((k) => k.toString()).toList()..sort();
      return '{${keys.map((key) => '${jsonEncode(key)}:${_canonical(value[key])}').join(',')}}';
    }
    if (value is List) return '[${value.map(_canonical).join(',')}]';
    return jsonEncode(value);
  }
}
