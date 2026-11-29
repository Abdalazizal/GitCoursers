import 'progress_tracking.dart';
import 'recent_activity.dart';

/// Performance indicators computed only from stored records and their recorded timestamps.
/// Self-reported assessments are counted and averaged, never presented as verified mastery.
class PerformanceIndicators {
  static DateTime _day(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime? _at(Object? value) =>
      value is String ? DateTime.tryParse(value) : null;

  static bool _within(DateTime? at, DateTime start, DateTime end) {
    if (at == null) return false;
    final day = _day(at);
    return !day.isBefore(start) && !day.isAfter(end);
  }

  /// Validate a user-selected historical range before any analytics are computed.
  static String? validateWindow(DateTime start, DateTime end, DateTime now) {
    if (!end.isAfter(start)) return 'يجب أن تكون النهاية بعد البداية';
    if (end.isAfter(now)) return 'لا يمكن اختيار نهاية في المستقبل';
    if (start.isBefore(DateTime(2000))) {
      return 'تاريخ البداية خارج النطاق المدعوم';
    }
    return null;
  }

  /// Exact rolling time window, including hours and minutes. End is inclusive.
  static bool withinDuration(
      Object? timestamp, DateTime now, Duration duration) {
    final at = _at(timestamp)?.toLocal();
    if (at == null || duration <= Duration.zero) return false;
    final start = now.subtract(duration);
    return !at.isBefore(start) && !at.isAfter(now);
  }

  static Map<String, int> countsForDuration({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required DateTime now,
    required Duration duration,
  }) {
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration');
    }
    final priorEnd = now.subtract(duration);
    bool current(Object? v) => withinDuration(v, now, duration);
    bool previous(Object? v) =>
        withinDuration(v, priorEnd, duration) && _at(v)?.toLocal() != priorEnd;
    final firstCalendarDay = DateTime(now.subtract(duration).year,
        now.subtract(duration).month, now.subtract(duration).day);
    final lastCalendarDay = DateTime(now.year, now.month, now.day);
    final planned = plan.where((t) {
      final date = _at(t['date'])?.toLocal();
      if (date == null) return false;
      final day = DateTime(date.year, date.month, date.day);
      return !day.isBefore(firstCalendarDay) && !day.isAfter(lastCalendarDay);
    }).toList();
    int count(List<Map<String, dynamic>> rows,
            bool Function(Map<String, dynamic>) match, bool prior) =>
        rows
            .where((r) =>
                match(r) &&
                (prior
                    ? previous(r['completedAt'])
                    : current(r['completedAt'])))
            .length;
    return {
      'planned': planned.length,
      'achieved': planned.where((t) => t['done'] == true).length,
      'tasks': count(plan, (r) => r['done'] == true, false),
      'previousTasks': count(plan, (r) => r['done'] == true, true),
      'lessons': count(progress, (r) => r['status'] == 2, false),
      'previousLessons': count(progress, (r) => r['status'] == 2, true),
      'assessments': count(assessments, (_) => true, false),
      'previousAssessments': count(assessments, (_) => true, true),
      'objective':
          count(assessments, (r) => r['grading'] == 'objective_auto', false),
      'previousObjective':
          count(assessments, (r) => r['grading'] == 'objective_auto', true),
    };
  }

  static int? averageForDuration(
      {required List<Map<String, dynamic>> assessments,
      required DateTime now,
      required Duration duration,
      bool median = false}) {
    final values = <int>[
      for (final a in assessments)
        if (a['grading'] != 'objective_auto' &&
            withinDuration(a['completedAt'], now, duration) &&
            a['percent'] is int)
          a['percent'] as int
    ];
    if (values.isEmpty) return null;
    values.sort();
    if (median) {
      final mid = values.length ~/ 2;
      return values.length.isOdd
          ? values[mid]
          : ((values[mid - 1] + values[mid]) / 2).round();
    }
    return (values.reduce((a, b) => a + b) / values.length).round();
  }

