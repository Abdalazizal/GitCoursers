/// Skill rules (item 09): mastery levels, application steps and the lessons
/// that teach a skill. Also the prerequisite and unlock view (item 10).
/// Pure functions; the caller commits results through the checked path.
class AcademySkills {
  static const maxSteps = 10;
  static const maxStepLength = 160;
  static const maxLevels = 5;
  static const maxLevelTitle = 60;

  /// Keeps non-empty trimmed steps, up to the limit.
  static List<String> cleanSteps(Object? raw) {
    if (raw is! List) return const [];
    final out = <String>[];
    for (final value in raw) {
      if (value is! String) continue;
      final text = value.trim();
      if (text.isEmpty || text.length > maxStepLength) continue;
      out.add(text);
      if (out.length == maxSteps) break;
    }
    return out;
  }

  /// Valid levels sorted by threshold. Invalid entries are dropped here and
  /// reported by fieldIssues, which compares lengths before cleaning.
  static List<Map<String, dynamic>> cleanLevels(Object? raw) {
    if (raw is! List) return const [];
    final out = <Map<String, dynamic>>[];
    for (final value in raw) {
      if (value is! Map) continue;
      final title = value['title'];
      final threshold = value['threshold'];
      if (title is! String || threshold is! int) continue;
      final text = title.trim();
      if (text.isEmpty ||
          text.length > maxLevelTitle ||
          threshold < 1 ||
          threshold > 100) {
        continue;
      }
      out.add({'title': text, 'threshold': threshold});
      if (out.length == maxLevels) break;
    }
    out.sort(
        (a, b) => (a['threshold'] as int).compareTo(b['threshold'] as int));
    return out;
  }

