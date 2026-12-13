import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/learner_motivation.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_help.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_visuals.dart';
import 'package:smart_horizons_academy/features/home/widgets/section_system_map.dart';
import 'package:smart_horizons_academy/features/home/widgets/academy_hero.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_motion_surface.dart';

void main() {
  test('encouragement is derived only from actual plan counts', () {
    expect(LearnerMotivation.message(done: 0, total: 0, weekly: 0, overdue: 0),
        contains('أضف'));
    expect(LearnerMotivation.message(done: 0, total: 8, weekly: 0, overdue: 2),
        contains('2'));
    expect(LearnerMotivation.message(done: 0, total: 8, weekly: 0, overdue: 0),
        contains('أول مهمة'));
    expect(LearnerMotivation.message(done: 2, total: 8, weekly: 2, overdue: 0),
        contains('2'));
  });

  test('catalog help and icons resolve descriptions without adding data', () {
    expect(
        CatalogHelp.forEntry(
            {'id': 'section_01_item_01', 'title': 'لوحة الطالب'}),
        isNotEmpty);
    expect(CatalogHelp.forEntry({'id': 'EXT-01-01', 'title': 'سجل المؤسسات'}),
        contains('مؤسسة'));
    expect(CatalogHelp.descriptions.length, greaterThanOrEqualTo(270));
    final icon = CatalogVisuals.forEntry(
        {'id': 'section_28', 'title': 'التكاملات وواجهات البرمجة'});
    expect(icon, Icons.hub_outlined);
  });

  testWidgets('system map expands and opens a real catalog child',
      (tester) async {
    Map<String, dynamic>? selected;
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: SingleChildScrollView(
              child: SectionSystemMap(
        section: const {'id': 'section_05', 'title': 'المختبرات'},
        children: const [
          {'id': 'section_05_item_01', 'title': 'محرر الأكواد'},
          {'id': 'section_05_item_02', 'title': 'مختبر الشبكات'},
        ],
        onOpen: (row) => selected = row,
      ))),
    )));
    expect(find.text('خريطة الأنظمة داخل المختبرات'), findsOneWidget);
    await tester.tap(find.text('خريطة الأنظمة داخل المختبرات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('مختبر الشبكات'));
    expect(selected?['id'], 'section_05_item_02');
    expect(tester.takeException(), isNull);
  });

  testWidgets('hover surfaces announce functions without a route or storage',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
      body: HorizonMotionSurface(
        accent: Colors.teal,
        radius: 16,
        tooltip: 'افتح مختبر الشبكات لتصميم طوبولوجيا تعليمية',
        child:
            SizedBox(height: 70, child: Center(child: Text('مختبر الشبكات'))),
      ),
    )));
    expect(find.byType(Tooltip), findsOneWidget);
    expect(find.text('مختبر الشبكات'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('academy hero shows live section count and does not overflow',
      (tester) async {
    tester.view.physicalSize = const Size(390, 790);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: SingleChildScrollView(
          child: AcademyHero(
        title: 'الاختبارات',
        description: 'اختبارات ومراجعات لقياس تقدمك.',
        moduleCount: 8,
        accent: Colors.teal,
        onExplore: () {},
      )),
    )));
    // Arabic number agreement: 3–10 take the plural («8 أنظمة فرعية»).
    expect(find.text('8 أنظمة فرعية'), findsOneWidget);
    expect(find.text('8 نظام فرعي'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
