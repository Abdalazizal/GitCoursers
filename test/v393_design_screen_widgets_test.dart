import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/horizon_charts.dart';
import 'package:smart_horizons_academy/app/widgets/premium_analytics.dart';
import 'package:smart_horizons_academy/core/home/premium_dashboard_metrics.dart';
import 'package:smart_horizons_academy/features/labs/widgets/reference_network_preview.dart';

void main() {
  testWidgets('Real bars allow drilling down without changing values',
      (tester) async {
    int? tapped;
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SizedBox(
            width: 320,
            child: HorizonBarChart(items: const [
              HorizonBarItem(label: 'قيد العمل', value: 9),
              HorizonBarItem(label: 'مكتمل', value: 4),
            ], selectedIndex: 1, onSelected: (i) => tapped = i)),
      ),
    )));
    await tester.tap(find.text('مكتمل'));
    await tester.pump();
    expect(tapped, 1);
    expect(find.text('4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Student KPIs and charts expose source drill-down',
      (tester) async {
    var lessons = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: SingleChildScrollView(
          child: PremiumLearningAnalytics(
        data: const PremiumDashboardMetrics(
            lessons: 10,
            lessonsDone: 3,
            tasks: 6,
            tasksDone: 2,
            overdue: 1,
            assessments: 1,
            weeklyCompletions: [1, 0, 0, 0, 1, 0, 0]),
        onLessons: () => lessons++,
      )),
    )));
    await tester.tap(find.text('الدروس المكتملة'));
    await tester.pump();
    expect(lessons, 1);
    expect(find.text('3 / 10'), findsOneWidget);
  });

  testWidgets('Reference network illustration labels static data honestly',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(460, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
      body: SingleChildScrollView(child: ReferenceNetworkPreview()),
    )));
    expect(find.text('طوبولوجيا تدريبية — ليست شبكة متصلة'), findsOneWidget);
    expect(find.text('الإنترنت'), findsOneWidget);
    await tester.tap(find.text('فتح محاكي الشبكات'));
    await tester.pumpAndSettle();
    expect(find.text('تقييم حزمة على طوبولوجيا تجريبية'), findsOneWidget);
  });
}
