import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/dashboard_visual_scope.dart';
import 'package:smart_horizons_academy/app/widgets/premium_analytics.dart';
import 'package:smart_horizons_academy/app/widgets/premium_stat_grid.dart';

void main() {
  test('personal visual preferences do not alter previous saved scopes', () {
    final first = DashboardVisualPrefs.upsert(
        [], 'quiz', const DashboardVisualOptions(showCharts: false, recent: 5));
    final second = DashboardVisualPrefs.upsert(
        first, 'knowledge', const DashboardVisualOptions(compact: true));
    expect(second, hasLength(2));
    expect(DashboardVisualPrefs.read(second, 'quiz').showCharts, isFalse);
    expect(DashboardVisualPrefs.read(second, 'quiz').recent, 5);
    expect(DashboardVisualPrefs.read(second, 'knowledge').compact, isTrue);
    expect(DashboardVisualPrefs.read([], 'enterprise').showCharts, isTrue);
    expect(DashboardVisualPrefs.validate(second), isEmpty);
  });

  test('malformed and duplicated saved layouts are rejected', () {
    final valid =
        DashboardVisualPrefs.upsert([], 'quiz', const DashboardVisualOptions());
    expect(DashboardVisualPrefs.validate([...valid, ...valid]), isNotEmpty);
    expect(
        DashboardVisualPrefs.validate([
          {...valid.single, 'recent': -1}
        ]),
        isNotEmpty);
    expect(
        DashboardVisualPrefs.validate([
          {...valid.single, 'isAdmin': true}
        ]),
        isNotEmpty);
    expect(
        () => DashboardVisualPrefs.upsert([
              {...valid.single, 'showCharts': 'false'}
            ], 'quiz', const DashboardVisualOptions()),
        throwsFormatException);
  });

  testWidgets('corrected attempt chart navigates to exactly the chosen attempt',
      (tester) async {
    final records = <Map<String, dynamic>>[
      {'id': 'new', 'percent': 92},
      {'id': 'middle', 'percent': 76},
      {'id': 'old', 'percent': 50},
    ];
    Map<String, dynamic>? opened;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: PremiumQuizAnalytics(
                    questionCount: 3,
                    attempts: records,
                    recent: 5,
                    onAttemptSelected: (record) => opened = record)))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('محاولة 2: 76٪'));
    expect(opened?['id'], 'middle');
    expect(find.textContaining('متوسط النتائج المسجلة'), findsOneWidget);
  });

  testWidgets('metric card opens linked specialist tab', (tester) async {
    int? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
                width: 320,
                child: PremiumStatGrid(items: const [
                  PremiumStat(
                      label: 'المسودات', count: 2, icon: Icons.description),
                ], onSelected: (index) => selected = index)))));
    await tester.tap(find.text('المسودات'));
    expect(selected, 0);
  });

  testWidgets('enterprise distribution can filter through a selected bar',
      (tester) async {
    int? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: PremiumDistributionChart(
                    title: 'توزيع حالات المتطلبات',
                    categories: const [
                      PremiumCategoryCount(title: 'قيد التطوير', count: 4),
                      PremiumCategoryCount(title: 'بانتظار التحقق', count: 2),
                    ],
                    onCategorySelected: (index) => selected = index)))));
    await tester.tap(find.text('بانتظار التحقق'));
    expect(selected, 1);
  });
}