  /// Parses "العنوان | النسبة" lines. A line without a valid percentage keeps a
  /// null threshold, so fieldIssues reports it instead of dropping it silently.
  static List<Map<String, dynamic>> parseLevelLines(String text) {
    final rows = <Map<String, dynamic>>[];
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      rows.add({
        'title': parts.first.trim(),
        'threshold': parts.length > 1 ? int.tryParse(parts[1].trim()) : null,
      });
    }
    return rows;
  }

  /// Orders level rows by threshold before saving, so the stored order is always ascending.
  /// Rows without a valid threshold keep their place after the valid ones, so fieldIssues still reports them.
  static List<Map<String, dynamic>> sortLevelRows(
      List<Map<String, dynamic>> rows) {
    final valid = [
      for (final r in rows)
        if (r['threshold'] is int) r
    ]..sort((a, b) => (a['threshold'] as int).compareTo(b['threshold'] as int));
    final invalid = [
      for (final r in rows)
        if (r['threshold'] is! int) r
    ];
    return [...valid, ...invalid];
  }

  static String levelLines(Object? raw) => [
        for (final l in cleanLevels(raw)) '${l['title']} | ${l['threshold']}',
      ].join('\n');

  static List<String> fieldIssues(Map<String, dynamic> node) {
    if (node['type'] != 'skill') return const [];
    final id = node['id'];
    final issues = <String>[];
    final steps = node['applicationSteps'];
    if (steps != null &&
        (steps is! List || cleanSteps(steps).length != steps.length)) {
      issues.add(
          'أدلة التطبيق غير صالحة (حتى $maxSteps خطوات، وكل خطوة حتى $maxStepLength حرفاً): $id');
    }
    final levels = node['masteryLevels'];
    if (levels != null) {
      if (levels is! List || cleanLevels(levels).length != levels.length) {
        issues.add(
            'مستويات الإتقان غير صالحة (حتى $maxLevels، عنوان ونسبة من 1 إلى 100): $id');
      } else {
        final thresholds = [
          for (final l in levels) (l as Map)['threshold'] as int
        ];
        for (var i = 1; i < thresholds.length; i++) {
          if (thresholds[i] <= thresholds[i - 1]) {
            issues.add('نسب مستويات الإتقان يجب أن تزيد باستمرار: $id');
            break;
          }
        }
      }
    }
    final assessment = node['linkedAssessmentId'];
    if (assessment != null &&
        (assessment is! String || assessment.trim().length > 80)) {
      issues.add('معرّف التقييم المرتبط غير صالح: $id');
    }
    final projects = node['linkedProjects'];
    if (projects != null &&
        (projects is! List ||
            cleanProjects(projects).length != projects.length)) {
      issues.add(
          'المشاريع المرتبطة غير صالحة (حتى $maxProjects، معرّف فريد وعنوان لكل مشروع): $id');
    }
    return issues;
  }

  /// A skill needs mastery levels, and the last one must reach 100%.
  static List<String> publishIssues(Map<String, dynamic> node) {
    if (node['type'] != 'skill') return const [];
    final levels = cleanLevels(node['masteryLevels']);
    if (levels.isEmpty) {
      return const ['أضف مستوى إتقان واحداً على الأقل قبل نشر المهارة'];
    }
    if (levels.last['threshold'] != 100) {
      return const ['يجب أن ينتهي آخر مستوى إتقان عند 100%'];
    }
    return const [];
  }

  /// Linked project ids missing from the saved projects. Entries that fail
  /// cleanProjects are not reported here; fieldIssues already reports them.
  static List<String> unknownProjects(Object? raw, Set<String> knownIds) => [
        for (final p in cleanProjects(raw))
          if (!knownIds.contains(p['id'])) p['id']!,
      ];

  static const maxProjects = 10;
  static const maxProjectId = 80;
  static const maxProjectTitle = 120;

  /// Keeps valid project references {id, title}: unique ids, bounded lengths, up to ten.
  static List<Map<String, String>> cleanProjects(Object? raw) {
    if (raw is! List) return const [];
    final out = <Map<String, String>>[];
    final seen = <String>{};
    for (final value in raw) {
      if (value is! Map) continue;
      final id = value['id'];
      final title = value['title'];
      if (id is! String || title is! String) continue;
      final i = id.trim();
      final t = title.trim();
      if (i.isEmpty ||
          t.isEmpty ||
          i.length > maxProjectId ||
          t.length > maxProjectTitle) {
        continue;
      }
      if (!seen.add(i)) continue;
      out.add({'id': i, 'title': t});
      if (out.length == maxProjects) break;
    }
    return out;
  }

  /// Parses "المعرّف | عنوان المشروع" lines. Invalid lines are kept so validation reports them.
  static List<Map<String, dynamic>> parseProjectLines(String text) {
    final rows = <Map<String, dynamic>>[];
    for (final line in text.split('\n')) {
      if (line.trim().isEmpty) continue;
      final parts = line.split('|');
      rows.add({
        'id': parts.first.trim(),
        'title': parts.length > 1 ? parts.sublist(1).join('|').trim() : '',
      });
    }
    return rows;
  }

  static String projectLines(Object? raw) => [
        for (final p in cleanProjects(raw)) '${p['id']} | ${p['title']}',
      ].join('\n');

  /// Live lessons whose linkedSkillId is this skill, as {id, title}.
  static List<Map<String, String>> linkedLessons(
          String skillId, List<Map<String, dynamic>> nodes) =>
      [
        for (final n in nodes)
          if (n['type'] == 'lesson' &&
              n['archived'] != true &&
              n['linkedSkillId'] == skillId)
            {'id': n['id'].toString(), 'title': n['title']?.toString() ?? ''},
      ];

  /// Prerequisites (requires) and what this node unlocks, from the links.
  /// In a link, beforeId is the prerequisite and afterId depends on it.
  static ({List<String> requires, List<String> unlocks}) dependencies(String id,
      List<Map<String, dynamic>> links, List<Map<String, dynamic>> nodes) {
    final titles = {
      for (final n in nodes)
        n['id'].toString(): n['title']?.toString() ?? n['id'].toString()
    };
    String titleOf(Object? key) => titles[key.toString()] ?? key.toString();
    return (
      requires: [
        for (final l in links)
          if (l['afterId'] == id) titleOf(l['beforeId'])
      ],
      unlocks: [
        for (final l in links)
          if (l['beforeId'] == id) titleOf(l['afterId'])
      ],
    );
  }
}
