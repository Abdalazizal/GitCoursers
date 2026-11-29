import '../export/safe_csv.dart';
import 'study_plan.dart';

/// Read-only evidence for curriculum hierarchy, planned work and recorded transitions.
/// Historical transitions only exist for changes saved after transition capture was added.
class ProgressEnterpriseAnalytics {
  static Map<String, dynamic> analyze({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> plan,
    required DateTime start,
    required DateTime end,
    DateTime? now,
  }) {
    if (end.isBefore(start)) {
      throw const FormatException('Invalid analysis window');
    }
    final today = now ?? DateTime.now();
    final nodeById = <String, Map<String, dynamic>>{};
    var duplicateNodes = 0;
    for (final node in nodes) {
      final id = node['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      if (nodeById.containsKey(id)) duplicateNodes++;
      nodeById[id] = node;
    }
    final state = <String, Map<String, dynamic>>{};
    var duplicateProgress = 0;
    for (final row in progress) {
      final id = row['id']?.toString() ?? '';
      if (state.containsKey(id)) duplicateProgress++;
      if (id.isNotEmpty) state[id] = row;
    }
    final lessons = nodeById.values.where((n) => n['level'] == 5).toList();
    final hierarchy = <String, Map<String, dynamic>>{};
    var brokenAncestors = 0;
    for (final lesson in lessons) {
      final lessonId = lesson['id'].toString();
      final seen = <String>{lessonId};
      var parent = lesson['parentId']?.toString() ?? '';
      while (parent.isNotEmpty) {
        if (!seen.add(parent) || !nodeById.containsKey(parent)) {
          brokenAncestors++;
          break;
        }
        final ancestor = nodeById[parent]!;
        final level = ancestor['level'];
        if (level == 2 || level == 3 || level == 4) {
          final key = '$level:$parent';
          final group = hierarchy.putIfAbsent(
              key,
              () => <String, dynamic>{
                    'id': parent,
                    'name': ancestor['title']?.toString() ?? parent,
                    'level': level,
                    'total': 0,
                    'done': 0,
                    'active': 0,
                  });
          group['total'] = (group['total'] as int) + 1;
          if (state[lessonId]?['status'] == 2) {
            group['done'] = (group['done'] as int) + 1;
          }
          if (state[lessonId]?['status'] == 1) {
            group['active'] = (group['active'] as int) + 1;
          }
        }
        parent = ancestor['parentId']?.toString() ?? '';
      }
    }
    final groups = hierarchy.values.toList()
      ..sort((a, b) => (a['level'] as int).compareTo(b['level'] as int) != 0
          ? (a['level'] as int).compareTo(b['level'] as int)
          : (a['name'] as String).compareTo(b['name'] as String));
    for (final group in groups) {
      group['percent'] =
          (group['done'] as int) * 100 ~/ (group['total'] as int);
    }
    var planned = 0, plannedDone = 0, overdue = 0, dueIncomplete = 0;
    var duplicatePlanIds = 0, invalidPlanTargets = 0;
    var inconsistentPlanCompletion = 0;
    final seenPlanIds = <String>{};
    final actionable = <Map<String, dynamic>>[];
    var missingPlanNodes = 0, invalidPlanDates = 0;
    final dueItems = <Map<String, dynamic>>[];
    final todayDate = DateTime(today.year, today.month, today.day);
    for (final item in plan) {
      final date = StudyPlan.parseDateOnly(item['date']);
      final planId = item['id']?.toString() ?? '';
      if (planId.isNotEmpty && !seenPlanIds.add(planId)) duplicatePlanIds++;
      if (date == null) {
        invalidPlanDates++;
        continue;
      }
      final nodeId = item['nodeId']?.toString() ?? '';
      final target = nodeById[nodeId];
      if (target == null) missingPlanNodes++;
      if (target != null && target['level'] != 5 && target['level'] != 6) {
        invalidPlanTargets++;
      }
      if (target != null &&
          target['level'] == 5 &&
          item['done'] == true &&
          state[nodeId]?['status'] != 2) {
        inconsistentPlanCompletion++;
      }
      // Plan dates are calendar days, unlike timestamped transition events.
      final firstDay = DateTime(start.year, start.month, start.day);
      final lastDay = DateTime(end.year, end.month, end.day);
      if (date.isBefore(firstDay) || date.isAfter(lastDay)) continue;
      planned++;
      final done = item['done'] == true;
      if (done) plannedDone++;
      if (!done && !date.isAfter(todayDate)) {
        dueIncomplete++;
        if (date.isBefore(todayDate)) overdue++;
        dueItems.add({
          'title': item['title']?.toString() ?? 'مهمة',
          'date': item['date'],
          'nodeId': item['nodeId']
        });
        actionable.add({
          'nodeId': nodeId,
          'title': target?['title']?.toString() ??
              item['title']?.toString() ??
              nodeId,
          'date': item['date'],
          'reason': date.isBefore(todayDate) ? 'overdue' : 'dueToday',
          'evidence': planId
        });
      }
    }
    dueItems
        .sort((a, b) => (a['date'] as String).compareTo(b['date'] as String));
    var transitions = 0, invalidTransitions = 0, regressions = 0;
    var duplicateTransitions = 0;
    final transitionKeys = <String>{};
    final historical = <Map<String, dynamic>>[];
    for (final row in progress) {
      final raw = row['transitions'];
      if (raw is! List) continue;
      for (final event in raw) {
        if (event is! Map) {
          invalidTransitions++;
          continue;
        }
        final at = DateTime.tryParse(event['at']?.toString() ?? '');
        final from = event['from'];
        final to = event['to'];
        if (at == null ||
            from is! int ||
            to is! int ||
            from < 0 ||
            from > 2 ||
            to < 0 ||
            to > 2 ||
            from == to) {
          invalidTransitions++;
          continue;
        }
        final signature = '${row['id']}:${event['at']}:$from:$to';
        if (!transitionKeys.add(signature)) {
          duplicateTransitions++;
          continue;
        }
        if (at.isBefore(start) || at.isAfter(end)) continue;
        transitions++;
        if (to < from) regressions++;
        historical.add({
          'id': row['id'],
          'at': at.toIso8601String(),
          'from': from,
          'to': to
        });
      }
    }
    historical.sort((a, b) => (b['at'] as String).compareTo(a['at'] as String));
    final recommendations = <String>[];
    if (overdue > 0) {
      recommendations
          .add('راجع $overdue مهمة متأخرة وفق تواريخ الخطة المحفوظة.');
    }
    if (regressions > 0) {
      recommendations.add(
          'راجع $regressions انتقالًا لحالة أقل تقدمًا؛ لا يُفترض سبب التراجع.');
    }
    if (missingPlanNodes > 0 || brokenAncestors > 0) {
      recommendations
          .add('راجع روابط المنهج والخطة قبل الاعتماد على المقارنات.');
    }
    if (inconsistentPlanCompletion > 0) {
      recommendations.add(
          'تحقق من $inconsistentPlanCompletion مهمة مكتملة في الخطة بينما الدرس المرتبط غير مكتمل؛ قد يختلف تعريف إكمال المهمة عن إكمال الدرس.');
    }
    if (planned == 0) {
      recommendations.add('لا توجد مهام مؤرخة ضمن الفترة المختارة.');
    }
    return {
      'groups': groups,
      'planned': planned,
      'plannedDone': plannedDone,
      'plannedPercent': planned == 0 ? null : plannedDone * 100 ~/ planned,
      'overdue': overdue,
      'dueIncomplete': dueIncomplete,
      'dueItems': dueItems.take(20).toList(),
      'actionable': actionable.take(50).toList(),
      'transitions': transitions,
      'regressions': regressions,
      'history': historical.take(30).toList(),
      'quality': {
        'duplicateNodes': duplicateNodes,
        'duplicateProgress': duplicateProgress,
        'brokenAncestors': brokenAncestors,
        'missingPlanNodes': missingPlanNodes,
        'invalidPlanDates': invalidPlanDates,
        'invalidTransitions': invalidTransitions,
        'duplicateTransitions': duplicateTransitions,
        'duplicatePlanIds': duplicatePlanIds,
        'invalidPlanTargets': invalidPlanTargets,
        'inconsistentPlanCompletion': inconsistentPlanCompletion
      },
      'recommendations': recommendations,
    };
  }

  static String csv(
      {required Map<String, dynamic> result,
      required DateTime start,
      required DateTime end}) {
    String cell(Object? raw) => SafeCsv.cell(raw);
    final rows = <List<Object?>>[
      ['section', 'key', 'value', 'extra'],
      ['metadata', 'start', start.toIso8601String(), ''],
      ['metadata', 'end', end.toIso8601String(), ''],
      for (final key in [
        'planned',
        'plannedDone',
        'plannedPercent',
        'overdue',
        'dueIncomplete',
        'transitions',
        'regressions'
      ])
        ['summary', key, result[key], ''],
      for (final group in (result['groups'] as List))
        [
          'hierarchy',
          group['name'],
          group['percent'],
          '${group['done']}/${group['total']}'
        ],
      for (final item in (result['quality'] as Map).entries)
        ['quality', item.key, item.value, ''],
      for (final item in (result['actionable'] as List))
        [
          'action',
          item['nodeId'],
          item['reason'],
          '${item['date']} / ${item['evidence']}'
        ],
      for (final item in (result['history'] as List))
        [
          'transition',
          item['id'],
          item['at'],
          '${item['from']} -> ${item['to']}'
        ],
      for (final recommendation in (result['recommendations'] as List))
        ['guidance', 'review', recommendation, ''],
    ];
    return '\uFEFF${rows.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
