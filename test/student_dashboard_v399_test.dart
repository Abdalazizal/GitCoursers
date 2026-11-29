import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_period.dart';
import 'package:smart_horizons_academy/core/home/student_visual_settings.dart';
import 'package:smart_horizons_academy/features/home/widgets/student_dashboard_premium.dart';
import 'package:smart_horizons_academy/features/home/widgets/student_examples_preview.dart';
import 'package:smart_horizons_academy/features/home/widgets/student_recent_activity.dart';

void main() {
  test('weekly periods are Monday–Sunday and can move backwards', () {
    final now = DateTime(2026, 11, 17);
    final week = DashboardPeriod.week(now);
    expect(week.start, DateTime(2026, 11, 16));
    expect(week.end, DateTime(2026, 11, 23));
    expect(week.dayCount, 7);
    expect(DashboardPeriod.week(now, offset: 1).start, DateTime(2026, 11, 9));
    expect(week.previous.start, DateTime(2026, 11, 9));
  });

  test('monthly custom period uses actual calendar and rejects reversed dates',
      () {
    final month = DashboardPeriod.month(DateTime(2026, 3, 21));
    expect(month.start, DateTime(2026, 3, 1));
    expect(month.end, DateTime(2026, 4, 1));
    expect(month.dayCount, 31);
    final custom =
        DashboardPeriod.custom(DateTime(2026, 11, 16), DateTime(2026, 11, 17));
    expect(custom.dayCount, 2);
    expect(
        () => DashboardPeriod.custom(
            DateTime(2026, 11, 17), DateTime(2026, 11, 16)),
        throwsFormatException);
  });

  test('achievements do not count unfinished lessons or untimestamped tasks',
      () {
    final week = DashboardPeriod.week(DateTime(2026, 11, 17));
    final events = <Map<String, String>>[
      {'kind': 'task', 'at': '2026-11-16T09:00:00', 'detail': 'مهمة منجزة'},
      {'kind': 'lesson', 'at': '2026-11-16T11:00:00', 'detail': 'قيد الدراسة'},
      {'kind': 'lesson', 'at': '2026-11-17T11:00:00', 'detail': 'مكتمل'},
      {
        'kind': 'assessment',
        'at': '2026-11-17T17:00:00',
        'detail': 'تقييم محفوظ'
      },
      {'kind': 'task', 'at': '2026-11-02T11:00:00', 'detail': 'مهمة منجزة'},
    ];
    expect(DashboardPeriodEvents.inWindow(events, week).length, 3);
    expect(
        DashboardPeriodEvents.inWindow(events, week, kind: 'task').length, 1);
    final counts = DashboardPeriodEvents.buckets(events, week);
    expect(counts.length, 7);
    expect(counts[0].count, 1);
    expect(counts[1].count, 2);
    expect(counts.skip(2).every((c) => c.count == 0), isTrue);
  });

  test('visual settings are isolated and reject invalid values', () {
    const prefs = StudentVisualSettings(
        density: 'compact',
        accent: 'emerald',
        activityLimit: 20,
        showTrends: false);
    final restored = StudentVisualSettings.decode(prefs.encode());
    expect(restored.density, 'compact');
    expect(restored.accent, 'emerald');
    expect(restored.activityLimit, 20);
    expect(restored.showTrends, false);
    expect(StudentVisualSettings.decode('{bad').density, 'comfortable');
    expect(
        StudentVisualSettings.decode(
                '{"density":"invalid","activityLimit":500}')
            .activityLimit,
        30);
  });

  testWidgets('streak metric is consistent and clickable', (tester) async {
    var clicked = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: StudentMetricStrip(metrics: [
      StudentMetric('تقييمات مسجلة', '4', Icons.quiz, Colors.blue),
      StudentMetric(
          'سلسلة الدراسة', '7 يوم', Icons.local_fire_department, Colors.orange,
          onTap: () => clicked++),
    ])))));
    await tester.tap(find.text('7 يوم'));
    expect(clicked, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('examples are explicitly labeled and hidden by default',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(child: StudentExamplesPreview()))));
    expect(find.text('مثال درس'), findsNothing);
    await tester.tap(find.text('عرض الأمثلة'));
    await tester.pumpAndSettle();
    expect(find.text('مثال درس'), findsOneWidget);
    expect(find.textContaining('بيانات توضيحية فقط'), findsWidgets);
  });

  testWidgets('activity filter uses only the selected persisted kind',
      (tester) async {
    var selected = 'all';
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: StudentRecentActivity(
                events: const [
          {
            'kind': 'task',
            'title': 'أنجزت مهمة',
            'detail': 'مهمة منجزة',
            'source': 'خطة الدراسة',
            'at': '2026-11-17T08:00:00'
          },
          {
            'kind': 'lesson',
            'title': 'درس حقيقي',
            'detail': 'مكتمل',
            'source': 'سجل التقدم',
            'at': '2026-11-17T09:00:00'
          },
        ],
                kind: selected,
                onKind: (value) => selected = value,
                onViewAll: () {}))));
    await tester.tap(find.text('دروس'));
    expect(selected, 'lesson');
  });
}
