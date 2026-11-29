import 'dart:convert';
import '../storage/plan_storage.dart';
import '../learning/study_plan.dart';
import '../learning/study_planner.dart';
import '../learning/plan_session_sync.dart';
import 'home_event_log.dart';

class HomePlanResult {
  const HomePlanResult(this.sessions);
  final List<Map<String, dynamic>> sessions;
}

/// Single checked entry for Home-driven task edits, linked sessions and audit.
/// All changes are calculated before persistence. Stale screen snapshots are
/// rejected instead of overwriting newer edits made in another view.
class HomePlanCoordinator {
  static Future<HomePlanResult> commit({
    required PlanStorage store,
    required List<Map<String, dynamic>> before,
    required List<Map<String, dynamic>> after,
    required List<Map<String, dynamic>> sessions,
    DateTime? now,
    Map<String, String>? device,
  }) async {
    if (StudyPlan.validate(before).isNotEmpty ||
        StudyPlan.validate(after).isNotEmpty ||
        sessions.any((row) => !StudyPlanner.validSession(row))) {
      throw const FormatException(
          'الخطة أو التقويم تحتوي على بيانات غير صالحة');
    }
    final originalPlanRaw = store.read(StudyPlan.key);
    final originalCalendarRaw = store.read(StudyPlanner.sessionsKey);
    final originalAuditRaw = store.read(HomeEventLog.key);
    final current = store.readRecords(StudyPlan.key);
    final currentSessions = store.readRecords(StudyPlanner.sessionsKey);
    if (jsonEncode(current) != jsonEncode(before) ||
        jsonEncode(currentSessions) != jsonEncode(sessions)) {
      throw StateError(
          'تغيرت الخطة أو التقويم في شاشة أخرى. حدّث الصفحة أولاً.');
    }
    final linked = PlanSessionSync.reflectPlanChanges(before, after, sessions);
    if (linked.any((s) => !StudyPlanner.validSession(s))) {
      throw const FormatException('مواعيد مرتبطة غير صالحة');
    }
    final previousJournal = store.readRecords(HomeEventLog.key);
    final journal = HomeEventLog.forPlanChange(
        previous: before,
        updated: after,
        existing: previousJournal,
        now: now ?? DateTime.now(),
        device: device);
    await store.writeRecordsBatch({
      StudyPlan.key: after,
      StudyPlanner.sessionsKey: linked,
      if (jsonEncode(journal) != jsonEncode(previousJournal))
        HomeEventLog.key: journal,
    }, expectedRaw: {
      StudyPlan.key: originalPlanRaw,
      StudyPlanner.sessionsKey: originalCalendarRaw,
      HomeEventLog.key: originalAuditRaw,
    });
    return HomePlanResult(linked);
  }
}
