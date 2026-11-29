import 'dart:convert';

/// Presentation-only preferences. Never modifies or creates calendar events.
class CalendarViewPreferences {
  const CalendarViewPreferences({
    this.initialTab = 0,
    this.compactRows = false,
    this.newestFirst = false,
    this.showMiniMap = true,
    this.showCompleted = true,
    this.showReminderPanel = true,
    this.reminderHorizonDays = 7,
  });

  static const key = 'calendar_view_preferences_v403';
  final int initialTab;
  final bool compactRows;
  final bool newestFirst;
  final bool showMiniMap;
  final bool showCompleted;
  final bool showReminderPanel;

  /// Reminder preview window; no effect on native delivery schedules.
  final int reminderHorizonDays;

  CalendarViewPreferences copyWith(
          {int? initialTab,
          bool? compactRows,
          bool? newestFirst,
          bool? showMiniMap,
          bool? showCompleted,
          bool? showReminderPanel,
          int? reminderHorizonDays}) =>
      CalendarViewPreferences(
        initialTab: initialTab ?? this.initialTab,
        compactRows: compactRows ?? this.compactRows,
        newestFirst: newestFirst ?? this.newestFirst,
        showMiniMap: showMiniMap ?? this.showMiniMap,
        showCompleted: showCompleted ?? this.showCompleted,
        showReminderPanel: showReminderPanel ?? this.showReminderPanel,
        reminderHorizonDays: reminderHorizonDays ?? this.reminderHorizonDays,
      );

  Map<String, dynamic> toJson() => {
        'initialTab': initialTab,
        'compactRows': compactRows,
        'newestFirst': newestFirst,
        'showMiniMap': showMiniMap,
        'showCompleted': showCompleted,
        'showReminderPanel': showReminderPanel,
        'reminderHorizonDays': reminderHorizonDays,
      };

  String encode() => jsonEncode(toJson());

  static CalendarViewPreferences decode(String? value) {
    if (value == null || value.isEmpty) return const CalendarViewPreferences();
    try {
      final object = jsonDecode(value);
      if (object is! Map) return const CalendarViewPreferences();
      final index = object['initialTab'];
      return CalendarViewPreferences(
        initialTab: index is int && index >= 0 && index <= 9 ? index : 0,
        compactRows: object['compactRows'] == true,
        newestFirst: object['newestFirst'] == true,
        showMiniMap: object['showMiniMap'] != false,
        showCompleted: object['showCompleted'] != false,
        showReminderPanel: object['showReminderPanel'] != false,
        reminderHorizonDays:
            const {7, 14, 30}.contains(object['reminderHorizonDays'])
                ? object['reminderHorizonDays'] as int
                : 7,
      );
    } catch (_) {
      // A malformed preference must never block access to actual events.
      return const CalendarViewPreferences();
    }
  }

  /// Returns a new list; does not reorder the caller's original records.
  static List<Map<String, dynamic>> sortOccurrences(
      Iterable<Map<String, dynamic>> rows,
      {bool newestFirst = false,
      bool showCompleted = true}) {
    final ordered = rows
        .where((row) => showCompleted || row['status'] != 'done')
        .toList(growable: false);
    ordered.sort((a, b) {
      final first = (a['instanceStartUtc'] ?? a['startUtc'])?.toString() ?? '';
      final second = (b['instanceStartUtc'] ?? b['startUtc'])?.toString() ?? '';
      final compare = first.compareTo(second);
      if (compare != 0) return newestFirst ? -compare : compare;
      return (a['id']?.toString() ?? '').compareTo(b['id']?.toString() ?? '');
    });
    return ordered;
  }
}
