import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/home/widgets/premium_task_dialog.dart';
import 'package:smart_horizons_academy/features/home/widgets/premium_today_summary.dart';

void main() {
  testWidgets('Daily summary shows actual counts and actionable shortcuts',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var added = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: PremiumTodaySummary(
                    date: DateTime(2026, 11, 18),
                    completed: 2,
                    total: 5,
                    plannedMinutes: 120,
                    completedMinutes: 45,
                    onPrevious: () {},
                    onNext: () {},
                    onPickDate: () {},
                    onSelectDate: (_) {},
                    onAdd: () => added = true,
                    onFocus: () {},
                    onCoach: () {})))));
    expect(find.text('2 / 5'), findsOneWidget);
    expect(find.text('40%'), findsOneWidget);
    await tester.tap(find.text('مهمة جديدة'));
    expect(added, true);
  });

  testWidgets('Task editor validates and returns a real draft', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    PremiumTaskDraft? result;
    await tester.pumpWidget(MaterialApp(
        home: Builder(
            builder: (context) => Scaffold(
                body: FilledButton(
                    onPressed: () async {
                      result = await showDialog<PremiumTaskDraft>(
                          context: context,
                          builder: (_) => PremiumTaskDialog(
                              initialDate: DateTime(2026, 11, 18)));
                    },
                    child: const Text('افتح'))))));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة المهمة'));
    await tester.pumpAndSettle();
    expect(find.text('اكتب عنوان المهمة'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'مراجعة الشبكات');
    await tester.tap(find.text('45 دقيقة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة المهمة'));
    await tester.pumpAndSettle();
    expect(result?.title, 'مراجعة الشبكات');
    expect(result?.minutes, 45);
  });
}
