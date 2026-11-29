import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_date_shortcuts.dart';
import 'package:smart_horizons_academy/features/home/widgets/premium_task_dialog.dart';

void main() {
  testWidgets('Calendar shortcuts navigate a week backward and forward',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(980, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    DateTime? result;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CalendarDateShortcuts(
      selected: DateTime(2026, 12, 23),
      onChoose: (value) => result = value,
    ))));
    await tester.tap(find.text('قبل أسبوع من المعروض'));
    final past = DateTime(2026, 12, 16);
    expect(DateUtils.isSameDay(result, past), isTrue);
    await tester.tap(find.text('بعد أسبوع من المعروض'));
    final future = DateTime(2026, 12, 30);
    expect(DateUtils.isSameDay(result, future), isTrue);
  });

  testWidgets('Shared task editor validates numeric duration', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1000, 950));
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
                    child: const Text('فتح المحرر'))))));
    await tester.tap(find.text('فتح المحرر'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'مذاكرة البرمجة');
    // Target the minutes field by its label: a notes field now precedes it.
    final minutes = find.widgetWithText(TextFormField, 'الدقائق');
    await tester.enterText(minutes, '999');
    await tester.tap(find.text('إضافة المهمة'));
    await tester.pumpAndSettle();
    expect(find.text('حدد مدة من ثانية إلى 8 ساعات'), findsOneWidget);
    expect(result, isNull);
    await tester.enterText(minutes, '40');
    await tester.tap(find.text('إضافة المهمة'));
    await tester.pumpAndSettle();
    expect(result?.title, 'مذاكرة البرمجة');
    expect(result?.minutes, 40);
  });
}
