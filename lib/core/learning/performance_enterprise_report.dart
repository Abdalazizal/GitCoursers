import '../export/safe_csv.dart';

/// Reproducible, read-only performance evidence manifest and CSV export.
/// Missing and conflicting source relationships are disclosed, never inferred.
class PerformanceEnterpriseReport {
  static Map<String, dynamic> assemble({
    required DateTime start,
    required DateTime end,
    required Map<String, dynamic> integrity,
    required Map<String, dynamic> skills,
    required Map<String, dynamic> guidance,
    required List<Map<String, dynamic>> trend,
    required Map<String, dynamic> filters,
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid time window');
    final checked = integrity['checked'] as int? ?? 0;
    final linked = integrity['linked'] as int? ?? 0;
    final totalAnswers =
        trend.fold<int>(0, (sum, row) => sum + (row['answers'] as int? ?? 0));
    final correct =
        trend.fold<int>(0, (sum, row) => sum + (row['correct'] as int? ?? 0));
    final incorrect =
        trend.fold<int>(0, (sum, row) => sum + (row['incorrect'] as int? ?? 0));
    final issues = <String, int>{};
    for (final key in [
      'missingQuestion',
      'duplicateQuestion',
      'missingSkill',
      'ambiguousSkill',
      'skillMismatch',
      'questionVersionChanged',
      'invalidEvidence',
      'duplicateAttempts'
    ]) {
      final value = integrity[key] as int? ?? 0;
      if (value > 0) issues[key] = value;
    }
    return <String, dynamic>{
      'schemaVersion': 1,
      'start': start.toIso8601String(),
      'end': end.toIso8601String(),
      'filters': Map<String, dynamic>.from(filters),
      'questionEvidenceChecked': checked,
      'questionEvidenceLinked': linked,
      'linkageRate': checked == 0 ? null : 100 * linked / checked,
      'trendAnswers': totalAnswers,
      'trendCorrect': correct,
      'trendIncorrect': incorrect,
      'trendAccuracy': totalAnswers == 0 ? null : 100 * correct / totalAnswers,
      'skillCount': (skills['skills'] as List?)?.length ?? 0,
      'curriculumLinkedSkills': guidance['linked'] ?? 0,
      'curriculumUnlinkedSkills': guidance['unlinked'] ?? 0,
      'curriculumAmbiguousSkills': guidance['ambiguous'] ?? 0,
      'reviewSkills': guidance['review'] ?? 0,
      'issues': issues,
      'consistentTrendTotals': totalAnswers == correct + incorrect,
      'limitations':
          'Question-bank links reflect the current bank, not necessarily historical question versions. '
              'Accuracy is not proof of mastery. Trend counts can include evidence whose bank linkage is unresolved.',
      'trend': trend,
    };
  }

  static String csv(Map<String, dynamic> report) {
    String cell(Object? input) => SafeCsv.cell(input);
    final rows = <List<Object?>>[
      ['section', 'key', 'metric', 'value']
    ];
    for (final key in [
      'schemaVersion',
      'start',
      'end',
      'questionEvidenceChecked',
      'questionEvidenceLinked',
      'linkageRate',
      'trendAnswers',
      'trendCorrect',
      'trendIncorrect',
      'trendAccuracy',
      'skillCount',
      'curriculumLinkedSkills',
      'curriculumUnlinkedSkills',
      'curriculumAmbiguousSkills',
      'reviewSkills',
      'consistentTrendTotals',
      'limitations'
    ]) {
      rows.add(['summary', 'all', key, report[key]]);
    }
    for (final entry in (report['filters'] as Map).entries) {
      rows.add(['filter', 'selected', entry.key, entry.value]);
    }
    for (final entry in (report['issues'] as Map).entries) {
      rows.add(['integrity', 'all', entry.key, entry.value]);
    }
    for (final row in (report['trend'] as List)) {
      for (final key in ['answers', 'correct', 'incorrect', 'accuracy']) {
        rows.add(['trend', row['index'], key, row[key]]);
      }
    }
    return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
