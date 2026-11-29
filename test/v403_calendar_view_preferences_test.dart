import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/calendar/calendar_view_preferences.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_view_controls.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_insight_strip.dart';

void main() {
  test(
      'Calendar view preferences survive round trip and invalid legacy entries',
      () {
    final value = const CalendarViewPreferences().copyWith(
        compactRows: true,
        newestFirst: true,
        showMiniMap: false,
        showCompleted: false,
        showReminderPanel: false,
        initialTab: 2);
    final restored = CalendarViewPreferences.decode(value.encode());
    expect(restored.toJson(), value.toJson());
    expect(CalendarViewPreferences.decode('broken').toJson(),
        const CalendarViewPreferences().toJson());
    expect(CalendarViewPreferences.decode('{"initialTab":99}').initialTab, 0);
    expect(CalendarViewPreferences.decode('{"initialTab":9}').initialTab, 9);
    // Old installations that have never saved the new option keep reminders.
    expect(
        CalendarViewPreferences.decode('{"showMiniMap":false}')
            .showReminderPanel,
        isTrue);
  });

  test('Occurrence ordering does not mutate source or invent achievements', () {
    final source = [
      {'id': 'b', 'startUtc': '2026-11-20T10:00:00Z', 'status': 'scheduled'},
      {'id': 'a', 'startUtc': '2026-11-18T10:00:00Z', 'status': 'done'},
      {'id': 'c', 'startUtc': '2026-11-19T10:00:00Z', 'status': 'scheduled'},
    ];
    final recent =
        CalendarViewPreferences.sortOccurrences(source, newestFirst: true);
    expect(recent.map((row) => row['id']).toList(), ['b', 'c', 'a']);
    expect(source.first['id'], 'b');
    final active =
        CalendarViewPreferences.sortOccurrences(source, showCompleted: false);
    expect(active.map((row) => row['id']).toList(), ['c', 'b']);
    expect(source.length, 3);
  });

  testWidgets('Calendar insight cards expose their real counts and callbacks',
      (tester) async {
    int next = 0, urgent = 0;
    await tester.binding.setSurfaceSize(const Size(380, 860));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: CalendarInsightStrip(
          upcoming: 3,
          overdue: 1,
          urgent: 2,
          finished: 4,
          onUpcoming: () => next++,
          onUrgent: () => urgent++),
    ))));
    await tester.tap(find.text('عالية الأولوية'));
    expect(urgent, 1);
    await tester.tap(find.text('خلال 30 يومًا'));
    expect(next, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Design controls deliver selections without changing event data',
      (tester) async {
    CalendarViewPreferences current = const CalendarViewPreferences();
    await tester.binding.setSurfaceSize(const Size(850, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: StatefulBuilder(
          builder: (context, update) => CalendarViewControls(
                value: current,
                busy: false,
                onChanged: (v) => update(() => current = v),
                onRestore: () =>
                    update(() => current = const CalendarViewPreferences()),
              )),
    ))));
    await tester.tap(find.text('صفوف مكثفة'));
    await tester.pump();
    expect(current.compactRows, isTrue);
    await tester.tap(find.text('لوحة التذكيرات'));
    await tester.pump();
    expect(current.showReminderPanel, isFalse);
    await tester.tap(find.text('استعادة الافتراضي'));
    await tester.pump();
    expect(current.compactRows, isFalse);
    expect(tester.takeException(), isNull);
  });
}