  static List<Map<String, String>> sourcesForDuration(
      {required String kind,
      required List<Map<String, dynamic>> plan,
      required List<Map<String, dynamic>> progress,
      required List<Map<String, dynamic>> nodes,
      required List<Map<String, dynamic>> assessments,
      required DateTime now,
      required Duration duration}) {
    final titles = {
      for (final n in nodes) n['id']?.toString(): n['title']?.toString()
    };
    final rows = <Map<String, String>>[];
    void add(
        List<Map<String, dynamic>> records,
        bool Function(Map<String, dynamic>) accept,
        String Function(Map<String, dynamic>) title,
        String Function(Map<String, dynamic>) detail) {
      for (final r in records) {
        if (!accept(r) || !withinDuration(r['completedAt'], now, duration)) {
          continue;
        }
        rows.add({
          'title': title(r),
          'detail': detail(r),
          'at': r['completedAt'].toString()
        });
      }
    }

    if (kind == 'tasks') {
      add(plan, (r) => r['done'] == true,
          (r) => r['title']?.toString() ?? 'مهمة', (_) => 'مهمة منجزة');
    } else if (kind == 'lessons') {
      add(
          progress,
          (r) => r['status'] == 2,
          (r) => titles[r['id']?.toString()] ?? 'عنصر دراسي',
          (_) => 'مكتمل في سجل التقدم');
    } else {
      add(
          assessments,
          (r) => kind != 'objective' || r['grading'] == 'objective_auto',
          (r) =>
              r['grading'] == 'objective_auto' ? 'تقييم موضوعي' : 'تقييم ذاتي',
          (r) => r['percent'] is int ? '${r['percent']}%' : 'نسبة غير محفوظة');
    }
    rows.sort((a, b) => (b['at'] ?? '').compareTo(a['at'] ?? ''));
    return rows;
  }

  /// Counts for the current window of [days] days ending today, and the window of the same length before it.
  static Map<String, int> counts({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required DateTime now,
    required int days,
  }) {
    final today = _day(now);
    final currentStart = today.subtract(Duration(days: days - 1));
    final previousEnd = currentStart.subtract(const Duration(days: 1));
    final previousStart = previousEnd.subtract(Duration(days: days - 1));

    int tasks(DateTime start, DateTime end) => plan
        .where((t) =>
            t['done'] == true && _within(_at(t['completedAt']), start, end))
        .length;
    int lessons(DateTime start, DateTime end) => progress
        .where((p) =>
            p['status'] == 2 && _within(_at(p['completedAt']), start, end))
        .length;
    int recorded(DateTime start, DateTime end) => assessments
        .where((a) => _within(_at(a['completedAt']), start, end))
        .length;

    final planned = plan
        .where((t) => _within(DateTime.tryParse(t['date']?.toString() ?? ''),
            currentStart, today))
        .toList();
    return {
      'planned': planned.length,
      'achieved': planned.where((t) => t['done'] == true).length,
      'objective': assessments
          .where((a) =>
              a['grading'] == 'objective_auto' &&
              _within(_at(a['completedAt']), currentStart, today))
          .length,
      'previousObjective': assessments
          .where((a) =>
              a['grading'] == 'objective_auto' &&
              _within(_at(a['completedAt']), previousStart, previousEnd))
          .length,
      'tasks': tasks(currentStart, today),
      'previousTasks': tasks(previousStart, previousEnd),
      'lessons': lessons(currentStart, today),
      'previousLessons': lessons(previousStart, previousEnd),
      'assessments': recorded(currentStart, today),
      'previousAssessments': recorded(previousStart, previousEnd),
    };
  }

  /// Average self-reported percent of assessments recorded in the current window, or null when there are none.
  /// Mean of self-reported percentages in the window, or their median when [median] is true.
  /// Objective auto-graded attempts are excluded.
  static int? averagePercent({
    required List<Map<String, dynamic>> assessments,
    required DateTime now,
    required int days,
    bool median = false,
  }) {
    final today = _day(now);
    final start = today.subtract(Duration(days: days - 1));
    final values = <int>[
      for (final a in assessments)
        if (a['grading'] != 'objective_auto' &&
            _within(_at(a['completedAt']), start, today) &&
            a['percent'] is int)
          a['percent'] as int,
    ];
    if (values.isEmpty) return null;
    if (median) {
      final sorted = [...values]..sort();
      final mid = sorted.length ~/ 2;
      return sorted.length.isOdd
          ? sorted[mid]
          : ((sorted[mid - 1] + sorted[mid]) / 2).round();
    }
    return (values.reduce((a, b) => a + b) / values.length).round();
  }

