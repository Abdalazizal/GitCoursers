import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/reference_analytics.dart';

void main() {
  testWidgets('A ring uses the supplied counts and allows status drill-down',
      (tester) async {
    int? clicked;
    await tester.pumpWidget(MaterialApp(
        home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
          body: SingleChildScrollView(
              child: ReferenceDonutChart(
        title: 'حالات السجلات',
        subtitle: 'اختبار القيم الحقيقية',
        metrics: const [
          ReferenceMetric('جديد', 3),
          ReferenceMetric('مكتمل', 2),
        ],
        onSelect: (index) => clicked = index,
      ))),
    )));
    expect(find.text('5'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    await tester.tap(find.text('مكتمل'));
    await tester.pump();
    expect(clicked, 1);
  });

  testWidgets('Empty charts disclose absence instead of invented results',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: Column(
      children: [
        ReferenceDonutChart(
            title: 'لا شيء',
            subtitle: '—',
            metrics: [ReferenceMetric('مكتمل', 0)]),
        ReferenceBarsChart(title: 'لا يوجد', subtitle: '—', metrics: []),
        ReferenceTrendChart(title: 'اتجاه', subtitle: '—', points: []),
      ],
    )))));
    expect(find.text('لا توجد بيانات للرسم بعد'), findsNWidgets(2));
    expect(find.text('لا توجد نقاط مؤرخة للرسم بعد'), findsOneWidget);
  });

  testWidgets('Trend point reveals its actual recorded description',
      (tester) async {
    int? selected;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: ReferenceTrendChart(
      title: 'معدل',
      subtitle: 'تقييم ذاتي',
      points: const [
        ReferenceTrendPoint('شهر 1', 35, description: 'قيمة مسجلة 35'),
        ReferenceTrendPoint('شهر 2', 62, description: 'قيمة مسجلة 62'),
      ],
      onSelect: (index) => selected = index,
    ))));
    await tester.tap(find.text('شهر 2: 62'));
    await tester.pump();
    expect(selected, 1);
    expect(find.text('قيمة مسجلة 62'), findsOneWidget);
  });

  testWidgets('Responsive chart grid keeps all 3 charts visible on phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(380, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
      body: SingleChildScrollView(
          child: ReferenceAnalyticsGrid(children: [
        for (var index = 0; index < 3; index++)
          ReferenceBarsChart(
              title: 'رسم $index',
              subtitle: 'معلومات',
              metrics: const [ReferenceMetric('مسجل', 4)]),
      ])),
    )));
    for (var index = 0; index < 3; index++) {
      expect(find.text('رسم $index', skipOffstage: false), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
