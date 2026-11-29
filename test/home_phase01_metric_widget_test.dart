import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_metric_evidence.dart';
import 'package:smart_horizons_academy/features/home/widgets/metric_evidence_card.dart';

void main() {
  testWidgets('Arabic RTL dashboard metric discloses provenance',
      (tester) async {
    const metric = HomeMetricEvidence(
        id: 'tasks',
        title: 'مهام اليوم',
        value: 2,
        denominator: 4,
        sourceKey: 'stage3_study_plan',
        formula: 'المكتمل ÷ الكل',
        description: 'إنجاز مسجل وليس إتقاناً');
    await tester.pumpWidget(const MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
                body: Center(
                    child: SizedBox(
                        width: 500,
                        child: MetricEvidenceCard(metric: metric)))))));
    expect(find.text('2 / 4'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await tester.tap(find.byTooltip('شرح المؤشر ومصدره'));
    await tester.pumpAndSettle();
    expect(find.textContaining('stage3_study_plan'), findsWidgets);
    expect(find.textContaining('المكتمل ÷ الكل'), findsOneWidget);
  });
}