  /// Completed tasks per day, oldest day first, for the current window.
  static List<int> dailyTasks(List<Map<String, dynamic>> plan,
      {required DateTime now, required int days}) {
    final today = _day(now);
    final start = today.subtract(Duration(days: days - 1));
    final result = List<int>.filled(days, 0);
    for (final t in plan) {
      final at = _at(t['completedAt']);
      if (t['done'] != true || !_within(at, start, today)) continue;
      result[_day(at!).difference(start).inDays]++;
    }
    return result;
  }

  /// Subjects offered for filtering: level-1 graph titles and every subject named in assessments.
  static List<String> subjects({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> assessments,
  }) {
    final names = <String>{};
    for (final n in nodes) {
      final title =
          n['level'] == 1 ? (n['title']?.toString().trim() ?? '') : '';
      if (title.isNotEmpty) names.add(title);
    }
    for (final a in assessments) {
      final raw = a['bySubject'];
      if (raw is Map) {
        names.addAll(raw.keys
            .map((k) => k.toString().trim())
            .where((k) => k.isNotEmpty));
      }
    }
    return names.toList()..sort();
  }

  /// Tasks by priority ('all' keeps every priority) and completion state ('all', 'open' or 'done').
  static List<Map<String, dynamic>> filterTasks(List<Map<String, dynamic>> plan,
          {required String priority, required String status}) =>
      plan.where((t) {
        if (priority != 'all' &&
            (t['priority']?.toString() ?? 'normal') != priority) {
          return false;
        }
        if (status == 'done') return t['done'] == true;
        if (status == 'open') return t['done'] != true;
        return true;
      }).toList();

  /// Records limited to one subject. Tasks carry no subject, so they are excluded when a subject is chosen.
  static Map<String, List<Map<String, dynamic>>> scoped({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required List<Map<String, dynamic>> nodes,
    required String subject,
    String track = 'all',
  }) {
    if (subject == 'all' && track == 'all') {
      return {'plan': plan, 'progress': progress, 'assessments': assessments};
    }
    // Tasks carry no subject or track, so they drop out when a subject or track is chosen.
    // Assessments count toward a track only through their trackId; untracked ones drop out.
    final titles = {
      for (final o in ProgressTracking.trackOptions(nodes)) o['id']: o['title']
    };
    final keptProgress = progress.where((p) {
      final id = p['id']?.toString() ?? '';
      final subjectOk =
          subject == 'all' || RecentActivity.subjectFor(id, nodes) == subject;
      final trackOk = track == 'all' ||
          RecentActivity.ancestorAtLevel(id, nodes, 2) == track;
      return subjectOk && trackOk;
    }).toList();
    return {
      'plan': <Map<String, dynamic>>[],
      'progress': keptProgress,
      'assessments': assessments.where((a) {
        final trackOk =
            track == 'all' || titles[a['trackId']?.toString() ?? ''] == track;
        final subjectOk = subject == 'all' ||
            (a['bySubject'] is Map &&
                (a['bySubject'] as Map).containsKey(subject));
        return trackOk && subjectOk;
      }).toList(),
    };
  }

  /// Tracks offered for filtering: titles of level-2 nodes ('مسار') in the learning graph.
  static List<String> tracks(List<Map<String, dynamic>> nodes) {
    final names = <String>{
      for (final n in nodes)
        if (n['level'] == 2 && (n['title']?.toString().trim() ?? '').isNotEmpty)
          n['title'].toString().trim(),
    };
    return names.toList()..sort();
  }

