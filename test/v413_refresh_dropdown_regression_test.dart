import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/calendar/calendar_view_preferences.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_view_controls.dart';

void main() {
  testWidgets('calendar dropdown selects a new default view and keeps styling',
      (tester) async {
    CalendarViewPreferences current = const CalendarViewPreferences();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SingleChildScrollView(
              child: CalendarViewControls(
        value: current,
        busy: false,
        onRestore: () {},
        onChanged: (next) => current = next,
      ))),
    ));
    expect(find.text('تخصيص عرض التقويم'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('الشهر').last);
    await tester.pumpAndSettle();
    expect(current.initialTab, 2);
    expect(tester.takeException(), isNull);
  });
}
