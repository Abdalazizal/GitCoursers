import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/app/widgets/reference_analytics.dart';

void main() {
  testWidgets('Reference chart does not imply a made-up result when empty',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SizedBox(
      width: 380,
      child: ReferenceDonutChart(
        title: 'نتائج الاختبارات',
        subtitle: 'السجلات الفعلية',
        metrics: [
          ReferenceMetric('ناجح', 0),
          ReferenceMetric('بانتظار المراجعة', 0)
        ],
      ),
    ))));
    expect(find.text('لا توجد بيانات للرسم بعد'), findsOneWidget);
    expect(find.text('100٪'), findsNothing);
  });

  testWidgets('Reference chart bar drill-down calls the selected category',
      (tester) async {
    int? category;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SizedBox(
      width: 600,
      child: ReferenceBarsChart(
        title: 'حالات المحاولات',
        subtitle: 'مجموع المحاولات المحلية',
        metrics: const [
          ReferenceMetric('ناجح', 3),
          ReferenceMetric('غير ناجح', 2)
        ],
        onSelect: (i) => category = i,
      ),
    ))));
    await tester.tap(find.text('غير ناجح'));
    expect(category, 1);
  });
}
