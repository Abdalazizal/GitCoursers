import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/assessments/exam_result_feedback.dart';

void main() {
  const snapshot = {
    'officialRevision': 3,
    'items': [
      {'id': 'q', 'earned': 2, 'possible': 4}
    ],
    'outcomes': [
      {'id': 'arithmetic', 'earned': 2, 'possible': 4, 'questions': 1}
    ],
  };
  Widget screen(int revision) => MaterialApp(
          home: Scaffold(
              body: ExamResultFeedback(
        officialRevision: revision,
        data: snapshot,
        questions: const [
          {'id': 'q', 'points': 4, 'stem': 'احسب المجموع'}
        ],
      )));
  testWidgets(
      'expanding a published grade shows each award and its mapped outcome',
      (tester) async {
    await tester.pumpWidget(screen(3));
    await tester.tap(find.text('تفصيل درجاتي المعتمدة'));
    await tester.pumpAndSettle();
    expect(find.text('1. احسب المجموع'), findsOneWidget);
    expect(find.text('2 من 4'), findsOneWidget);
    expect(find.text('arithmetic'), findsOneWidget);
  });
  testWidgets('breakdown from a different result revision stays hidden',
      (tester) async {
    await tester.pumpWidget(screen(6));
    expect(find.text('تفصيل درجاتي المعتمدة'), findsNothing);
  });
}
