import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/calendar/calendar_view_preferences.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_date_shortcuts.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_view_controls.dart';

void main() {
  testWidgets('week shortcuts use selected date across year boundary',
      (tester) async {
    DateTime? chosen;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CalendarDateShortcuts(
                selected: DateTime(2026, 12, 29),
                onChoose: (date) => chosen = date))));
    await tester.tap(find.text('بعد أسبوع من المعروض'));
    expect(chosen, DateTime(2027, 1, 5));
    await tester.tap(find.text('قبل أسبوع من المعروض'));
    expect(chosen, DateTime(2026, 12, 22));
  });

  testWidgets('calendar dropdown offers all ten original sections',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1100, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    CalendarViewPreferences saved = const CalendarViewPreferences();
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CalendarViewControls(
                value: saved,
                busy: false,
                onRestore: () {},
                onChanged: (prefs) => saved = prefs))));
    // Open the unified select by its current value, as a user would.
    await tester.tap(find.text('اليوم'));
    await tester.pumpAndSettle();
    // The popup list is lazy: scroll to the tenth (last) section.
    await tester.scrollUntilVisible(find.text('المنطقة الزمنية'), 60,
        scrollable: find.byType(Scrollable).last);
    expect(find.text('المنطقة الزمنية'), findsWidgets);
    await tester.tap(find.text('المنطقة الزمنية').last);
    await tester.pumpAndSettle();
    expect(saved.initialTab, 9);
    expect(CalendarViewPreferences.decode(saved.encode()).initialTab, 9);
  });
}
