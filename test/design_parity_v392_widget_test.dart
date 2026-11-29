import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/dashboard_visual_scope.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_surfaces.dart';
import 'package:smart_horizons_academy/app/widgets/premium_analytics.dart';
import 'package:smart_horizons_academy/app/widgets/premium_stat_grid.dart';
import 'package:smart_horizons_academy/app/widgets/reference_design_shell.dart';
import 'package:smart_horizons_academy/core/home/premium_dashboard_metrics.dart';

void main() {
  test(
      'Visual preferences preserve old scopes and permit the new screen designs',
      () {
    final original = DashboardVisualPrefs.upsert(
        [], 'quiz', const DashboardVisualOptions(showCharts: false, recent: 5));
    final withLibrary = DashboardVisualPrefs.upsert(
        original, 'library', const DashboardVisualOptions(compact: true));
    final withLearner = DashboardVisualPrefs.upsert(withLibrary, 'learner',
        const DashboardVisualOptions(showCharts: false));
    expect(DashboardVisualPrefs.validate(withLearner), isEmpty);
    expect(DashboardVisualPrefs.read(withLearner, 'quiz').recent, 5);
    expect(DashboardVisualPrefs.read(withLearner, 'quiz').showCharts, isFalse);
    expect(DashboardVisualPrefs.read(withLearner, 'library').compact, isTrue);
    expect(
        DashboardVisualPrefs.read(withLearner, 'learner').showCharts, isFalse);
    expect(
        DashboardVisualPrefs.read(withLearner, 'learning').showCharts, isTrue);
    expect(
        DashboardVisualPrefs.read(withLearner, 'assistant').showCharts, isTrue);
  });

  testWidgets('Mobile KPI tiles use two columns at 390px', (tester) async {
    tester.view.physicalSize = const Size(390, 850);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: PremiumStatGrid(items: [
        PremiumStat(label: 'الكتب', count: 2, icon: Icons.menu_book),
        PremiumStat(label: 'التقييمات', count: 3, icon: Icons.quiz),
        PremiumStat(label: 'المهام', count: 4, icon: Icons.check),
      ])),
    )));
    expect(tester.getTopLeft(find.text('الكتب')).dy,
        tester.getTopLeft(find.text('التقييمات')).dy);
    expect(tester.getTopLeft(find.text('المهام')).dy,
        greaterThan(tester.getTopLeft(find.text('الكتب')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Premium action tile triggers its actual callback',
      (tester) async {
    var called = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: ReferenceActionTiles(actions: [
        ReferenceQuickAction(
            label: 'فتح المحرر',
            icon: Icons.edit,
            onTap: () => called++,
            selected: true),
        const ReferenceQuickAction(
            label: 'غير متاح', icon: Icons.lock, onTap: null),
      ]),
    ))));
    await tester.tap(find.text('فتح المحرر'));
    expect(called, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Embellished reference hero remains usable on a narrow phone',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: Padding(
          padding: EdgeInsets.all(12),
          child: HorizonHero(
            title: 'اختبارات أكاديمية الآفاق الذكية',
            subtitle: 'تعلم وتدرب وقم بمراجعة سجلاتك من مصدر محلي فقط.',
            icon: Icons.fact_check_outlined,
          )),
    ))));
    expect(find.text('اختبارات أكاديمية الآفاق الذكية'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('No progress records never show a fictitious completion percent',
      (tester) async {
    const empty = PremiumDashboardMetrics(
        lessons: 0,
        lessonsDone: 0,
        tasks: 0,
        tasksDone: 0,
        overdue: 0,
        assessments: 0,
        weeklyCompletions: [0, 0, 0, 0, 0, 0, 0]);
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
      child: PremiumLearningAnalytics(data: empty),
    ))));
    expect(find.text('لا توجد بيانات'), findsWidgets);
    expect(find.text('100٪'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
