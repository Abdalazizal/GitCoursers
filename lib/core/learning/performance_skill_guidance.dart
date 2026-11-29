import '../export/safe_csv.dart';

/// Auditable curriculum linkage and review priorities for question-level evidence.
/// Only exact, explicit skill IDs are joined to curriculum nodes.
class PerformanceSkillGuidance {
  static Map<String, dynamic> analyze({
    required Map<String, dynamic> evidence,
    required List<Map<String, dynamic>> nodes,
  }) {
    final byId = <String, Map<String, dynamic>>{};
    final duplicateIds = <String>{};
    for (final node in nodes) {
      final id = node['id']?.toString().trim() ?? '';
      if (id.isEmpty) continue;
      if (byId.containsKey(id)) {
        duplicateIds.add(id);
      } else {
        byId[id] = node;
      }
    }
    final rows = <Map<String, dynamic>>[];
    var linked = 0, unlinked = 0, ambiguous = 0;
    for (final raw in (evidence['skills'] as List? ?? const [])) {
      if (raw is! Map) continue;
      final s = Map<String, dynamic>.from(raw);
      final id = s['skillId']?.toString() ?? '';
      final node = byId[id];
      final duplicate = duplicateIds.contains(id);
      final valid = node != null && !duplicate && node['level'] == 8;
      if (duplicate) {
        ambiguous++;
      } else if (valid) {
        linked++;
      } else {
        unlinked++;
      }
      final prerequisites = valid && node['prerequisites'] is List
          ? (node['prerequisites'] as List)
              .map((v) => v.toString())
              .where((v) => v.isNotEmpty)
              .toList()
          : <String>[];
      final knownPrerequisites = prerequisites
          .where((id) => byId.containsKey(id) && !duplicateIds.contains(id))
          .toList();
      final incorrect = s['incorrect'] is int ? s['incorrect'] as int : 0;
      final enough = s['enoughEvidence'] == true;
      final accuracy =
          s['accuracy'] is num ? (s['accuracy'] as num).toDouble() : 0.0;
      final priority = enough && accuracy < 60
          ? 'review'
          : incorrect > 0
              ? 'observe'
              : 'none';
      rows.add({
        ...s,
        'linked': valid,
        'ambiguous': duplicate,
        'title': valid ? node['title']?.toString() ?? id : id,
        'prerequisites': knownPrerequisites,
        'unresolvedPrerequisites':
            prerequisites.length - knownPrerequisites.length,
        'priority': priority,
        'reason': !valid
            ? 'لا يوجد ربط موثوق بكفاءة في المنهج'
            : !enough
                ? 'عدد الإجابات غير كافٍ لتحديد مستوى موثوق'
                : accuracy < 60
                    ? 'الدقة أقل من 60% مع أربع إجابات على الأقل'
                    : incorrect > 0
                        ? 'توجد أخطاء تستحق المتابعة'
                        : 'لا توجد مشكلة مثبتة في هذه العينة',
      });
    }
    rows.sort((a, b) {
      const rank = {'review': 0, 'observe': 1, 'none': 2};
      final r = (rank[a['priority']] ?? 3).compareTo(rank[b['priority']] ?? 3);
      return r != 0
          ? r
          : (b['incorrect'] as int).compareTo(a['incorrect'] as int);
    });
    return {
      'skills': rows,
      'linked': linked,
      'unlinked': unlinked,
      'ambiguous': ambiguous,
      'review': rows
          .where((r) => r['priority'] == 'review' && r['linked'] == true)
          .length,
      'unresolvedPrerequisites': rows.fold<int>(
          0, (n, r) => n + (r['unresolvedPrerequisites'] as int)),
    };
  }

  static String csv(Map<String, dynamic> result) {
    String cell(Object? value) => SafeCsv.cell(value);
    final rows = <List<Object?>>[
      [
        'skill_id',
        'title',
        'linked',
        'answers',
        'incorrect',
        'accuracy',
        'priority',
        'reason',
        'prerequisites',
        'unresolved_prerequisites'
      ],
      for (final s in (result['skills'] as List))
        [
          s['skillId'],
          s['title'],
          s['linked'],
          s['answers'],
          s['incorrect'],
          s['accuracy'],
          s['priority'],
          s['reason'],
          (s['prerequisites'] as List).join('|'),
          s['unresolvedPrerequisites']
        ],
    ];
    return '\uFEFF${rows.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
