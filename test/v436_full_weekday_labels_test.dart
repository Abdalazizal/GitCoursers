import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/home/widgets/premium_today_summary.dart';

void main() {
  testWidgets('Today plan shows full Arabic weekday names', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
          body: SingleChildScrollView(
              child: PremiumTodaySummary(
        date: DateTime(2026, 11, 19), // Thursday
        completed: 0, total: 0, plannedMinutes: 0, completedMinutes: 0,
        onPrevious: () {}, onNext: () {}, onPickDate: () {},
        onAdd: () {}, onFocus: () {}, onCoach: () {},
        onSelectDate: (_) {},
      ))),
    ));
    expect(find.text('الخميس 19'), findsOneWidget);
    expect(find.text('الأربعاء 18'), findsOneWidget);
  });
}