  /// The stored records behind one indicator, newest first. [kind] is 'tasks', 'lessons' or 'assessments'.
  /// Each row carries the title, a detail line and the recorded time used for the count.
  static List<Map<String, String>> sources({
    required String kind,
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> assessments,
    required DateTime now,
    required int days,
  }) {
    final today = _day(now);
    final start = today.subtract(Duration(days: days - 1));
    final rows = <({DateTime at, Map<String, String> row})>[];
    if (kind == 'tasks') {
      for (final t in plan) {
        final at = _at(t['completedAt']);
        if (t['done'] == true && _within(at, start, today)) {
          rows.add((
            at: at!,
            row: {
              'title': t['title']?.toString() ?? 'مهمة دراسية',
              'detail': 'مهمة منجزة'
            }
          ));
        }
      }
    } else if (kind == 'lessons') {
      final titles = {
        for (final n in nodes) n['id']?.toString(): n['title']?.toString()
      };
      for (final item in progress) {
        final at = _at(item['completedAt']);
        if (item['status'] == 2 && _within(at, start, today)) {
          final title = titles[item['id']?.toString()];
          rows.add((
            at: at!,
            row: {
              'title': (title == null || title.isEmpty) ? 'عنصر دراسي' : title,
              'detail': 'مكتمل في سجل التقدم'
            }
          ));
        }
      }
    } else if (kind == 'assessments' || kind == 'objective') {
      for (final a in assessments) {
        final at = _at(a['completedAt']);
        if ((kind == 'assessments' || a['grading'] == 'objective_auto') &&
            _within(at, start, today)) {
          final percent =
              a['percent'] is int ? '${a['percent']}%' : 'نسبة غير محفوظة';
          rows.add((
            at: at!,
            row: {
              'title': a['grading'] == 'objective_auto'
                  ? 'تقييم موضوعي'
                  : 'تقييم ذاتي',
              'detail': percent
            }
          ));
        }
      }
    }
    rows.sort((a, b) => b.at.compareTo(a.at));
    return [
      for (final r in rows) {...r.row, 'at': r.at.toIso8601String()}
    ];
  }

  /// Completed lessons per subject against all lessons (level 5) under that subject, by current status.
  static List<Map<String, dynamic>> subjectCompletion({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
  }) {
    final statusById = {
      for (final p in progress) p['id']?.toString() ?? '': p['status']
    };
    final totals = <String, List<int>>{};
    for (final n in nodes) {
      if (n['level'] != 5) continue;
      final id = n['id']?.toString() ?? '';
      final subject = RecentActivity.subjectFor(id, nodes);
      if (subject == null) continue;
      final counts = totals.putIfAbsent(subject, () => [0, 0]);
      counts[1]++;
      if (statusById[id] == 2) counts[0]++;
    }
    final rows = <Map<String, dynamic>>[
      for (final e in totals.entries)
        {
          'subject': e.key,
          'done': e.value[0],
          'total': e.value[1],
          'percent': (100 * e.value[0] / e.value[1]).round()
        },
    ];
    rows.sort(
        (a, b) => (a['subject'] as String).compareTo(b['subject'] as String));
    return rows;
  }

  /// Plain-text export of the indicators shown on screen. It states its source and does not claim mastery.
  static String reportText({
    required int days,
    required String subjectLabel,
    required Map<String, int> counts,
    required int? average,
    required List<Map<String, dynamic>> completion,
  }) {
    final lines = [
      'تقرير مؤشرات الأداء (من السجلات المحلية)',
      'الفترة: آخر $days يوماً، والمادة: $subjectLabel',
      'إنجازات المهام: ${counts['tasks']} (${compare(counts['tasks']!, counts['previousTasks']!)})',
      'الدروس المكتملة: ${counts['lessons']} (${compare(counts['lessons']!, counts['previousLessons']!)})',
      'التقييمات المسجلة: ${counts['assessments']} (${compare(counts['assessments']!, counts['previousAssessments']!)})',
      average == null
          ? 'متوسط التقييمات الذاتية: لا يوجد'
          : 'متوسط التقييمات الذاتية: $average%',
      'المخطط مقابل المنجز: ${counts['achieved'] ?? 0} من ${counts['planned'] ?? 0}',
      'التقييمات الموضوعية (تصحيح تلقائي): ${counts['objective'] ?? 0}',
      for (final row in completion)
        'إنجاز ${row['subject']}: ${row['done']} من ${row['total']} (${row['percent']}%) حتى الآن',
      'التقييم ذاتي، ولا يُعد إتقاناً مؤكداً.',
    ];
    return lines.join('\n');
  }

  static String compare(int current, int previous) {
    if (current == previous) return 'مساوٍ للفترة السابقة ($previous)';
    return current > previous
        ? 'أعلى من الفترة السابقة بـ ${current - previous} (السابقة: $previous)'
        : 'أقل من الفترة السابقة بـ ${previous - current} (السابقة: $previous)';
  }
}
