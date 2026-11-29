import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/responsive_design.dart';
import 'package:smart_horizons_academy/app/widgets/premium_stat_grid.dart';
import 'package:smart_horizons_academy/app/widgets/reference_design_shell.dart';

void main() {
  test('Metric cards adapt to phone, tablet, desktop and large text', () {
    expect(HorizonResponsiveDesign.metrics(320), 1);
    expect(HorizonResponsiveDesign.metrics(390), 2);
    expect(HorizonResponsiveDesign.metrics(768), 4);
    expect(HorizonResponsiveDesign.metrics(390, textScale: 2), 1);
    expect(HorizonResponsiveDesign.metrics(1440), 4);
    expect(HorizonResponsiveDesign.metrics(double.infinity), 1);
  });

  test('Content card width and split layout respect accessibility', () {
    expect(HorizonResponsiveDesign.content(390), 1);
    expect(HorizonResponsiveDesign.content(780), 2);
    expect(HorizonResponsiveDesign.content(1300), 4);
    expect(HorizonResponsiveDesign.content(780, textScale: 1.6), 2);
    expect(HorizonResponsiveDesign.split(1400), true);
    expect(HorizonResponsiveDesign.split(1400, textScale: 1.8), false);
  });

  testWidgets('Stat cards collapse safely at 390dp with enlarged text',
      (tester) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
        home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(2)),
      child: Scaffold(
          body: SingleChildScrollView(
              child: PremiumStatGrid(
        items: [
          PremiumStat(label: 'مواد المكتبة', count: 27, icon: Icons.menu_book),
          PremiumStat(label: 'نتائج الاختبارات', count: 8, icon: Icons.quiz),
          PremiumStat(
              label: 'المهام المكتملة', count: 10, icon: Icons.check_circle),
        ],
      ))),
    )));
    expect(tester.getTopLeft(find.text('نتائج الاختبارات')).dy,
        greaterThan(tester.getTopLeft(find.text('مواد المكتبة')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Reference quick actions preserve interactions at large text',
      (tester) async {
    tester.view.physicalSize = const Size(360, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    var tapped = 0;
    await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(1.8)),
      child: Scaffold(
          body: SingleChildScrollView(
              child: ReferenceActionTiles(actions: [
        ReferenceQuickAction(
            label: 'مراجعة الأخطاء', icon: Icons.rule, onTap: () => tapped++),
        const ReferenceQuickAction(
            label: 'عرض التقرير', icon: Icons.analytics, onTap: null),
      ]))),
    )));
    await tester.tap(find.text('مراجعة الأخطاء'));
    expect(tapped, 1);
    expect(tester.takeException(), isNull);
  });
}
