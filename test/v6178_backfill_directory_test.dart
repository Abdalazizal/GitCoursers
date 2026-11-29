import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/administration/widgets/foundation_backfill_directory_panel.dart';
import 'package:smart_horizons_academy/features/administration/widgets/foundation_backfill_plan_summary.dart';

void main() {
  testWidgets('completed plan does not claim full migration', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: FoundationBackfillPlanSummary(job: {
      'status': 'complete',
      'courseId': 'c',
      'cohortId': 'h',
      'revision': 5,
      'counts': {
        'pages': 1,
        'directoryPages': 1,
        'catalogExcluded': 0,
        'scanned': 8,
        'claimed': 2,
        'points': 20,
        'skipped': 1,
        'partial': 0,
        'excluded': 0,
        'blocked': 0,
        'recoveries': 0
      }
    })))));
    expect(find.textContaining('ليس إثبات ترحيل كامل'), findsOneWidget);
  });
  testWidgets('directory selection and pagination remain explicit',
      (tester) async {
    String? picked;
    int more = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FoundationBackfillDirectoryPanel(
                title: 'الدروس',
                rows: [
                  {'title': 'درس أول', 'lessonId': 'l1'}
                ],
                idKey: 'lessonId',
                onSelect: (v) => picked = v,
                onMore: () => more++,
                hasMore: true,
                busy: false))));
    await tester.tap(find.text('درس أول'));
    expect(picked, 'l1');
    await tester.tap(find.text('الصفحة التالية'));
    expect(more, 1);
  });
  testWidgets(
      'busy state disables actions and empty pages support continuation',
      (tester) async {
    int more = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: FoundationBackfillDirectoryPanel(
                title: 'الشعب',
                rows: const [],
                idKey: 'cohortId',
                onSelect: (_) {},
                onMore: () => more++,
                hasMore: true,
                busy: true))));
    expect(find.text('لا نتائج مطابقة في الصفحة الحالية.'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull);
    expect(more, 0);
  });
}
