/// Deterministic offline suggestions; never executes actions without a tap.
class HomeShortcutAutomation {
  static const contexts = <String>['automatic', 'study', 'exams', 'urgent'];
  static const densities = <String>['comfortable', 'balanced', 'compact'];

  static String context(Object? raw) =>
      contexts.contains(raw) ? raw as String : 'automatic';
  static String density(Object? raw) =>
      densities.contains(raw) ? raw as String : 'balanced';

  static List<String> suggest(
      {required DateTime now,
      required String context,
      required List<Map<String, dynamic>> tasks,
      required Set<String> known,
      int limit = 6}) {
    final pending = tasks.where((t) => t['done'] != true).toList();
    final urgent = pending.any((t) {
      final parsed = DateTime.tryParse(t['date']?.toString() ?? '');
      if (parsed == null) return false;
      final due = DateTime(parsed.year, parsed.month, parsed.day);
      final today = DateTime(now.year, now.month, now.day);
      return !due.isAfter(today);
    });
    final mode = context == 'automatic'
        ? (urgent ? 'urgent' : (now.hour >= 18 ? 'study' : 'planning'))
        : context;
    final candidates = switch (mode) {
      'exams' => <String>[
          'assessments',
          'learning',
          'focus',
          'summary',
          'coach',
          'planner'
        ],
      'urgent' => <String>[
          'day',
          'add_task',
          'planner',
          'alerts',
          'focus',
          'goals'
        ],
      'study' => <String>[
          'resume',
          'open_lesson',
          'focus',
          'summary',
          'books',
          'learning'
        ],
      _ => <String>[
          'planner',
          'day',
          'goals',
          'learning',
          'alerts',
          'dashboard'
        ],
    };
    return candidates.where(known.contains).take(limit.clamp(1, 12)).toList();
  }
}
