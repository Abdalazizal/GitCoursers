import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/section_view_preferences.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_pro_ui.dart';
import 'package:smart_horizons_academy/features/home/widgets/home_today_timeline.dart';
import 'package:smart_horizons_academy/features/home/widgets/section_view_designer.dart';

void main() {
  test('All section design controls persist, restore and validate', () {
    const initial = SectionViewOptions();
    expect(initial.animateCards, false);
    final settings = initial.copyWith(
        layout: 'list',
        density: 'airy',
        cardShape: 'soft',
        columns: 2,
        showDetails: false,
        showSearch: false,
        showMap: false,
        animateCards: true,
        sortOrder: 'title');
    final encoded = SectionViewPreferences.upsert([], 'section_08', settings);
    expect(SectionViewPreferences.validate(encoded), isEmpty);
    expect(SectionViewPreferences.read(encoded, 'section_08').sameAs(settings),
        true);
    expect(
        SectionViewPreferences.read(
                SectionViewPreferences.without(encoded, 'section_08'),
                'section_08')
            .sameAs(initial),
        true);
  });

  testWidgets('Section customization cancel cannot silently save',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(870, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    var saved = false;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
      builder: (context) => FilledButton(
        child: const Text('افتح المصمم'),
        onPressed: () => showDialog<void>(
            context: context,
            builder: (_) => SectionViewDesigner(
                sectionTitle: 'التقويم',
                initial: const SectionViewOptions(),
                onSave: (value) async {
                  saved = true;
                })),
      ),
    ))));
    await tester.tap(find.text('افتح المصمم'));
    await tester.pumpAndSettle();
    expect(find.textContaining('تخصيص عرض'), findsOneWidget);
    await tester.tap(find.text('إلغاء').last);
    await tester.pumpAndSettle();
    expect(saved, isFalse);
  });

  testWidgets('Real calendar month buttons select a date', (tester) async {
    DateTime? chosen;
    await tester.binding.setSurfaceSize(const Size(760, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: CalendarProMonth(
          month: DateTime(2026, 11),
          selected: DateTime(2026, 11, 17),
          events: const [],
          onSelect: (day) => chosen = day),
    ))));
    await tester.tap(find.text('11').first);
    expect(chosen?.day, 11);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Today plan uses stored entries and callback, not mock results',
      (tester) async {
    var opened = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: HomeTodayTimeline(tasks: const [
        {'title': 'مراجعة مادة الرياضيات', 'minutes': 45, 'done': false},
      ], onManage: () => opened++),
    ))));
    expect(find.text('مراجعة مادة الرياضيات'), findsOneWidget);
    expect(find.text('0 من 1 مهام مكتملة'), findsOneWidget);
    await tester.tap(find.text('إضافة أو تعديل مهمة'));
    expect(opened, 1);
    expect(tester.takeException(), isNull);
  });
}
