import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/section_view_preferences.dart';
import 'package:smart_horizons_academy/features/calendar/widgets/calendar_pro_ui.dart';
import 'package:smart_horizons_academy/features/home/widgets/section_view_designer.dart';

void main() {
  test('Section designer options round trip and compare all new fields', () {
    const original = SectionViewOptions();
    final candidate = original.copyWith(
        showHero: false,
        sortOrder: 'reverse',
        layout: 'list',
        cardShape: 'soft');
    expect(original.sameAs(candidate), false);
    final rows = SectionViewPreferences.upsert([], 'section_08', candidate);
    expect(SectionViewPreferences.validate(rows), isEmpty);
    final restored = SectionViewPreferences.read(rows, 'section_08');
    expect(restored.sameAs(candidate), true);
    // Previously saved V4.00 rows remain readable without showHero.
    final old = rows.map((row) => {...row}..remove('showHero')).toList();
    expect(SectionViewPreferences.read(old, 'section_08').showHero, true);
  });

  testWidgets('Month navigation callbacks move real dates', (tester) async {
    DateTime? changed;
    await tester.binding.setSurfaceSize(const Size(820, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: CalendarProMonth(
                    month: DateTime(2026, 11),
                    selected: DateTime(2026, 11, 17),
                    events: const [],
                    onSelect: (_) {},
                    onMonthChanged: (value) => changed = value)))));
    await tester.tap(find.byTooltip('الشهر التالي'));
    expect(changed?.month, 12);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'Custom dialog previews actual section system names and can cancel',
      (tester) async {
    var saves = 0;
    await tester.binding.setSurfaceSize(const Size(1100, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => ElevatedButton(
                    onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => SectionViewDesigner(
                            sectionTitle: 'التقويم',
                            initial: const SectionViewOptions(),
                            systemNames: const ['الخطط الدراسية', 'المواعيد'],
                            onSave: (_) async {
                              saves++;
                            })),
                    child: const Text('افتح المصمم'))))));
    await tester.tap(find.text('افتح المصمم'));
    await tester.pumpAndSettle();
    expect(find.text('الخطط الدراسية'), findsOneWidget);
    expect(find.text('المواعيد'), findsOneWidget);
    await tester.tap(find.text('إلغاء').last);
    await tester.pumpAndSettle();
    expect(saves, 0);
  });
}
