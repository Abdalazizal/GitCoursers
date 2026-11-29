import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_pro_ui.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_date_shortcuts.dart';

void main() {
  testWidgets('Day agenda allows all events to be reached in bounded batches',
      (tester) async {
    final entries = [
      for (var i = 0; i < 22; i++)
        <String, dynamic>{
          'id': 'appointment-$i',
          'title': 'موعد رقم $i',
          'type': 'study',
          'startUtc': '2026-11-18T09:00:00Z',
          'priority': 'normal',
          'labelColor': 'blue',
        }
    ];
    final opened = <String>[];
    await tester.binding.setSurfaceSize(const Size(900, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: CalendarProAgenda(
          events: entries,
          onNew: () {},
          onOpen: (item) => opened.add(item['id'] as String)),
    ))));
    expect(find.text('جدول اليوم (22)'), findsOneWidget);
    expect(find.text('موعد رقم 7'), findsOneWidget);
    expect(find.text('موعد رقم 8'), findsNothing);
    expect(find.text('إظهار المزيد (14 متبقٍ)'), findsOneWidget);
    await tester.ensureVisible(find.text('إظهار المزيد (14 متبقٍ)'));
    await tester.tap(find.text('إظهار المزيد (14 متبقٍ)'));
    await tester.pump();
    expect(find.text('موعد رقم 15'), findsOneWidget);
    expect(find.text('موعد رقم 16'), findsNothing);
    await tester.ensureVisible(find.text('إظهار المزيد (6 متبقٍ)'));
    await tester.tap(find.text('إظهار المزيد (6 متبقٍ)'));
    await tester.pump();
    expect(find.text('موعد رقم 21'), findsOneWidget);
    await tester.ensureVisible(find.text('إظهار أقل'));
    await tester.tap(find.text('إظهار أقل'));
    await tester.pump();
    expect(find.text('موعد رقم 8'), findsNothing);
    expect(entries.length, 22); // presentation never drops stored rows.
    expect(tester.takeException(), isNull);
  });

  testWidgets('Date shortcuts change the selected day without writing records',
      (tester) async {
    DateTime? picked;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: CalendarDateShortcuts(
                selected: DateTime(2026, 11, 18),
                onChoose: (date) => picked = date))));
    await tester.tap(find.text('غدًا'));
    expect(picked, isNotNull);
    final expected = DateTime.now().add(const Duration(days: 1));
    expect(picked!.year, expected.year);
    expect(picked!.month, expected.month);
    expect(picked!.day, expected.day);
    expect(tester.takeException(), isNull);
  });
}
