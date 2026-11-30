import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/premium_dashboard_metrics.dart';
import 'package:smart_horizons_academy/app/widgets/premium_analytics.dart';
import 'package:smart_horizons_academy/app/widgets/premium_stat_grid.dart';
import 'package:smart_horizons_academy/app/appearance.dart';

void main() {
  test('لا يخترع نسب تقدم عندما لا توجد بيانات', () {
    final m = PremiumDashboardMetrics.fromRecords(
        nodes: [],
        progress: [],
        plan: [],
        assessments: [],
        now: DateTime(2026, 11, 16, 18));
    expect(m.lessons, 0);
    expect(m.tasksProgress, isNull);
    expect(m.lessonProgress, isNull);
    expect(m.weeklyTotal, 0);
    expect(m.weeklyCompletions, hasLength(7));
  });

  test('نسب وعرض الرسوم تعتمد على السجلات لا على قيم اصطناعية', () {
    final m = PremiumDashboardMetrics.fromRecords(nodes: [
      {'id': 'lesson_a'},
      {'id': 'lesson_b'},
    ], progress: [
      {'id': 'lesson_a', 'status': 2}
    ], plan: [
      {
        'id': 'task_a',
        'done': true,
        'date': '2026-11-16',
        'completedAt': '2026-11-16T09:30:00'
      },
      {'id': 'task_b', 'done': false, 'date': '2026-11-15'},
    ], assessments: [
      {'id': 'assessment_a'}
    ], now: DateTime(2026, 11, 16, 18));
    expect(m.lessonsDone, 1);
    expect(m.lessonProgress, .5);
    expect(m.tasksDone, 1);
    expect(m.tasksProgress, .5);
    expect(m.overdue, 1);
    expect(m.assessments, 1);
    expect(m.weeklyCompletions[0], 1); // الإثنين
    expect(m.weeklyTotal, 1);
  });

  test('المرجع البصري المختار موجود بجانب أربعة أنماط', () {
    final design = Appearance.designs['المرجع الزمردي الذهبي'];
    expect(design, isNotNull);
    expect(design!['background'], 0xFF061B1E);
    expect(design['accent'], 0xFFEAC678);
    expect(Appearance.designs.containsKey('المرجع الفحمي الذهبي'), isTrue);
    expect(Appearance.designs.containsKey('المرجع البنفسجي الليلي'), isTrue);
  });

  testWidgets('الرسوم تعرض حالة فارغة بدل نسبة مضللة على الهاتف',
      (tester) async {
    const data = PremiumDashboardMetrics(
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
                child: SizedBox(
                    width: 370,
                    child: PremiumLearningAnalytics(data: data))))));
    expect(find.text('مؤشرات رحلتك التعليمية'), findsOneWidget);
    expect(find.textContaining('لا توجد مهام أُكملت خلال هذا الأسبوع'),
        findsOneWidget);
    expect(find.text('لا توجد سجلات بعد'), findsOneWidget);
    expect(find.text('0٪'), findsNothing);
  });

  testWidgets('مقاييس المكتبة والمستندات تستوعب شاشات الهاتف', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SizedBox(
                    width: 350,
                    child: Column(children: [
                      PremiumStatGrid(items: [
                        PremiumStat(
                            label: 'الكتب', count: 3, icon: Icons.menu_book),
                        PremiumStat(
                            label: 'الملفات',
                            count: 2,
                            icon: Icons.description),
                      ]),
                      PremiumDistributionChart(
                          title: 'توزيع المصادر',
                          categories: [
                            PremiumCategoryCount(title: 'كتاب', count: 3),
                            PremiumCategoryCount(title: 'ملف', count: 2)
                          ]),
                    ]))))));
    expect(find.text('الكتب'), findsOneWidget);
    expect(find.text('توزيع المصادر'), findsOneWidget);
    expect(find.text('3'), findsWidgets);
  });

  testWidgets('لوحة الاختبارات تظهر أرقام المحاولات الفعلية', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: SizedBox(
                    width: 800,
                    child: PremiumQuizAnalytics(questionCount: 4, attempts: [
                      {'percent': 85},
                      {'percent': 75},
                    ]))))));
    expect(find.text('ملخص الاختبارات المصححة'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('85٪'), findsOneWidget);
    expect(find.textContaining('80.0٪'), findsOneWidget);
  });
}
