import 'home_activity_view.dart';
import '../learning/study_duration.dart';
import 'home_hub.dart';
import 'home_urgency.dart';

/// Live context for shortcut cards: real counts from saved data, and whether an
/// action can run from the current screen. Nothing here writes data.
class HomeShortcutContext {
  /// Count line for a shortcut, or null when it has no live count.
  static String? countLabel(String id,
      {required List<Map<String, dynamic>> plan,
      required List<Map<String, dynamic>> focus,
      required DateTime now}) {
    switch (id) {
      case 'planner':
        final open = HomeHub.tasksForDay(plan, now)
            .where((t) => t['done'] != true)
            .length;
        return 'مهام اليوم غير المنجزة: $open';
      case 'alerts':
        return 'مهام متأخرة: ${HomeUrgency.overdueCount(plan, now)}';
      case 'focus':
        return 'تركيز اليوم: ${StudyDuration.label(HomeActivityView.focusSecondsOn(focus, now))}';
      default:
        return null;
    }
  }

  /// Whether the shortcut can run here. Search needs the global search; opening a lesson needs saved lessons.
  static bool available(String id,
          {required bool hasSearch, required bool hasLessons}) =>
      switch (id) {
        'search' => hasSearch,
        'open_lesson' => hasLessons,
        _ => true,
      };

  /// Plain reason shown on a disabled shortcut; null when it is available.
  static String? unavailableReason(String id,
          {required bool hasSearch, required bool hasLessons}) =>
      available(id, hasSearch: hasSearch, hasLessons: hasLessons)
          ? null
          : switch (id) {
              'search' => 'البحث غير متاح من هذه الشاشة',
              _ => 'لا توجد دروس محفوظة بعد',
            };
}
