import '../export/safe_csv.dart';
import 'day_plan_schedule.dart';
import 'study_duration.dart';
import 'day_plan_focus_reconciliation.dart';

/// Evidence-oriented, read-only daily report. No fabricated completion times.
class DayPlanEnterpriseReport {
  static String _safe(Object? value) => SafeCsv.cell(value);

  /// Unified day report with explicit focus evidence and data-quality counters.
  static String csvWithFocus(List<Map<String, dynamic>> plan,
      List<Map<String, dynamic>> focus, DateTime day) {
    final summary = DayPlanFocusReconciliation.analyze(plan, focus, day: day);
    final buffer = StringBuffer(csv(plan, day));
    buffer.writeln();
    buffer.writeln('"مؤشر التركيز","القيمة"');
    for (final key in [
      'plannedSeconds',
      'actualSeconds',
      'differenceSeconds',
      'withoutEvidence',
      'duplicateTaskIds',
      'duplicateSessions',
      'invalidSessions',
      'unlinkedSessions',
      'outOfDaySessions',
      'uncertainMidnightSessions',
      'futureSessions',
      'invalidPlanRows',
    ]) {
      buffer.writeln('${_safe(key)},${_safe(summary[key])}');
    }
    buffer.writeln();
    buffer.writeln(
        '"معرف المهمة","العنوان","المخطط بالثواني","المسجل بالثواني","الفرق","دليل جلسة","معرف ملتبس"');
    for (final task in (summary['tasks'] as List<Map<String, dynamic>>)) {
      buffer.writeln([
        task['id'],
        task['title'],
        task['plannedSeconds'],
        task['actualSeconds'],
        task['differenceSeconds'],
        task['hasFocusEvidence'],
        task['ambiguousId'],
      ].map(_safe).join(','));
    }
    return buffer.toString();
  }

  static String csv(List<Map<String, dynamic>> plan, DateTime day) {
    final agenda = DayPlanSchedule.agenda(plan, day);
    final metrics = DayPlanSchedule.dayMetrics(plan, day);
    final date = '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final dayRows = plan.where((r) => r['date'] == date).toList();
    final issues = DayPlanSchedule.conflictDetails(plan);
    final buffer = StringBuffer('\uFEFF');
    buffer.writeln('"القسم","القيمة"');
    for (final entry in metrics.entries) {
      buffer.writeln('${_safe(entry.key)},${_safe(entry.value)}');
    }
    buffer.writeln();
    buffer.writeln(
        '"المعرف","المهمة","التاريخ","وقت البداية","المدة بالثواني","منجزة"');
    for (final row in dayRows) {
      final start = DayPlanSchedule.start(row);
      buffer.writeln([
        row['id'],
        row['title'],
        row['date'],
        start?.toIso8601String() ?? '',
        StudyDuration.seconds(row),
        row['done'] == true ? 'نعم' : 'لا',
      ].map(_safe).join(','));
    }
    buffer.writeln();
    buffer.writeln('"تعارض أول","تعارض ثان","التداخل بالثواني"');
    final ids = agenda.map((r) => r['id']?.toString()).toSet();
    for (final issue in issues.where(
        (r) => ids.contains(r['firstId']) || ids.contains(r['secondId']))) {
      buffer.writeln([
        issue['firstId'],
        issue['secondId'],
        issue['overlapSeconds']
      ].map(_safe).join(','));
    }
    return buffer.toString();
  }
}
